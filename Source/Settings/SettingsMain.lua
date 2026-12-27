local addonName, AddonTbl = ...

---@type DelveCompanion
local DelveCompanion = AddonTbl.DelveCompanion

---@type Config
local Config = DelveCompanion.Config
---@type Definitions
local Definitions = DelveCompanion.Definitions

--- Shared, addon-independent part. See `Libs/wow-utility/Source/SettingsCore/README.md`.
---@type SettingsCore
local Core = AddonTbl.SettingsCore

--- Addon settings. The only way to read or change the saved variables: never use their global tables directly.
--- Any change triggers `Definitions.Events.SETTING_CHANGE` with `key, value, scope`.
---@class (exact) DelveCompanionSettings
---@field optionsPage SettingsCorePage?
---@field CreateRootPage fun(self: DelveCompanionSettings)
---@field CreateOptionsPage fun(self: DelveCompanionSettings)
local AddonSettings = {}
DelveCompanion.AddonSettings = AddonSettings

--- Reset Tracking Type to the default if the addon selected in the save is not available.
---@param save DelveCompanionAccountData
local function MigrateAccountSave(save)
    local types = Definitions.WaypointTrackingType
    local variables = DelveCompanion.Variables

    if (save.trackingType == types.TomTom and not variables.tomTomAvailable)
        or (save.trackingType == types.MapPinEnhanced and not variables.mpeAvailable)
    then
        save.trackingType = types.SuperTrack
    end
end

--- Create or update the saves. Requires optional dependencies to be checked.
---@param self DelveCompanionSettings
function AddonSettings:InitSaves()
    Core:InitSaves({
        changeEvent = Definitions.Events.SETTING_CHANGE,
        account = {
            global = "DelveCompanionAccountData",
            defaults = Config.DEFAULT_ACCOUNT_DATA,
            migrate = MigrateAccountSave
        },
        character = {
            global = "DelveCompanionCharacterData",
            defaults = Config.DEFAULT_CHARACTER_DATA
        }
    })
end

--- Create pages in the Blizzard Options.
---@param self DelveCompanionSettings
function AddonSettings:Init()
    self:CreateRootPage()
    self:CreateOptionsPage()
end

--- Tables are returned by reference: replace them with `Set`.
---@param self DelveCompanionSettings
---@param key string A key of [DelveCompanionAccountData](lua://DelveCompanionAccountData) or [DelveCompanionCharacterData](lua://DelveCompanionCharacterData).
---@return any
function AddonSettings:Get(key)
    return Core:Get(key)
end

---@param self DelveCompanionSettings
---@param key string
---@param value any
function AddonSettings:Set(key, value)
    Core:Set(key, value)
end

---@param self DelveCompanionSettings
---@param key string
function AddonSettings:ResetToDefault(key)
    Core:ResetToDefault(key)
end

--- Open the root page.
---@param self DelveCompanionSettings
function AddonSettings:Open()
    Core:Open()
end

--- Whether the Options page is on screen.
---@param self DelveCompanionSettings
---@return boolean
function AddonSettings:IsOptionsShown()
    return Core:IsPageShown(self.optionsPage)
end
