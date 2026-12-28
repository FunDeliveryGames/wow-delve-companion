---@diagnostic disable: undefined-global
local T, Harness = ...

local Case = T.Suite("WeeklyStats")

local WEEK = Harness.WEEK
local DAY = Harness.DAY

-- Delve maps from Data/Config.lua, and a floor that is not there.
local DELVE, OTHER_DELVE, FLOOR, ZONE, LABYRINTH = 2269, 2249, 99001, 2248, 2647
local DELVE_TYPE = 8
local HEADER_WIDGET_TYPE = 29
local DPS, HEAL = 0, 1

--- State of the game that survives reloads.
local function NewGame()
    return {
        time = Harness.BASE_EPOCH + 12 * 3600,
        guid = "Player-1-0A",
        name = "Tester",
        party = {},
        companionID = 2,
        companionRole = HEAL,
        saves = {}
    }
end

--- Start the client: a new Lua environment which gets only the saves.
---@param game table
---@param isReload boolean?
local function StartClient(game, isReload)
    local h = Harness.New()
    local env, world = h.env, h.world
    h.game = game

    h:SetServerTime(game.time)
    world.mapFallback = true
    world.maps = {
        [ZONE] = { name = "Isle of Dorn", parentMapID = 0, mapType = 3 },
        [DELVE] = { name = "Earthcrawl Mines", parentMapID = ZONE, mapType = 4 },
        [OTHER_DELVE] = { name = "Fungal Folly", parentMapID = ZONE, mapType = 4 },
        [LABYRINTH] = { name = "The Labyrinth of Kindo'jan", parentMapID = ZONE, mapType = 4 },
        [FLOOR] = { name = "Lower Floor", parentMapID = DELVE, mapType = 4 }
    }

    env.DelveCompanionAccountData = game.saves.account
    env.DelveCompanionCharacterData = game.saves[game.guid]

    env.C_ScenarioInfo = {
        GetScenarioInfo = function()
            if game.map and not game.isScenarioLate then
                return {
                    type = game.scenarioType or DELVE_TYPE,
                    currentStage = game.stage,
                    numStages = game.numStages or 3,
                    scenarioID = game.scenarioID or 1
                }
            end
        end,
        GetScenarioStepInfo = function()
            return game.map and { widgetSetID = 500, stepID = 1 } or nil
        end
    }
    env.C_PartyInfo = {
        IsDelveComplete = function()
            return game.map ~= nil and game.isComplete == true
        end
    }
    env.FrameUtil = {
        RegisterFrameForEvents = function(frame, events)
            for _, event in ipairs(events) do frame:RegisterEvent(event) end
        end,
        UnregisterFrameForEvents = function(frame, events)
            for _, event in ipairs(events) do frame:UnregisterEvent(event) end
        end
    }
    env.hooksecurefunc = function() end
    env.GetInstanceInfo = function()
        return game.instanceName or "", "scenario", 208, "Delves", 5, 0, false, 1, 1, nil, false, game.serverID
    end
    env.C_Map.GetBestMapForUnit = function(unit)
        if unit == "player" then
            return game.map or ZONE
        end
        return game.party[unit] and game.party[unit].map
    end

    -- Units.
    env.UnitGUID = function() return game.guid end
    env.UnitName = function() return game.name, nil end
    env.UnitClassBase = function() return "MAGE", 8 end
    env.GetRealmName = function() return "Realm" end
    env.UnitExists = function(unit) return game.party[unit] ~= nil end
    env.UnitIsPlayer = function(unit) return not game.party[unit].isAI end
    env.UnitInPartyIsAI = function(unit) return game.party[unit].isAI == true end
    env.UnitIsDeadOrGhost = function() return game.isDead == true end
    env.UnitIsFeignDeath = function() return game.isFeigning == true end
    env.C_SpecializationInfo = {
        GetSpecialization = function() return 2 end,
        GetSpecializationInfo = function() return 63, "Fire", "", 1, "DAMAGER" end
    }

    -- Tier.
    env.Enum.UIWidgetVisualizationType.ScenarioHeaderDelves = HEADER_WIDGET_TYPE
    local GetPoiWidgets = env.C_UIWidgetManager.GetAllWidgetsBySetID
    env.C_UIWidgetManager.GetAllWidgetsBySetID = function(setID)
        if setID == 500 then
            return { { widgetID = 1, widgetType = 2 }, { widgetID = 7, widgetType = HEADER_WIDGET_TYPE } }
        end
        return GetPoiWidgets(setID)
    end
    env.C_UIWidgetManager.GetScenarioHeaderDelvesWidgetVisualizationInfo = function(widgetID)
        return widgetID == 7 and game.tierText and { tierText = game.tierText } or nil
    end

    -- Companion: role node 10, curio nodes 20 (combat) and 21 (utility).
    env.Enum.CompanionRoleType = { Dps = DPS, Heal = HEAL, Tank = 2 }
    env.Enum.CurioType = { Combat = 0, Utility = 1 }
    -- The game returns 0 for the ID from `GetCompanionInfoForActivePlayer`. The active companion is used without an ID.
    local function ForActiveCompanion(id, value)
        return id == nil and value or 0
    end
    env.C_DelvesUI = {
        GetActiveDelveTier = function() return { tier = game.apiTier or 0 } end,
        GetCompanionInfoForActivePlayer = function() return game.companionID end,
        GetTraitTreeForCompanion = function(id) return ForActiveCompanion(id, 874) end,
        GetRoleNodeForCompanion = function(id) return ForActiveCompanion(id, 10) end,
        GetCurioNodeForCompanion = function(curioType, id) return ForActiveCompanion(id, 20 + curioType) end,
        GetRoleSubtreeForCompanion = function(role, id) return ForActiveCompanion(id, 300 + role) end
    }
    env.C_Traits = {
        GetConfigIDByTreeID = function(treeID) return treeID ~= 0 and not game.hasNoConfig and 5 or nil end,
        GetNodeInfo = function(_, nodeID)
            if nodeID == 21 and game.hasNoUtilityCurio then
                return {}
            end
            return { activeEntry = { entryID = nodeID } }
        end,
        GetEntryInfo = function(_, entryID)
            return { definitionID = entryID }
        end,
        GetSubTreeInfo = function(_, subTreeID)
            return { isActive = subTreeID == 300 + (game.companionRole or -1) }
        end,
        GetDefinitionInfo = function(definitionID)
            return definitionID == 20 and { spellID = 1, overriddenSpellID = 1000 } or { spellID = 2000 }
        end
    }

    local addon = h:LoadAddon()
    h:LoadTiming("DelveCompanion", h.addonTable)
    h:LoadSettings()
    h:LoadFile("Source/Modules/ProgressTracker/ProgressTracker.lua", "DelveCompanion", h.addonTable)
    for _, file in ipairs({ "WeeklyStats", "RunSnapshot", "RunHistory" }) do
        h:LoadFile("Source/Modules/WeeklyStats/" .. file .. ".lua", "DelveCompanion", h.addonTable)
    end

    h.stats = addon.WeeklyStats
    h.added = {}
    env.EventRegistry:RegisterCallback(addon.Definitions.Events.WEEKLY_STATS.RUN_ADDED, function(run, character)
        h.added[#h.added + 1] = { run = run, character = character }
    end)

    addon.ProgressTracker:Init()
    addon.DelvesData:Init()
    h.stats:Init()
    h:FireEvent("PLAYER_ENTERING_WORLD", not isReload, isReload == true)

    --- Enter a Delve through its entrance.
    function h:Enter(map, serverID)
        game.map, game.stage, game.isComplete, game.serverID = map or DELVE, 1, false, serverID
        self:FireEvent("PLAYER_ENTERING_WORLD", false, false)
        self:FireEvent("SCENARIO_UPDATE", true)
        self:Advance(5)
    end

    --- Reach the Treasure Room.
    function h:Finish()
        game.isComplete = true
        self:FireEvent("SCENARIO_CRITERIA_UPDATE", 1)
    end

    function h:Leave()
        game.map, game.isComplete = nil, false
        self:FireEvent("PLAYER_ENTERING_WORLD", false, false)
        self:FireEvent("ZONE_CHANGED_NEW_AREA")
        self:Advance(5)
    end

    function h:Runs(filter)
        return self.stats.History:GetRuns(filter)
    end

    --- Close the client and start it again after `seconds`. `change` can alter the game meanwhile.
    function h:Restart(seconds, isReloadingUi, change)
        self:FireEvent("PLAYER_LOGOUT")
        game.saves.account = env.DelveCompanionAccountData
        game.saves[game.guid] = env.DelveCompanionCharacterData
        game.time = self:ServerTime() + seconds
        if change then
            change(game)
        end
        return StartClient(game, isReloadingUi)
    end

    function h:Reload(change)
        local new = self:Restart(4, true, change)
        new:Advance(12)
        return new
    end

    function h:Relog(seconds, change)
        local new = self:Restart(seconds, false, change)
        new:Advance(12)
        return new
    end

    return h
end

local function Start(change)
    local game = NewGame()
    if change then
        change(game)
    end
    local h = StartClient(game)
    h:Advance(12)
    return h, game
end

--#region Completed runs

Case("saves a completed run with its details", function()
    local h = Start(function(game)
        game.tierText = "|cffffd100Tier 8|r"
    end)
    local startedAt = h:ServerTime()
    h:Enter()
    h:Advance(595)
    h:Finish()
    h:Advance(60) -- Looting.

    T.Equals(#h:Runs(), 1)
    local run = h:Runs()[1]
    T.Equals(run.mapID, DELVE)
    T.Equals(run.tier, 8)
    T.Nil(run.tierText)
    T.Equals(run.startedAt, startedAt)
    T.Equals(run.finishedAt, startedAt + 600)
    T.Equals(run.duration, 600, "the time in the Treasure Room is not counted")
    T.Equals(run.week, h.stats.History:GetCurrentWeek())
    T.Equals(run.deaths, 0)
    T.Equals(run.players, 1)
    T.Equals(run.playersAtEnd, 1)
    T.Equals(run.spec, 63)
    T.Equals(run.role, "DAMAGER")
    T.Equals(run.companion, 2)
    T.Equals(run.companionRole, HEAL)
    T.Equals(run.combatCurio, 1000)
    T.Equals(run.utilityCurio, 2000)
    T.Nil(run.joinedLate)

    T.Nil(h.stats:GetActiveRun())
    T.Equals(#h.added, 1)
    T.Equals(h.added[1].run, run)
    T.Equals(h.added[1].character, "Player-1-0A")
end)

Case("a completed run is saved once", function()
    local h = Start()
    h:Enter()
    h:Finish()
    h:Advance(5)
    h:FireEvent("SCENARIO_COMPLETED")
    h:FireEvent("SCENARIO_UPDATE")
    h:Advance(5)
    h = h:Reload()
    h:FireEvent("SCENARIO_UPDATE")
    h:FireEvent("SCENARIO_CRITERIA_UPDATE", 1)
    h:Advance(5)
    T.Equals(#h:Runs(), 1, "after a reload in the Treasure Room")
    T.Nil(h.stats:GetActiveRun())

    h:Leave()
    T.Equals(#h:Runs(), 1)
end)

Case("the next Delve is a new run", function()
    local h = Start()
    h:Enter()
    h:Advance(95)
    h:Finish()
    h:Advance(5)
    h:Leave()
    h:Enter(OTHER_DELVE)
    h:Advance(45)
    h:Finish()
    h:Advance(5)

    T.Equals(#h:Runs(), 2)
    T.Equals(h:Runs()[1].duration, 100)
    T.Equals(h:Runs()[2].duration, 50)
    T.Equals(h:Runs()[2].mapID, OTHER_DELVE)
end)

Case("teleporting out or logging out right after the completion keeps the run", function()
    local h = Start()
    h:Enter()
    h:Finish()
    h:Leave()
    T.Equals(#h:Runs(), 1, "teleport")

    h:Enter()
    h:Finish()
    h = h:Relog(3600, function(game) game.map = nil end)
    T.Equals(#h:Runs(), 2, "logout")
    T.Nil(h.stats:GetActiveRun())
end)

Case("entering a completed Delve is ignored", function()
    local h, game = Start()
    game.map, game.stage, game.isComplete = DELVE, 3, true
    h:FireEvent("PLAYER_ENTERING_WORLD", false, false)
    h:FireEvent("SCENARIO_UPDATE", true)
    h:Advance(12)
    T.Nil(h.stats:GetActiveRun())
    T.Equals(#h:Runs(), 0)
end)

Case("joining a Delve in progress is marked", function()
    local h, game = Start()
    game.map, game.stage = DELVE, 2
    h:FireEvent("SCENARIO_UPDATE", true)
    h:Advance(5)
    h:Finish()
    h:Advance(5)
    T.True(h:Runs()[1].joinedLate)
end)
--#endregion

--#region Interrupted runs

Case("leaving discards the run", function()
    local h = Start()
    h:Enter()
    T.NotNil(h.stats:GetActiveRun())
    h:Leave()
    T.Nil(h.stats:GetActiveRun())
    T.Nil(next(h.env.DelveCompanionCharacterData.activeDelveRun), "nothing is left in the save")

    h:Enter()
    h:Advance(15)
    h:Finish()
    h:Advance(5)
    T.Equals(#h:Runs(), 1)
    T.Equals(h:Runs()[1].duration, 20, "the discarded time is not added")
end)

Case("a reload keeps the run and its time", function()
    local h = Start()
    h:Enter()
    h:Advance(95)
    h = h:Reload() -- 4 s of loading and 12 s after it.
    h:Advance(84)
    h:Finish()
    h:Advance(5)
    T.Equals(#h:Runs(), 1)
    T.Equals(h:Runs()[1].duration, 200)
    T.Nil(h:Runs()[1].joinedLate)
end)

Case("a short logout keeps the run without the offline time", function()
    local h = Start()
    h:Enter(DELVE, 77)
    h:Advance(95)
    h = h:Relog(300)
    h:Advance(88)
    h:Finish()
    h:Advance(5)
    local run = h:Runs()[1]
    T.Equals(run.duration, 200)
    T.Equals(run.finishedAt - run.startedAt, 500)
end)

Case("logging in outside discards the run", function()
    local h = Start()
    h:Enter()
    h = h:Relog(7200, function(game) game.map = nil end)
    T.Nil(h.stats:GetActiveRun())
    T.Equals(#h:Runs(), 0)
end)

Case("late scenario data after a login doesn't discard the run", function()
    local h = Start()
    h:Enter()
    h = h:Restart(60, false, function(game) game.isScenarioLate = true end)
    h:Advance(5)
    T.NotNil(h.stats:GetActiveRun(), "after the first check")
    h.game.isScenarioLate = false
    h:Advance(10)
    T.NotNil(h.stats:GetActiveRun())
    T.NotNil(h.stats.runningSince)
end)

Case("scenario data missing for a moment doesn't discard the run", function()
    local h, game = Start()
    h:Enter()
    game.isScenarioLate = true
    h:FireEvent("ZONE_CHANGED_NEW_AREA")
    h:Advance(1.5)
    T.Nil(h.stats.runningSince, "paused")
    game.isScenarioLate = false
    h:Advance(5)
    T.NotNil(h.stats.runningSince, "resumed")
end)

Case("a run of another instance is not resumed", function()
    for name, change in pairs({
        ["another Delve"] = function(game) game.map = OTHER_DELVE end,
        ["another instance ID"] = function(game) game.serverID = 78 end,
        ["an earlier stage"] = function(game) game.stage = 1 end
    }) do
        local h, game = Start()
        h:Enter(DELVE, 77)
        game.stage = 2
        h:FireEvent("SCENARIO_UPDATE", true)
        h:Advance(100)
        h:FireEvent("PLAYER_DEAD")
        T.Equals(h.stats:GetActiveRun().deaths, 1)

        h = h:Relog(60, change)
        T.Equals(h.stats:GetActiveRun().deaths, 0, name)
        T.True(h.stats:GetActiveRun().joinedLate, name)
        T.Equals(#h:Runs(), 0, name)
    end
end)

Case("a Labyrinth run is resumed in any chamber", function()
    for name, stage in pairs({ ["the next chamber"] = 1, ["between chambers"] = 0 }) do
        local h, game = Start()
        h:Enter(DELVE, 77)
        game.stage, game.scenarioID = 2, 3540
        h:FireEvent("SCENARIO_UPDATE", true)
        h:Advance(100)
        h:FireEvent("PLAYER_DEAD")

        h = h:Reload(function(state)
            state.stage = stage
            state.scenarioID = stage == 0 and 3540 or 3342
        end)
        T.Equals(h.stats:GetActiveRun().deaths, 1, name)
        T.Nil(h.stats:GetActiveRun().joinedLate, name)
    end
end)

--- Replay scenario states: { scenario, stage, number of stages, type? }. Each is reported by several events, like in the game.
local function PlayScenarios(h, states)
    for _, state in ipairs(states) do
        h.game.scenarioID, h.game.stage, h.game.numStages, h.game.scenarioType = unpack(state)
        h:FireEvent("SCENARIO_CRITERIA_UPDATE", 1)
        h:FireEvent("SCENARIO_UPDATE", true)
        h:FireEvent("SCENARIO_COMPLETED")
        h:FireEvent("SCENARIO_CRITERIA_UPDATE", 1)
        h:Advance(1.5)
    end
end

--- States of a chamber, and of choosing the next one.
local function PlayChamber(h, scenarioID, scenarioType)
    PlayScenarios(h, {
        { scenarioID, 1, 2, scenarioType }, { scenarioID, 2, 2, scenarioType },
        { scenarioID, 0, 0, scenarioType }, { scenarioID, 2, 0, scenarioType },
        { 3342, 1, 1 }, { 3342, 1, 0 }
    })
end

local function EnterLabyrinth(h)
    h.game.scenarioID, h.game.numStages = 3540, 2
    h:Enter(LABYRINTH, 77)
end

Case("counts Labyrinth chambers and the final boss in a full run", function()
    local h = Start()
    EnterLabyrinth(h)
    T.Equals(h.stats:GetActiveRun().labyrinth.chambers, 0)

    -- The order from a real run.
    for index, scenarioID in ipairs({ 3540, 3345, 3620, 3719, 3608, 3482, 3560, 3674 }) do
        PlayChamber(h, scenarioID)
        T.Equals(h.stats:GetActiveRun().labyrinth.chambers, index)
    end
    PlayScenarios(h, { { 3444, 1, 3 }, { 3444, 2, 3 }, { 3444, 3, 3 } })
    T.Nil(h.stats:GetActiveRun().labyrinth.isBossKilled, "during the fight")
    PlayScenarios(h, { { 3706, 1, 1 } })
    T.True(h.stats:GetActiveRun().labyrinth.isBossKilled)

    h.game.isComplete = true
    PlayScenarios(h, { { 3424, 1, 3 } })
    T.Equals(h:Runs()[1].labyrinth.chambers, 8)
    T.True(h:Runs()[1].labyrinth.isBossKilled)
end)

Case("counts chambers of a Labyrinth left early", function()
    local h = Start()
    EnterLabyrinth(h)
    PlayChamber(h, 3547)
    PlayChamber(h, 3664, 0) -- Without the Delve type.
    PlayChamber(h, 3547)
    h.game.isComplete = true
    PlayScenarios(h, { { 3424, 1, 3 } })
    T.Equals(h:Runs()[1].labyrinth.chambers, 3, "the same chamber twice")
    T.Nil(h:Runs()[1].labyrinth.isBossKilled)
end)

Case("a reload in the Labyrinth doesn't change the number of chambers", function()
    local h = Start()
    EnterLabyrinth(h)
    PlayChamber(h, 3547)
    PlayScenarios(h, { { 3345, 1, 2 } })
    h = h:Reload()
    PlayScenarios(h, { { 3345, 0, 0 } })
    T.Equals(h.stats:GetActiveRun().labyrinth.chambers, 2, "in a chamber")
    h = h:Reload()
    PlayScenarios(h, { { 3345, 2, 0 } })
    T.Equals(h.stats:GetActiveRun().labyrinth.chambers, 2, "in a cleared chamber")
end)

Case("a reload in a chamber without the Delve type keeps the run", function()
    local h = Start()
    EnterLabyrinth(h)
    PlayChamber(h, 3538)
    PlayScenarios(h, { { 3664, 1, 4, 0 } })
    h = h:Reload()
    h:Advance(30)
    T.NotNil(h.stats.runningSince, "resumed")

    PlayScenarios(h, { { 3664, 0, 0, 0 }, { 3664, 4, 0, 0 }, { 3342, 1, 1 } })
    T.Equals(h.stats:GetActiveRun().labyrinth.chambers, 2)
    h:Leave()
    T.Nil(h.stats:GetActiveRun(), "the exit is noticed after such a reload")
end)

Case("other Delves have no Labyrinth data", function()
    local h = Start()
    h:Enter()
    PlayScenarios(h, { { 3183, 1, 5 }, { 3183, 0, 0 } })
    T.Nil(h.stats:GetActiveRun().labyrinth)
end)

Case("a saved run is not completed by another completed Delve", function()
    local h = Start()
    h:Enter()
    h = h:Restart(60, false, function(game)
        game.map, game.isComplete = OTHER_DELVE, true
    end)
    h:FireEvent("SCENARIO_CRITERIA_UPDATE", 1)
    h:Advance(12)
    T.Equals(#h:Runs(), 0)
    T.Nil(h.stats:GetActiveRun())
end)

Case("after a crash the run starts again as incomplete", function()
    local h, game = Start()
    h:Enter()
    game.time = h:ServerTime() + 60
    h = StartClient(game) -- Without saving.
    h:Advance(12)
    T.True(h.stats:GetActiveRun().joinedLate)
end)

Case("unknown content is ignored and doesn't keep timers running", function()
    local h, game = Start()
    local idle = h:ActiveTimers()
    game.map, game.stage, game.instanceName = 99999, 1, "Some Lair"
    h:FireEvent("PLAYER_ENTERING_WORLD", false, false)
    h:FireEvent("SCENARIO_UPDATE", true)
    h:Advance(30)
    T.Nil(h.stats:GetActiveRun())
    T.Equals(h:ActiveTimers(), idle)
end)

Case("a loading screen to an unknown floor keeps the run", function()
    local h, game = Start()
    h:Enter()
    game.map = 99999
    h:FireEvent("PLAYER_ENTERING_WORLD", false, false)
    h:Advance(30)
    T.NotNil(h.stats.runningSince)
end)
--#endregion

--#region Details

Case("counts deaths once each", function()
    local h, game = Start()
    h:Enter()

    game.isFeigning = true
    h:FireEvent("PLAYER_DEAD")
    game.isFeigning = false
    T.Equals(h.stats:GetActiveRun().deaths, 0, "Feign Death")

    game.isDead = true
    h:FireEvent("PLAYER_DEAD")
    h:FireEvent("PLAYER_ALIVE") -- The spirit is released.
    h:FireEvent("PLAYER_DEAD")
    h = h:Reload()
    h:FireEvent("PLAYER_DEAD")
    T.Equals(h.stats:GetActiveRun().deaths, 1, "reloaded while dead")

    game.isDead = false
    h:FireEvent("PLAYER_UNGHOST")
    game.isDead = true
    h:FireEvent("PLAYER_DEAD")
    h:Finish()
    h:Advance(5)
    T.Equals(h:Runs()[1].deaths, 2)

    game.isDead = false
    h:FireEvent("PLAYER_ALIVE")
    h:FireEvent("PLAYER_DEAD")
    T.Equals(h:Runs()[1].deaths, 2, "after the completion")
end)

Case("counts only players that are inside", function()
    local h, game = Start()
    game.party.party1 = { isAI = true, map = DELVE }
    game.party.party2 = { map = ZONE }
    h:Enter()
    T.Equals(h.stats:GetActiveRun().players, 1, "a companion and a player outside")

    game.party.party2.map = FLOOR
    h:FireEvent("WALK_IN_DATA_UPDATE")
    h:Advance(3)
    T.Equals(h.stats:GetActiveRun().players, 2, "entered, on another floor")

    game.party.party2 = nil
    h:FireEvent("GROUP_ROSTER_UPDATE")
    h:Advance(3)
    h:Finish()
    h:Advance(5)
    T.Equals(h:Runs()[1].players, 2)
    T.Equals(h:Runs()[1].playersAtEnd, 1)
end)

Case("reads the tier from the available source and keeps it", function()
    local h, game = Start()
    game.apiTier, game.tierText = 11, "Tier 3"
    h:Enter()
    T.Equals(h.stats:GetActiveRun().tier, 11, "API")
    h:Leave()

    game.apiTier, game.tierText = 0, nil
    h:Enter()
    T.Nil(h.stats:GetActiveRun().tier)
    game.tierText = "Tier 0"
    h:FireEvent("SCENARIO_UPDATE")
    h:Advance(3)
    T.Nil(h.stats:GetActiveRun().tier, "not populated yet")
    game.tierText = "Tier 7"
    h:FireEvent("SCENARIO_UPDATE")
    h:Advance(3)
    game.tierText = nil
    h:Finish()
    h:Advance(5)
    T.Equals(h:Runs()[1].tier, 7)
    h:Leave()

    game.tierText = "??"
    h:Enter()
    h:Finish()
    h:Advance(5)
    T.Nil(h:Runs()[2].tier)
    T.Equals(h:Runs()[2].tierText, "??")
end)

Case("missing and secret data doesn't break the run", function()
    local h, game = Start()
    h.world.secretValues["Tier 5"] = true
    h.world.secretValues[1000] = true
    game.tierText = "Tier 5"
    game.hasNoUtilityCurio = true
    h:Enter()
    h:Finish()
    h:Advance(5)
    T.Nil(h:Runs()[1].tier)
    T.Nil(h:Runs()[1].tierText)
    T.Nil(h:Runs()[1].combatCurio)
    T.Nil(h:Runs()[1].utilityCurio)
    T.Equals(h:Runs()[1].companionRole, HEAL)
    h:Leave()

    game.companionRole = nil
    h:Enter()
    h:Finish()
    h:Advance(5)
    T.Nil(h:Runs()[2].companionRole, "not selected")
    game.companionRole = HEAL
    h:Leave()

    game.hasNoConfig = true
    h:Enter()
    h:Finish()
    h:Advance(5)
    T.Equals(h:Runs()[3].companion, 2)
    T.Nil(h:Runs()[3].companionRole)
    h:Leave()

    game.companionID = 0
    h:Enter()
    h:Finish()
    h:Advance(5)
    T.Nil(h:Runs()[4].companion)
end)

Case("the story and Bountiful state are taken at the start", function()
    local REGULAR_POI, BOUNTIFUL_POI = 7863, 7787
    local h = Start()
    h.world.activeDelvePois[ZONE] = { BOUNTIFUL_POI }
    h:SetVariant(BOUNTIFUL_POI, "Variant A")
    h:Enter()

    -- The daily reset.
    h.world.activeDelvePois[ZONE] = { REGULAR_POI }
    h:SetVariant(REGULAR_POI, "Variant B")
    h:FireEvent("AREA_POIS_UPDATED")
    h:Advance(5)
    T.Equals(h.addonTable.DelveCompanion.DelvesData:Get(DELVE).storyVariant, "Variant B")
    h:Finish()
    h:Advance(5)
    T.Equals(h:Runs()[1].story, "Variant A")
    T.True(h:Runs()[1].bountiful)
end)

Case("only the name of the story is saved", function()
    local REGULAR_POI = 7863
    local LINE = "Story Variant: |cnWHITE_FONT_COLOR:Invasive Glow"
    local h = Start()
    h.world.activeDelvePois[ZONE] = { REGULAR_POI }
    h:SetVariant(REGULAR_POI, LINE)
    h:FireEvent("AREA_POIS_UPDATED")
    h:Advance(5)
    h:Enter()
    h:Finish()
    h:Advance(5)
    T.Equals(h:Runs()[1].story, "Invasive Glow")
    T.Equals(h.addonTable.DelveCompanion.DelvesData:Get(DELVE).storyVariant, LINE, "tooltips need the whole line")

    local function GetStory(line)
        return h.stats.Snapshot:GetStory({ storyVariant = line })
    end
    T.Equals(GetStory("Variante : |cnWHITE_FONT_COLOR:Part 2: The Return|r"), "Part 2: The Return")
    T.Equals(GetStory("Story Variant: |cffffffffInvasive Glow|r"), "Invasive Glow")
    T.Equals(GetStory("Story Variant: Invasive Glow"), "Story Variant: Invasive Glow", "no color")
    T.Equals(GetStory("Invasive Glow|cnWHITE_FONT_COLOR:|r"), "Invasive Glow|cnWHITE_FONT_COLOR:|r", "empty name")
    T.Nil(GetStory(nil))
end)

Case("the debug command prints runs in any state", function()
    local h, game = Start()
    local env = h.env
    env.SlashCmdList = {}
    env.date = os.date
    env.strsplit = function(_, text)
        local command, arg = text:match("^(%S*)%s*(.*)$")
        return command, arg ~= "" and arg or nil
    end
    env.C_PartyInfo.IsDelveInProgress = function() return game.map ~= nil end
    env.C_DelvesUI.HasActiveDelve = env.C_PartyInfo.IsDelveInProgress
    local lines = {}
    env.print = function(text) lines[#lines + 1] = text end
    h:LoadFile("Source/Utility/SlashCmd.lua", "DelveCompanion", h.addonTable)
    local function Run(command)
        lines = {}
        env.SlashCmdList.DELVECOMPANION_SHOWDELVES(command)
        return table.concat(lines, "\n")
    end

    T.NotNil(Run("runs"):find("In Delve: false", 1, true))
    game.tierText = "Tier 8"
    h:Enter(DELVE, 77)
    local output = Run("runs")
    T.NotNil(output:find("Earthcrawl Mines (2269) | tier: 8", 1, true))
    T.NotNil(output:find("instanceServerID: 77", 1, true))
    T.NotNil(output:find("role: Heal | curios: 1000 / 2000", 1, true))
    T.NotNil(output:find("Role Heal: subtree 301 | active: true", 1, true))
    T.NotNil(output:find("Combat curio: node 20", 1, true))

    game.hasNoConfig = true
    T.NotNil(Run("runs"):find("tree 874 | config: nil", 1, true))
    game.hasNoConfig = nil

    h:Finish()
    h:Advance(5)
    T.NotNil(Run("runs"):find("duration: 5 s", 1, true))
    T.NotNil(Run("runs all"):find("Tester-Realm: 1 runs", 1, true))
    T.Nil(Run("runs"):find("chambers", 1, true))
    h:Leave()

    h:Enter(LABYRINTH)
    T.NotNil(Run("runs"):find("chambers: 0 | final boss killed: false", 1, true))
end)
--#endregion

--#region History

Case("a run belongs to the week of its completion", function()
    local h = Start()
    local firstWeek = h.stats.History:GetCurrentWeek()
    h:Enter()
    h:Finish()
    h:Advance(5)
    h:Leave()

    h:Advance(h.env.C_DateAndTime.GetSecondsUntilWeeklyReset() - 60)
    h:Enter()
    h:Advance(120)
    h:Finish()
    h:Advance(5)

    local secondWeek = h.stats.History:GetCurrentWeek()
    T.Equals(secondWeek, firstWeek + WEEK)
    T.Equals(#h:Runs(), 2, "nothing is removed on the reset")
    T.Equals(#h:Runs({ week = firstWeek }), 1)
    T.Equals(#h:Runs({ week = secondWeek }), 1)
    T.Equals(#h:Runs({ week = secondWeek + 3600 }), 1, "daylight saving time")
end)

Case("runs are filtered by the expansion of the Delve", function()
    local h = Start()
    h:Enter(DELVE)
    h:Finish()
    h:Advance(5)
    h:Leave()
    h:Enter(LABYRINTH)
    h:Finish()
    h:Advance(5)

    local tww, midnight = h.env.LE_EXPANSION_WAR_WITHIN, h.env.LE_EXPANSION_MIDNIGHT
    T.Equals(#h:Runs(), 2, "any expansion by default")
    T.Equals(#h:Runs({ expansion = tww }), 1)
    T.Equals(h:Runs({ expansion = tww })[1].mapID, DELVE)
    T.Equals(#h:Runs({ expansion = midnight }), 1)
    T.Equals(h:Runs({ expansion = midnight })[1].mapID, LABYRINTH)

    local week = h.stats.History:GetCurrentWeek()
    T.Equals(#h:Runs({ expansion = tww, week = week }), 1)
    T.Equals(#h:Runs({ expansion = tww, week = week - WEEK }), 0, "all conditions must match")

    h:Runs({ expansion = tww })[1].mapID = FLOOR
    T.Equals(#h:Runs({ expansion = tww }), 0, "unknown Delve")
    T.Equals(#h:Runs(), 2)
end)

Case("keeps characters apart and sums them up", function()
    local h, game = Start()
    game.tierText = "Tier 8"
    h:Enter()
    h:FireEvent("PLAYER_DEAD")
    h:Advance(95)
    h:Finish()
    h:Advance(5)
    h:Leave()

    h = h:Relog(60, function(state)
        state.guid, state.name, state.tierText = "Player-1-0B", "Alt", "Tier 11"
    end)
    T.Equals(#h:Runs(), 0)
    h:Enter()
    h:Advance(45)
    h:Finish()
    h:Advance(5)

    local History = h.stats.History
    T.Equals(#h:Runs(), 1)
    T.Equals(h:Runs()[1].tier, 11)
    T.Equals(#h:Runs({ character = "Player-1-0A" }), 1)
    T.Equals(h:Runs({ character = "Player-1-0A" })[1].tier, 8)
    T.Equals(#h:Runs({ character = "Player-1-0C" }), 0)

    local characters = History:GetCharacters()
    T.Equals(#characters, 2)
    T.Equals(characters[1].name, "Alt")
    T.Equals(characters[1].class, "MAGE")
    T.Equals(characters[2].key, "Player-1-0A")

    local all = h:Runs({ allCharacters = true })
    T.ListEquals({ all[1].tier, all[2].tier }, { 8, 11 })

    local summary = History:GetSummary({ allCharacters = true })
    T.ListEquals({ summary.runs, summary.duration, summary.deaths, summary.highestTier }, { 2, 150, 1, 11 })
    T.Equals(History:GetSummary({ character = "Player-1-0C" }).runs, 0)
end)

Case("runs are grouped by the day of the completion, from the newest", function()
    local h = Start()
    -- Fixed time zone: the result must not depend on the computer.
    h.env.date = function(format, time) return os.date("!" .. format, time) end
    local History = h.stats.History
    T.Equals(#History:GetRunsByDate(), 0)

    local midnight = math.floor(h.game.time / DAY) * DAY
    local function Add(mapID, finishedAt)
        History:Add({ mapID = mapID, finishedAt = finishedAt, duration = 60, deaths = 0 })
    end
    Add(DELVE, midnight - DAY)
    Add(LABYRINTH, midnight - 1)
    Add(DELVE, midnight)
    Add(LABYRINTH, midnight + DAY - 1)

    local dates = History:GetRunsByDate()
    T.Equals(#dates, 2)
    T.Equals(dates[1].key, History:GetDateKey(midnight))
    T.Equals(dates[1].time, midnight + DAY - 1, "time of the newest run")
    T.ListEquals({ dates[1].runs[1].finishedAt, dates[1].runs[2].finishedAt }, { midnight + DAY - 1, midnight })
    T.Equals(dates[2].key, History:GetDateKey(midnight - 1))
    T.ListEquals({ dates[2].runs[1].finishedAt, dates[2].runs[2].finishedAt }, { midnight - 1, midnight - DAY })

    dates = History:GetRunsByDate({ expansion = h.env.LE_EXPANSION_WAR_WITHIN })
    T.ListEquals({ #dates, #dates[1].runs, #dates[2].runs }, { 2, 1, 1 })
    T.Equals(dates[1].runs[1].mapID, DELVE)
    T.Equals(#History:GetRunsByDate({ character = "Player-1-0C" }), 0)
end)

Case("the current character is available without any runs", function()
    local h = Start()
    T.Equals(#h.stats.History:GetCharacters(), 0)

    local character = h.stats.History:GetCurrentCharacter()
    T.Equals(character.key, "Player-1-0A")
    T.Equals(character.name, "Tester")
    T.NotNil(character.realm)
    T.NotNil(character.class)
end)
--#endregion
