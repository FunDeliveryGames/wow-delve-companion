local _, AddonTbl = ...

---@type DelveCompanion
local DelveCompanion = AddonTbl.DelveCompanion

---@type Logger
local Logger = DelveCompanion.Logger
---@type Timing
local Timing = AddonTbl.Timing

--#region Constants

---@type string
local ACTIVE_RUN_SAVE_KEY = "activeDelveRun"

---@type number Delay after a loading screen (or after leaving a Delve) before checking where the player is. Scenario data can arrive late.
local LOCATION_CHECK_DELAY_SEC = 3
---@type number Delay before the second check.
local LOCATION_RECHECK_DELAY_SEC = 7
---@type number A run is discarded after this many checks in a row outside of a Delve.
local OUTSIDE_CHECKS_TO_DISCARD = 2

---@type number Delay after the last event before the data of the run is updated.
local REFRESH_DELAY_SEC = 2

---@type string[] Events after which the number of players, the tier or the stage may be different.
local REFRESH_EVENTS = {
    "WALK_IN_DATA_UPDATE", -- A player has entered a Delve, or the Delve has been closed.
    "INSTANCE_GROUP_SIZE_CHANGED",
    "GROUP_ROSTER_UPDATE",
    "SCENARIO_UPDATE"
}

---@type string[] Events after which a Labyrinth chamber may be cleared, in addition to `SCENARIO_UPDATE`.
local LABYRINTH_EVENTS = {
    "SCENARIO_CRITERIA_UPDATE",
    "SCENARIO_COMPLETED"
}
--#endregion

--- Records completed Delves.
--- The run in progress is kept in the character save, so it survives reloads and short logouts. It's discarded if the player leaves the Delve.
--- Completed runs are moved to [History](lua://WeeklyStatsRunHistory).
---@class (exact) WeeklyStats
---@field Snapshot WeeklyStatsRunSnapshot
---@field History WeeklyStatsRunHistory
---@field checkTimer TimingTimer
---@field recheckTimer TimingTimer
---@field refreshTimer TimingTimer
---@field outsideChecks number Checks in a row that haven't found the player in a known Delve.
---@field runningSince number? Server time since which the time is counted. `nil` while the run is paused, or if there is none.
---@field enteredWorldAt number? Server time of the last loading screen.
---@field isLoginCheck boolean Whether the location hasn't been checked since the login or reload.
---@field isReloading boolean Whether the last loading screen was a UI reload.
---@field ToggleWindow fun(self: WeeklyStats)
local WeeklyStats = {}
DelveCompanion.WeeklyStats = WeeklyStats

--#region Active run

---@param self WeeklyStats
---@return ActiveDelveRun? # `nil` if there is no run in progress.
function WeeklyStats:GetActiveRun()
    local run = DelveCompanion.AddonSettings:Get(ACTIVE_RUN_SAVE_KEY)
    return run.mapID and run or nil
end

---@param run ActiveDelveRun
local function SaveActiveRun(run)
    DelveCompanion.AddonSettings:Set(ACTIVE_RUN_SAVE_KEY, run)
end

---@param self WeeklyStats
function WeeklyStats:ClearActiveRun()
    self.runningSince = nil
    SaveActiveRun({})
end

---@param self WeeklyStats
---@param reason string
function WeeklyStats:Discard(reason)
    if self:GetActiveRun() then
        Logger:Log("[WeeklyStats] Run discarded: %s", reason)
        self:ClearActiveRun()
    end
end

--- Seconds spent inside until `time`.
---@param self WeeklyStats
---@param run ActiveDelveRun
---@param time number
---@return number
function WeeklyStats:GetDuration(run, time)
    local current = self.runningSince and math.max(0, time - self.runningSince) or 0
    return run.duration + current
end

---@param self WeeklyStats
---@param record DelveRecord
function WeeklyStats:Start(record)
    local stage, scenarioID = self.Snapshot:GetStage()
    local startedAt = DelveCompanion.ProgressTracker:GetStartedAt() or GetServerTime()

    Logger:Log("[WeeklyStats] Run started: %s", record.delveName)
    self.runningSince = startedAt
    SaveActiveRun({
        mapID = record.id,
        -- These two change daily, so they are read at the start.
        story = self.Snapshot:GetStory(record),
        bountiful = record.isBountiful or nil,
        startedAt = startedAt,
        joinedLate = (self.isLoginCheck or (stage or 1) > 1) or nil,
        deaths = 0,
        players = 1,
        duration = 0,
        stage = stage,
        scenarioID = scenarioID,
        labyrinth = record.kind == DelveCompanion.Definitions.DelveKind.Labyrinth and { chambers = 0 } or nil,
        serverID = self.Snapshot:GetServerID()
    })
    self:Refresh()
end

--- Stop counting the time. The run can be resumed.
---@param self WeeklyStats
function WeeklyStats:Pause()
    local run = self:GetActiveRun()
    if not (run and self.runningSince) then
        return
    end

    local now = GetServerTime()
    run.duration = self:GetDuration(run, now)
    run.pausedAt = now
    self.runningSince = nil
    SaveActiveRun(run)
end

---@param self WeeklyStats
---@param run ActiveDelveRun
function WeeklyStats:Resume(run)
    if self.runningSince then
        return
    end

    Logger:Log("[WeeklyStats] Run resumed")
    -- The character stays in the Delve during a reload, but not while logged out.
    self.runningSince = self.isReloading and run.pausedAt
        or self.isLoginCheck and self.enteredWorldAt
        or GetServerTime()
    run.isDead = run.isDead and UnitIsDeadOrGhost("player") or nil
    SaveActiveRun(run)
end

--- Whether the paused run is the one the player is in now, not an earlier visit to the same Delve.
---@param self WeeklyStats
---@param run ActiveDelveRun
---@return boolean
function WeeklyStats:IsSameInstance(run)
    local serverID = self.Snapshot:GetServerID()
    if run.serverID and serverID and run.serverID ~= serverID then
        return false
    end

    local stage, scenarioID = self.Snapshot:GetStage()
    return not (run.stage and stage and run.scenarioID == scenarioID and stage < run.stage)
end

--- Count cleared chambers and notice the death of the final boss.
--- Called on the events themselves: a cleared chamber is replaced with the next scenario in a few seconds.
---@param self WeeklyStats
function WeeklyStats:UpdateLabyrinth()
    local run = self:GetActiveRun()
    local labyrinth = run and run.labyrinth
    if not (run and labyrinth and self.runningSince) then
        return
    end

    local chamber, isCleared, isBossKilled = self.Snapshot:GetLabyrinthState()
    if isBossKilled and not labyrinth.isBossKilled then
        labyrinth.isBossKilled = true
        Logger:Log("[WeeklyStats] The final boss is killed")
    elseif chamber and not isCleared and run.openChamber ~= chamber then
        run.openChamber = chamber
    elseif chamber and isCleared and run.openChamber == chamber then
        -- Several events tell about the same chamber. Only the first one is counted.
        run.openChamber = nil
        labyrinth.chambers = labyrinth.chambers + 1
        Logger:Log("[WeeklyStats] Chamber cleared: scenario %d, total %d", chamber, labyrinth.chambers)
    else
        return
    end
    SaveActiveRun(run)
end

--- Update the data that can change during the run.
---@param self WeeklyStats
function WeeklyStats:Refresh()
    local run = self:GetActiveRun()
    local record = run and DelveCompanion.DelvesData:Get(run.mapID)
    if not (run and record and self.runningSince) then
        return
    end

    -- The tier is unavailable at times. The known one is kept.
    if not run.tier then
        local tier, tierText = self.Snapshot:GetTier()
        run.tier = tier
        run.tierText = not tier and (tierText or run.tierText) or nil
    end
    run.players = math.max(run.players, self.Snapshot:GetPlayers(record))
    local stage, scenarioID = self.Snapshot:GetStage()
    if stage then
        run.stage, run.scenarioID = stage, scenarioID
    end
    run.serverID = run.serverID or self.Snapshot:GetServerID()
    SaveActiveRun(run)
    self:UpdateLabyrinth()
end

--- Start or resume the run. Call only while a Delve is in progress.
---@param self WeeklyStats
---@return boolean success `false` if the Delve can't be identified (yet).
function WeeklyStats:Track()
    local record = self.Snapshot:GetDelve()
    if not record then
        return false
    end

    local run = self:GetActiveRun()
    if run and (run.mapID ~= record.id or (not self.runningSince and not self:IsSameInstance(run))) then
        self:Discard("another Delve is in progress")
        run = nil
    end

    local tracker = DelveCompanion.ProgressTracker
    if run then
        self:Resume(run)
    elseif not tracker:IsCompleted() then
        -- A completed Delve without a run is already saved, or has been completed without this player.
        self:Start(record)
    end

    if tracker:IsCompleted() then
        self:Complete(tracker:GetCompletedAt() or GetServerTime())
    end

    return true
end

--- Move the active run to the history. Does nothing if there is none.
---@param self WeeklyStats
---@param finishedAt number Server time.
function WeeklyStats:Complete(finishedAt)
    self:Refresh()

    local run = self:GetActiveRun()
    if not run then
        return
    end

    local record = DelveCompanion.DelvesData:Get(run.mapID)
    local playersAtEnd = record and self.Snapshot:GetPlayers(record) or 1
    local spec, role = self.Snapshot:GetSpec()
    local companion, companionRole, combatCurio, utilityCurio = self.Snapshot:GetCompanion()

    ---@type DelveRun
    local completedRun = {
        mapID = run.mapID,
        tier = run.tier,
        tierText = run.tierText,
        story = run.story,
        bountiful = run.bountiful,
        startedAt = run.startedAt,
        finishedAt = finishedAt,
        duration = self:GetDuration(run, finishedAt),
        joinedLate = run.joinedLate,
        labyrinth = run.labyrinth,
        week = self.History:GetCurrentWeek(),
        deaths = run.deaths,
        players = math.max(run.players, playersAtEnd),
        playersAtEnd = playersAtEnd,
        spec = spec,
        role = role,
        companion = companion,
        companionRole = companionRole,
        combatCurio = combatCurio,
        utilityCurio = utilityCurio
    }

    local character = self.History:Add(completedRun)
    self:ClearActiveRun()

    if character then
        Logger:Log("[WeeklyStats] Run saved: %d s", completedRun.duration)
        EventRegistry:TriggerEvent(DelveCompanion.Definitions.Events.WEEKLY_STATS.RUN_ADDED, completedRun, character)
    end
end
--#endregion

--#region Events

---@param self WeeklyStats
---@param completedAt number Server time.
function WeeklyStats:OnDelveCompleted(completedAt)
    if self.runningSince then
        self:Complete(completedAt)
    else
        -- Right after a login the saved run may belong to another Delve. This checks it and completes it if it's the same.
        self:Track()
    end
end

--- Resume, start or discard the run depending on where the player is.
---@param self WeeklyStats
function WeeklyStats:CheckLocation()
    local isInDelve = DelveCompanion.ProgressTracker:UpdateDelveStatus()
    if isInDelve and self:Track() then
        self.outsideChecks = 0
    else
        self.outsideChecks = self.outsideChecks + 1
        if self.outsideChecks < OUTSIDE_CHECKS_TO_DISCARD then
            self.recheckTimer:Start()
            return
        end

        -- A run that is being timed is kept if the player is in a Delve, but the current map is unknown (e.g. a new floor).
        if not (isInDelve and self.runningSince) then
            self:Discard("the player is not in the Delve")
        end
    end

    self.isLoginCheck = false
    self.isReloading = false
end

---@param self WeeklyStats
---@param isInitialLogin boolean
---@param isReloadingUi boolean
function WeeklyStats:OnEnteringWorld(isInitialLogin, isReloadingUi)
    self.enteredWorldAt = GetServerTime()
    self.isLoginCheck = isInitialLogin or isReloadingUi
    self.isReloading = isReloadingUi

    self.outsideChecks = 0
    self.recheckTimer:Cancel()
    self.checkTimer:Start()
end

---@param self WeeklyStats
function WeeklyStats:OnDelveExited()
    self:Pause()

    -- Scenario data can be missing for a moment while still inside, so it's checked once more.
    self.outsideChecks = OUTSIDE_CHECKS_TO_DISCARD - 1
    self.recheckTimer:Cancel()
    self.checkTimer:Start()
end

---@param self WeeklyStats
function WeeklyStats:OnLogout()
    local completedAt = DelveCompanion.ProgressTracker:GetCompletedAt()
    if completedAt and self.runningSince then
        -- Logged out before the completion was announced.
        self:Complete(completedAt)
    else
        self:Pause()
    end
end

---@param self WeeklyStats
function WeeklyStats:OnPlayerDead()
    local run = self:GetActiveRun()
    if not run or run.isDead or UnitIsFeignDeath("player") then
        return
    end

    run.deaths = run.deaths + 1
    run.isDead = true
    SaveActiveRun(run)
end

---@param self WeeklyStats
function WeeklyStats:OnPlayerAlive()
    local run = self:GetActiveRun()
    -- Also called when the spirit is released.
    if run and run.isDead and not UnitIsDeadOrGhost("player") then
        run.isDead = nil
        SaveActiveRun(run)
    end
end

--- Requires `ProgressTracker` and `DelvesData` to be initialized.
---@param self WeeklyStats
function WeeklyStats:Init()
    self.outsideChecks = 0
    self.isLoginCheck = true
    self.isReloading = false

    local function CheckLocation()
        self:CheckLocation()
    end
    self.checkTimer = Timing.NewTimer(LOCATION_CHECK_DELAY_SEC, CheckLocation)
    self.recheckTimer = Timing.NewTimer(LOCATION_RECHECK_DELAY_SEC, CheckLocation)
    self.refreshTimer = Timing.NewTimer(REFRESH_DELAY_SEC, function()
        self:Refresh()
    end)

    local events = DelveCompanion.Definitions.Events.PROGRESS_TRACKER
    EventRegistry:RegisterCallback(events.DELVE_IN_PROGRESS, self.Track, self)
    EventRegistry:RegisterCallback(events.DELVE_COMPLETED, self.OnDelveCompleted, self)
    EventRegistry:RegisterCallback(events.DELVE_EXITED, self.OnDelveExited, self)

    EventRegistry:RegisterFrameEventAndCallback("PLAYER_ENTERING_WORLD", self.OnEnteringWorld, self)
    EventRegistry:RegisterFrameEventAndCallback("PLAYER_LOGOUT", self.OnLogout, self)
    EventRegistry:RegisterFrameEventAndCallback("PLAYER_DEAD", self.OnPlayerDead, self)
    EventRegistry:RegisterFrameEventAndCallback("PLAYER_ALIVE", self.OnPlayerAlive, self)
    EventRegistry:RegisterFrameEventAndCallback("PLAYER_UNGHOST", self.OnPlayerAlive, self)

    for _, event in ipairs(REFRESH_EVENTS) do
        EventRegistry:RegisterFrameEventAndCallback(event, function()
            if self.runningSince then
                self:UpdateLabyrinth()
                self.refreshTimer:Start()
            end
        end, self)
    end
    for _, event in ipairs(LABYRINTH_EVENTS) do
        EventRegistry:RegisterFrameEventAndCallback(event, self.UpdateLabyrinth, self)
    end
end
--#endregion
