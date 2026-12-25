local _, AddonTbl = ...

---@type DelveCompanion
local DelveCompanion = AddonTbl.DelveCompanion

---@type Lockit
local Lockit = DelveCompanion.Lockit
---@type SettingsCore
local Core = AddonTbl.SettingsCore

--#region Constants

---@type string
local BOUNTIFUL_ICON_SEQUENCE = "|A:delves-bountiful:16:16|a"

---@type string
local FLAG_PATH = "Interface\\AddOns\\DelveCompanion\\Libs\\wow-utility\\Images\\Flags\\lang_flag_"

---@type SettingsCoreTranslator[]
local TRANSLATORS = {
    { icon = FLAG_PATH .. "russian", names = "ZamestoTV, Hollicsh" }, -- ruRU
    { icon = FLAG_PATH .. "chinese", names = "XingDvD" },             -- zhCN
    { icon = FLAG_PATH .. "chinese", names = "BlueNightSky" },        -- zhTW
    { icon = FLAG_PATH .. "german",  names = "Dionys" },              -- deDE
    { icon = FLAG_PATH .. "spanish", names = "Romanv" }               -- esES
}
--#endregion

---@param link Link
---@param tooltip string
---@return SettingsCoreLink
local function CreateLink(link, tooltip)
    return { name = link.name, url = link.url, tooltip = tooltip }
end

---@param self DelveCompanionSettings
function DelveCompanion.AddonSettings:CreateRootPage()
    local links = DelveCompanion.Definitions.Links

    Core:CreateRootPage({
        title = Lockit.UI_ADDON_NAME,
        categoryName = string.format("%s %s", Lockit.UI_ADDON_NAME, BOUNTIFUL_ICON_SEQUENCE),
        slashCommands = string.join("\n",
            Lockit.UI_SETTINGS_SLASH_CMD_TEXT,
            Lockit.UI_SETTINGS_SLASH_CMD_SHOWDELVES),
        translators = {
            title = Lockit.UI_SETTINGS_TRANSLATION_TITLE,
            list = TRANSLATORS
        },
        links = {
            title = Lockit.UI_SETTINGS_LINKS_TITLE,
            popupText = Lockit.UI_SETTINGS_ADDON_LINK_POPUP_TEXT,
            list = {
                CreateLink(links.CurseForge, Lockit.UI_SETTINGS_ADDON_LINK_TOOLTIP_CURSEFORGE),
                CreateLink(links.Wago, Lockit.UI_SETTINGS_ADDON_LINK_TOOLTIP_WAGO),
                CreateLink(links.WoWInt, Lockit.UI_SETTINGS_ADDON_LINK_TOOLTIP_WOWINT),
                CreateLink(links.GitHub, Lockit.UI_SETTINGS_ADDON_LINK_TOOLTIP_GITHUB)
            }
        },
        onLinkButton = function(button)
            DelveCompanion.UISkin:Apply("SettingsButton", button)
        end
    })
end
