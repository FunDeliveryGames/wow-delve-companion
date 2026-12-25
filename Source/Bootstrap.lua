local addonName, AddonTbl = ...

---@type DelveCompanion
local DelveCompanion = AddonTbl.DelveCompanion
---@type Logger
local Logger = DelveCompanion.Logger
---@type Config
local Config = DelveCompanion.Config
---@type DelveCompanionSettings
local AddonSettings = DelveCompanion.AddonSettings

--#region Constants

--- Account setting turning UISkin on/off. Read by UISkin once, on init.
---@type string
local UI_SKIN_SAVE_KEY = "uiSkinEnabled"
--#endregion

-- Check whether optional dependencies are loaded.
local function CheckOptionalDependencies()
    local waypoints = AddonTbl.WaypointTracker
    DelveCompanion.Variables.tomTomAvailable = waypoints:IsAvailable(waypoints.Provider.TomTom)
    DelveCompanion.Variables.mpeAvailable = waypoints:IsAvailable(waypoints.Provider.MapPinEnhanced)
    DelveCompanion.Variables.elvUIAvailable = ElvUI ~= nil
    DelveCompanion.Variables.ellesmereUIAvailable = EllesmereUI ~= nil
end

local function OnAddonLoaded()
    -- Logger:Log("[DelveCompanion Bootstrap] OnAddonLoaded start...")

    CheckOptionalDependencies() -- Should be before any other initializations!

    AddonSettings:InitSaves() -- Should be before anything reads a setting.
    Logger:Init()

    -- Before any frame is created. Also waits for PLAYER_LOGIN to give up a suite that never reports ready.
    DelveCompanion.UISkin:Init({
        defaultEnabled = AddonSettings:Get(UI_SKIN_SAVE_KEY),
        log = function(message)
            Logger:Log("%s", message)
        end
    })

    DelveCompanion.WaypointTracker:Init()
    DelveCompanion.InDelveWidget:PreloadFrame()

    -- Logger:Log("[DelveCompanion Bootstrap] OnAddonLoaded finish")
end

local function OnPlayerLogin()
    -- Logger:Log("[DelveCompanion Bootstrap] OnPlayerLogin start...")

    AddonSettings:Init()
    DelveCompanion.MinimapIcon:Init()

    DelveCompanion.Variables.maxLevelReached =
        UnitLevel("player") == GetMaxLevelForExpansionLevel(Config.DELVES_MIN_EXPANSION)

    DelveCompanion.ProgressTracker:Init()
    DelveCompanion.InDelveWidget:Init()
    DelveCompanion.GossipExtension:Init()
    DelveCompanion.PlayerChoiceExtension:Init()

    DelveCompanion.DelvesData:Init()
    DelveCompanion_TooltipExtension_Init()

    EventUtil.ContinueOnAddOnLoaded(DelveCompanion.Definitions.DependencyAddonName.encounterJournal,
        function()
            DelveCompanion.EJExtension:Init()
        end
    )

    -- Logger:Log("[DelveCompanion Bootstrap] OnPlayerLogin finish")
end

-- 1st
EventUtil.ContinueOnAddOnLoaded(addonName, function()
    OnAddonLoaded()
end)

-- 2nd
EventRegistry:RegisterFrameEventAndCallback("PLAYER_LOGIN", function()
    OnPlayerLogin()
end)
