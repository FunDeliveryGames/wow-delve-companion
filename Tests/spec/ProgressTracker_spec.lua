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
            return h.scenarioType and { type = h.scenarioType } or nil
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
