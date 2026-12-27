---@diagnostic disable: undefined-global
local T, Harness = ...

local Case = T.Suite("ProgressTracker")

local DELVE = 8
local RESPAWN_TOAST = "|Hspell:433110|h"
local OTHER_TOAST = "|Hspell:1|h"

--- Load the tracker.
---@param scenarioType number? Scenario the player is in on login.
local function Start(scenarioType)
    local h = Harness.New()
    local env = h.env
    h.scenarioType = scenarioType
    h.delveComplete = false

    env.C_ScenarioInfo = {
        GetScenarioInfo = function()
            return h.scenarioType and { type = h.scenarioType, scenarioID = h.scenarioID, uiTextureKit = h.textureKit } or nil
        end
    }
    env.C_PartyInfo = {
        IsDelveComplete = function()
            return h.delveComplete
        end
    }
    env.FrameUtil = {
        RegisterFrameForEvents = function(frame, events)
            for _, event in ipairs(events) do
                frame:RegisterEvent(event)
            end
        end,
        UnregisterFrameForEvents = function(frame, events)
            for _, event in ipairs(events) do
                frame:UnregisterEvent(event)
            end
        end
    }
    env.hooksecurefunc = function() end

    local addon = h:LoadAddon()
    h:LoadTiming("DelveCompanion", h.addonTable)
    h:LoadFile("Source/Modules/ProgressTracker/ProgressTracker.lua", "DelveCompanion", h.addonTable)

    h.fired = {}
    for name, event in pairs(addon.Definitions.Events.PROGRESS_TRACKER) do
        env.EventRegistry:RegisterCallback(event, function()
            h.fired[#h.fired + 1] = name
        end)
    end

    addon.ProgressTracker:Init()
    return h, addon.ProgressTracker
end

Case("tracks entering and leaving a Delve", function()
    local h = Start()

    h.scenarioType = DELVE
    h:FireEvent("SCENARIO_UPDATE", true)
    T.Equals(#h.fired, 0, "processed with a delay")
    h:Advance(1)
    T.ListEquals(h.fired, { "DELVE_IN_PROGRESS" })

    h.scenarioType = nil
    h:FireEvent("ZONE_CHANGED_NEW_AREA")
    h:Advance(1)
    T.ListEquals(h.fired, { "DELVE_IN_PROGRESS", "DELVE_EXITED" })
end)

Case("Labyrinth chambers without the Delve type are a Delve", function()
    local h, tracker = Start(DELVE)
    h.scenarioType, h.scenarioID = 0, 3664
    h:FireEvent("ZONE_CHANGED_NEW_AREA")
    h:FireEvent("SCENARIO_UPDATE", true)
    h:Advance(5)
    T.True(tracker.isDelveInProgress)
    T.ListEquals(h.fired, { "DELVE_IN_PROGRESS" }, "not exited")

    -- A new chamber, on both maps of the Labyrinth.
    h.scenarioID = 99999
    h.world.mapFallback = true
    h.world.maps = { [2648] = { name = "Lower Floor", parentMapID = 2647, mapType = 4 } }
    h.addonTable.DelveCompanion.DelvesData:Init()
    for _, mapID in ipairs({ 2647, 2648 }) do
        h.env.C_Map.GetBestMapForUnit = function() return mapID end
        tracker:UpdateDelveStatus()
        T.True(tracker.isDelveInProgress, "map " .. mapID)
    end

    h.env.C_Map.GetBestMapForUnit = function() return 2269 end
    tracker:UpdateDelveStatus()
    T.False(tracker.isDelveInProgress, "the map of another Delve")

    h.env.C_Map.GetBestMapForUnit = function() return nil end
    tracker:UpdateDelveStatus()
    T.False(tracker.isDelveInProgress, "another scenario")

    h.scenarioType, h.textureKit = DELVE, "ritual"
    h.env.C_Map.GetBestMapForUnit = function() return 2647 end
    tracker:UpdateDelveStatus()
    T.False(tracker.isDelveInProgress, "Ritual Site")
end)

Case("a burst of criteria updates uses one timer and completes the Delve once", function()
    local h = Start(DELVE)
    local idle = h:ActiveTimers()

    h.delveComplete = true
    for _ = 1, 20 do
        h:FireEvent("SCENARIO_CRITERIA_UPDATE", 1)
    end
    T.Equals(h:ActiveTimers() - idle, 1)

    h:Advance(5)
    T.ListEquals(h.fired, { "DELVE_COMPLETED" })
end)

Case("different events don't replace each other", function()
    local h = Start(DELVE)

    h.scenarioType = nil
    h:FireEvent("ZONE_CHANGED_NEW_AREA")
    h:FireEvent("SCENARIO_CRITERIA_UPDATE", 1)
    h:FireEvent("SCENARIO_UPDATE")
    h:Advance(1)
    T.ListEquals(h.fired, { "DELVE_EXITED" })
end)

Case("the respawn toast is detected among other toasts", function()
    local h = Start(DELVE)

    h:FireEvent("DISPLAY_EVENT_TOAST_LINK", OTHER_TOAST)
    h:Advance(2)
    T.Equals(#h.fired, 0)

    h:FireEvent("DISPLAY_EVENT_TOAST_LINK", RESPAWN_TOAST)
    h:Advance(0.5)
    h:FireEvent("DISPLAY_EVENT_TOAST_LINK", OTHER_TOAST)
    h:Advance(0.5)
    T.ListEquals(h.fired, { "DELVE_RESPAWN_ACTIVATED" })
end)

Case("passes the whole event payload", function()
    local h, tracker = Start()
    local payload
    tracker.ProcessEvent = function(_, ...)
        payload = { ... }
    end

    h:FireEvent("SCENARIO_UPDATE", "a", "b", "c")
    h:Advance(1)
    T.ListEquals(payload, { "SCENARIO_UPDATE", "a", "b", "c" })
end)

Case("any scenario event completes the Delve, once and with the time of the event", function()
    for _, event in ipairs({ "SCENARIO_CRITERIA_UPDATE", "SCENARIO_UPDATE", "SCENARIO_COMPLETED" }) do
        local h, tracker = Start()
        local events = h.addonTable.DelveCompanion.Definitions.Events.PROGRESS_TRACKER
        local startedAt, completedAt
        h.env.EventRegistry:RegisterCallback(events.DELVE_IN_PROGRESS, function(time) startedAt = time end, nil)
        h.env.EventRegistry:RegisterCallback(events.DELVE_COMPLETED, function(time) completedAt = time end, nil)

        local base = h:ServerTime()
        h.scenarioType = DELVE
        h:FireEvent("SCENARIO_UPDATE", true)
        h:Advance(10)
        h.delveComplete = true
        h:FireEvent(event)
        h:Advance(5)
        h:FireEvent("SCENARIO_UPDATE")
        h:FireEvent("SCENARIO_CRITERIA_UPDATE", 1)
        h:Advance(5)

        T.ListEquals(h.fired, { "DELVE_IN_PROGRESS", "DELVE_COMPLETED" }, event)
        T.Equals(startedAt, base, event)
        T.Equals(completedAt, base + 10, event)
        T.True(tracker:IsCompleted())
    end
end)

Case("completion right before leaving is announced before the exit", function()
    local h, tracker = Start(DELVE)
    h.delveComplete = true
    h:FireEvent("SCENARIO_CRITERIA_UPDATE", 1)
    h.scenarioType, h.delveComplete = nil, false
    h:FireEvent("ZONE_CHANGED_NEW_AREA")
    h:Advance(0.5)
    h:FireEvent("SCENARIO_CRITERIA_UPDATE", 1) -- Postpones the event above, so the exit is processed first.
    h:Advance(5)
    T.ListEquals(h.fired, { "DELVE_COMPLETED", "DELVE_EXITED" })
    T.Nil(tracker.completedAt)
    T.Nil(tracker.startedAt)
end)

Case("the next Delve is announced again", function()
    local h = Start()
    for _ = 1, 2 do
        h.scenarioType, h.delveComplete = DELVE, false
        h:FireEvent("SCENARIO_UPDATE", true)
        h:Advance(5)
        h.delveComplete = true
        h:FireEvent("SCENARIO_CRITERIA_UPDATE", 1)
        h:Advance(5)
        h.scenarioType, h.delveComplete = nil, false
        h:FireEvent("ZONE_CHANGED_NEW_AREA")
        h:Advance(5)
    end
    local once = { "DELVE_IN_PROGRESS", "DELVE_COMPLETED", "DELVE_EXITED" }
    T.ListEquals(h.fired, { once[1], once[2], once[3], once[1], once[2], once[3] })
end)
