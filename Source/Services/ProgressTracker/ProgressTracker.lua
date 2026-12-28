local addonName, AddonTbl = ...

---@type DelveCompanion
local DelveCompanion = AddonTbl.DelveCompanion

---@type Logger
local Logger = DelveCompanion.Logger
---@type Config
local Config = DelveCompanion.Config
---@type Lockit
local Lockit = DelveCompanion.Lockit
---@type Timing
local Timing = AddonTbl.Timing

--#region Constants

---@type string
local EVENT_FRAME_NAME = "DelveCompanionProgressTrackingFrame"
---@type number
local SCENARIO_DELVE_TYPE = 8
---@type table<number, boolean> [Scenarios](https://wago.tools/db2/Scenario) of the Labyrinth that don't have the Delve type in the game data. New ones are recognized by the map, but it can be unavailable after a loading screen.
local UNTYPED_LABYRINTH_SCENARIOS = {
    [3512] = true, -- Setting Things Right
    [3663] = true, -- Setting Things Right
    [3664] = true, -- Setting Things Right
    [3678] = true  -- Soul of the Labyrinth
}

---@type number Events are processed this long after the last event of the same kind.
local EVENT_PROCESSING_DELAY_SEC = 1

---@type number
local RESPAWN_SPELL = 433110
--#endregion

--- Tracks the Delve the player is in. Changes are announced with `Definitions.Events.PROGRESS_TRACKER`.
--- Fields are private: other components use the methods.
---@class (exact) ProgressTracker
---@field EventFrame Frame
---@field eventTimers table<string, TimingTimer> One per event name, so different events never replace each other.
---@field isSubscribed boolean
---@field isDelveInProgress boolean
---@field startedAt number? Server time at which the current Delve was first seen. `nil` outside.
---@field completedAt number? Server time at which the current Delve was completed. `nil` until then, and outside.
---@field isCompletionAnnounced boolean Whether `DELVE_COMPLETED` has been triggered for the current Delve.
---@field lastSeenScenario number `SCENARIO_DELVE_TYPE`, or 0 if it was not a Delve.
local ProgressTracker = {}
DelveCompanion.ProgressTracker = ProgressTracker

local baseEvents = {
    "SCENARIO_CRITERIA_UPDATE",
    "SCENARIO_COMPLETED",
    "ZONE_CHANGED_NEW_AREA",
    "DISPLAY_EVENT_TOAST_LINK"
}

---@return boolean
local function IsOnLabyrinthMap()
    local record = DelveCompanion.DelvesData:FindByMap(C_Map.GetBestMapForUnit("player"))
    return record ~= nil and record.kind == DelveCompanion.Definitions.DelveKind.Labyrinth
end

--- Whether the current scenario belongs to a Delve or the Labyrinth.
---@return boolean
local function IsDelveScenario()
    local info = C_ScenarioInfo.GetScenarioInfo()

    -- Ritual Sites have the same scenario type as Delves/Labyrinth, but they use a UI Texture Kit. So we check for that to differentiate between the two.
    if not info or info.uiTextureKit ~= nil then
        return false
    end

    return info.type == SCENARIO_DELVE_TYPE or UNTYPED_LABYRINTH_SCENARIOS[info.scenarioID] == true
        or IsOnLabyrinthMap()
end

--- Whether the `DISPLAY_EVENT_TOAST_LINK` toast tells about the activated respawn.
---@param link string
---@return boolean
local function IsRespawnToast(link)
    return string.match(link, RESPAWN_SPELL) ~= nil
end

---@param self ProgressTracker
---@param eventName string
---@return TimingTimer
function ProgressTracker:GetEventTimer(eventName)
    local timer = self.eventTimers[eventName]
    if not timer then
        timer = Timing.NewTimer(EVENT_PROCESSING_DELAY_SEC, function(...)
            self:ProcessEvent(eventName, ...)
        end)
        self.eventTimers[eventName] = timer
    end

    return timer
end

---@param self ProgressTracker
function ProgressTracker:Init()
    -- Logger:Log("[ProgressTracker] Init started...")

    self.eventTimers = {}

    local frame = CreateFrame("Frame", EVENT_FRAME_NAME, UIParent)
    frame:RegisterEvent("SCENARIO_UPDATE")

    ---@param owner Frame
    ---@param eventName string
    ---@param ... any
    local function ProcessEventInternal(owner, eventName, ...)
        -- Other toasts are skipped here, so they can't replace the pending one about the respawn.
        if eventName == "DISPLAY_EVENT_TOAST_LINK" and not IsRespawnToast(...) then
            return
        end

        self:CaptureTimes(eventName)
        self:GetEventTimer(eventName):Start(...)
    end

    frame:SetScript("OnEvent", ProcessEventInternal)
    self.EventFrame = frame

    self:UpdateSeenScenario()
    self:UpdateDelveStatus()
    if self.isDelveInProgress then
        -- If UI Reload or Login happens in the midst of the Delve, force register required events.
        FrameUtil.RegisterFrameForEvents(self.EventFrame, baseEvents)
        self:CaptureTimes("Init")
    end
end

---@param self ProgressTracker
function ProgressTracker:UpdateSeenScenario()
    self.lastSeenScenario = IsDelveScenario() and SCENARIO_DELVE_TYPE or 0

    -- Logger:Log("[ProgressTracker] Scenario: %s", tostring(self.lastSeenScenario))
end

--- Read the status from the game without waiting for an event.
---@param self ProgressTracker
---@return boolean isInDelve
function ProgressTracker:UpdateDelveStatus()
    self.isDelveInProgress = IsDelveScenario()

    -- Logger:Log("[ProgressTracker] DelveStatus: %s", tostring(self.isDelveInProgress))
    return self.isDelveInProgress
end

--- Whether the player is in a Delve or the Labyrinth, as of the last scenario event.
---@param self ProgressTracker
---@return boolean
function ProgressTracker:IsInDelve()
    return self.isDelveInProgress
end

---@param self ProgressTracker
---@return number? # Server time at which the current Delve was first seen. `nil` outside.
function ProgressTracker:GetStartedAt()
    return self.startedAt
end

---@param self ProgressTracker
---@return number? # Server time at which the current Delve was completed. `nil` until then, and outside.
function ProgressTracker:GetCompletedAt()
    return self.completedAt
end

--- Whether the Delve the player is in is completed, i.e. its Treasure Room is open.
---@param self ProgressTracker
---@return boolean
function ProgressTracker:IsCompleted()
    return C_PartyInfo.IsDelveComplete() == true
end

--- Remember when the Delve was started and completed. Called on the events themselves, because they are processed with a delay.
--- Outside of a Delve it does nothing, so a completion right before leaving is not lost.
---@param self ProgressTracker
---@param eventName string
function ProgressTracker:CaptureTimes(eventName)
    self:UpdateDelveStatus()
    if not self.isDelveInProgress then
        local info = C_ScenarioInfo.GetScenarioInfo()
        if info then
            -- Helps to find Delve content that is not recognized.
            Logger:Log("[ProgressTracker] %s: not a Delve, scenario %s, type %s, stage %s/%s", eventName,
                tostring(info.scenarioID), tostring(info.type), tostring(info.currentStage), tostring(info.numStages))
        end
        return
    end

    local now = GetServerTime()
    local isCompleted = self:IsCompleted()

    self.startedAt = self.startedAt or now
    self.completedAt = isCompleted and (self.completedAt or now) or nil

    do
        local info = C_ScenarioInfo.GetScenarioInfo()
        Logger:Log("[ProgressTracker] %s: scenario %s, stage %s/%s, completed: %s", eventName,
            tostring(info.scenarioID), tostring(info.currentStage), tostring(info.numStages), tostring(isCompleted))
    end
end

--- Tell about the completed Delve, once.
---@param self ProgressTracker
function ProgressTracker:AnnounceCompletion()
    if not self.completedAt or self.isCompletionAnnounced then
        return
    end

    self.isCompletionAnnounced = true
    EventRegistry:TriggerEvent(DelveCompanion.Definitions.Events.PROGRESS_TRACKER.DELVE_COMPLETED, self.completedAt)
end

---@param self ProgressTracker
function ProgressTracker:ProcessEvent(eventName, ...)
    -- Logger:Log("[ProgressTracker] Processing event: %s", eventName)

    -- Completion data may be updated a little later than the event.
    self:CaptureTimes(eventName)

    if eventName == "SCENARIO_UPDATE" then
        if self.isDelveInProgress and not self.isSubscribed then
            self:UpdateSeenScenario()

            FrameUtil.RegisterFrameForEvents(self.EventFrame, baseEvents)
            self.isSubscribed = true

            EventRegistry:TriggerEvent(DelveCompanion.Definitions.Events.PROGRESS_TRACKER.DELVE_IN_PROGRESS,
                self.startedAt)
        end
        self:AnnounceCompletion()
    elseif eventName == "SCENARIO_CRITERIA_UPDATE" or eventName == "SCENARIO_COMPLETED" then
        self:AnnounceCompletion()
    elseif eventName == "DISPLAY_EVENT_TOAST_LINK" then
        -- Only the respawn toast gets here.
        EventRegistry:TriggerEvent(DelveCompanion.Definitions.Events.PROGRESS_TRACKER.DELVE_RESPAWN_ACTIVATED)

        self.EventFrame:UnregisterEvent("DISPLAY_EVENT_TOAST_LINK")
    elseif eventName == "ZONE_CHANGED_NEW_AREA" then
        if self.lastSeenScenario == SCENARIO_DELVE_TYPE and not self.isDelveInProgress then
            FrameUtil.UnregisterFrameForEvents(self.EventFrame, baseEvents)
            self.isSubscribed = false

            -- Leaving right after the completion: its own event may not be processed yet.
            self:AnnounceCompletion()
            self.startedAt = nil
            self.completedAt = nil
            self.isCompletionAnnounced = false

            EventRegistry:TriggerEvent(DelveCompanion.Definitions.Events.PROGRESS_TRACKER.DELVE_EXITED)
        end
    end
end
