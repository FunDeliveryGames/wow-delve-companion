local _, AddonTbl = ...

---@type DelveCompanion
local DelveCompanion = AddonTbl.DelveCompanion

---@type Lockit
local Lockit = DelveCompanion.Lockit
---@type Config
local Config = DelveCompanion.Config
---@type Definitions
local Definitions = DelveCompanion.Definitions
---@type DelveCompanionSettings
local AddonSettings = DelveCompanion.AddonSettings
---@type SettingsCore
local Core = AddonTbl.SettingsCore

--#region Tooltips

--- Tooltip line of an optional addon: greyed out with a note when the addon is missing.
---@param line string
---@param dependencyName string
---@param isAvailable boolean
---@return string
local function DependencyLine(line, dependencyName, isAvailable)
    if isAvailable then
        return _G["NORMAL_FONT_COLOR"]:WrapTextInColorCode(line)
    end

    return format(Lockit.UI_SETTING_WAYPOINT_TRACKING_TYPE_TOOLTIP_TOMTOM_UNAVAILABLE_FORMAT,
        _G["DISABLED_FONT_COLOR"]:WrapTextInColorCode(line),
        _G["WARNING_FONT_COLOR"]:WrapTextInColorCode(format(Lockit.UI_COMMON_MISSING_ADDON_TITLE, dependencyName)))
end

---@return string
local function GetTrackingTypeTooltip()
    local names, variables = Definitions.DependencyAddonName, DelveCompanion.Variables
    local normalColor = _G["NORMAL_FONT_COLOR"]

    return string.join("\n",
        normalColor:WrapTextInColorCode(Lockit.UI_SETTING_WAYPOINT_TRACKING_TYPE_TOOLTIP_START),
        normalColor:WrapTextInColorCode(Lockit.UI_SETTING_WAYPOINT_TRACKING_TYPE_TOOLTIP_BLIZZARD),
        DependencyLine(Lockit.UI_SETTING_WAYPOINT_TRACKING_TYPE_TOOLTIP_TOMTOM, names.tomtom,
            variables.tomTomAvailable),
        DependencyLine(Lockit.UI_SETTING_WAYPOINT_TRACKING_TYPE_TOOLTIP_MPE, names.mpe, variables.mpeAvailable))
end

---@return string
local function GetUISkinTooltip()
    local names, variables = Definitions.DependencyAddonName, DelveCompanion.Variables

    local function SuiteLine(name, isAvailable)
        return DependencyLine(format(Lockit.UI_SETTING_UI_SKIN_TOOLTIP_SUITE_FORMAT, name), name, isAvailable)
    end

    return string.join("\n",
        Lockit.UI_SETTING_UI_SKIN_TOOLTIP_START,
        SuiteLine(names.elvui, variables.elvUIAvailable),
        SuiteLine(names.ellesmereui, variables.ellesmereUIAvailable),
        "",
        Lockit.UI_SETTING_UI_SKIN_TOOLTIP_RELOAD)
end
--#endregion

--#region Dropdown options

---@return SettingsCoreDropdownOption[]
local function GetTrackingTypeOptions()
    local types, variables = Definitions.WaypointTrackingType, DelveCompanion.Variables

    local options = { {
        value = types.SuperTrack,
        name = Lockit.UI_SETTING_WAYPOINT_TRACKING_OPTION_BLIZZARD_NAME,
        tooltip = Lockit.UI_SETTING_WAYPOINT_TRACKING_OPTION_BLIZZARD_DESCRIPTION
    } }
    if variables.tomTomAvailable then
        table.insert(options, {
            value = types.TomTom,
            name = Lockit.UI_SETTING_WAYPOINT_TRACKING_OPTION_TOMTOM_NAME,
            tooltip = Lockit.UI_SETTING_WAYPOINT_TRACKING_OPTION_TOMTOM_DESCRIPTION
        })
    end
    if variables.mpeAvailable then
        table.insert(options, {
            value = types.MapPinEnhanced,
            name = Lockit.UI_SETTING_WAYPOINT_TRACKING_OPTION_MPE_NAME,
            tooltip = Lockit.UI_SETTING_WAYPOINT_TRACKING_OPTION_MPE_DESCRIPTION
        })
    end

    return options
end

---@return SettingsCoreDropdownOption[]
local function GetDundunLesserRewardOptions()
    local ids = Config.AFFIX_DUNDUN_OPTION_IDS
    local undercoinInfo = C_CurrencyInfo.GetCurrencyInfo(Config.UNDERCOIN_CURRENCY_CODE)
    local voidlightMarlInfo = C_CurrencyInfo.GetCurrencyInfo(Config.VOIDLIGHT_MARL_CURRENCY_CODE)

    return {
        {
            value = ids.none,
            name = Lockit.UI_SETTING_DUNDUN_LESSER_REWARD_OPTION_NONE_NAME,
            tooltip = Lockit.UI_SETTING_DUNDUN_LESSER_REWARD_OPTION_NONE_DESCRIPTION
        },
        {
            value = ids.undercoin,
            name = string.format(Lockit.UI_SETTING_DUNDUN_LESSER_REWARD_OPTION_UNDERCOIN_NAME,
                undercoinInfo.iconFileID, undercoinInfo.name),
            tooltip = Lockit.UI_SETTING_DUNDUN_LESSER_REWARD_OPTION_UNDERCOIN_DESCRIPTION
        },
        {
            value = ids.voidlightMarl,
            name = string.format(Lockit.UI_SETTING_DUNDUN_LESSER_REWARD_OPTION_VOIDLIGHT_MARL_NAME,
                voidlightMarlInfo.iconFileID, voidlightMarlInfo.name),
            tooltip = Lockit.UI_SETTING_DUNDUN_LESSER_REWARD_OPTION_VOIDLIGHT_MARL_DESCRIPTION
        },
        {
            value = ids.valeeraExp,
            name = Lockit.UI_SETTING_DUNDUN_LESSER_REWARD_OPTION_VALEERA_EXP_NAME,
            tooltip = Lockit.UI_SETTING_DUNDUN_LESSER_REWARD_OPTION_VALEERA_EXP_DESCRIPTION
        },
        {
            value = ids.decor,
            name = Lockit.UI_SETTING_DUNDUN_LESSER_REWARD_OPTION_DECOR_NAME,
            tooltip = Lockit.UI_SETTING_DUNDUN_LESSER_REWARD_OPTION_DECOR_DESCRIPTION
        }
    }
end
--#endregion

--#region Sections

---@param page SettingsCorePage
local function AddInDelveWidgetRows(page)
    local PARENT = "inDelveWidgetEnabled"

    page:CheckboxWithButton(PARENT, {
        name = Lockit.UI_SETTING_IN_DELVE_WIDGET_CONTROL_NAME,
        tooltip = Lockit.UI_SETTING_IN_DELVE_WIDGET_CONTROL_TOOLTIP,
        buttonText = Lockit.UI_SETTING_IN_DELVE_WIDGET_RESET_BUTTON_TEXT,
        buttonRequiresSet = true,
        onButtonClick = function()
            AddonSettings:ResetToDefault("inDelveWidgetPoint")
        end
    })

    page:Dropdown("inDelveWidgetDisplayRule", {
        name = Lockit.UI_SETTING_IN_DELVE_WIDGET_DISPLAY_RULE_NAME,
        tooltip = Lockit.UI_SETTING_IN_DELVE_WIDGET_DISPLAY_RULE_TOOLTIP,
        parent = PARENT,
        options = {
            {
                value = Definitions.InDelveWidgetDisplayRule.left,
                name = Lockit.UI_SETTING_IN_DELVE_WIDGET_DISPLAY_RULE_OPTION_LEFT_NAME,
                tooltip = Lockit.UI_SETTING_IN_DELVE_WIDGET_DISPLAY_RULE_OPTION_LEFT_DESCRIPTION
            },
            {
                value = Definitions.InDelveWidgetDisplayRule.right,
                name = Lockit.UI_SETTING_IN_DELVE_WIDGET_DISPLAY_RULE_OPTION_RIGHT_NAME,
                tooltip = Lockit.UI_SETTING_IN_DELVE_WIDGET_DISPLAY_RULE_OPTION_RIGHT_DESCRIPTION
            },
            {
                value = Definitions.InDelveWidgetDisplayRule.custom,
                name = Lockit.UI_SETTING_IN_DELVE_WIDGET_DISPLAY_RULE_OPTION_CUSTOM_NAME,
                tooltip = Lockit.UI_SETTING_IN_DELVE_WIDGET_DISPLAY_RULE_OPTION_CUSTOM_DESCRIPTION
            }
        }
    })

    page:Dropdown("inDelveWidgetLayout", {
        name = Lockit.UI_SETTING_IN_DELVE_WIDGET_LAYOUT_NAME,
        tooltip = Lockit.UI_SETTING_IN_DELVE_WIDGET_LAYOUT_TOOLTIP,
        parent = PARENT,
        options = {
            {
                value = Definitions.InDelveWidgetLayout.vertical,
                name = Lockit.UI_SETTING_IN_DELVE_WIDGET_LAYOUT_OPTION_VERTICAL_NAME,
                tooltip = Lockit.UI_SETTING_IN_DELVE_WIDGET_LAYOUT_OPTION_VERTICAL_DESCRIPTION
            },
            {
                value = Definitions.InDelveWidgetLayout.horizontal,
                name = Lockit.UI_SETTING_IN_DELVE_WIDGET_LAYOUT_OPTION_HORIZONTAL_NAME,
                tooltip = Lockit.UI_SETTING_IN_DELVE_WIDGET_LAYOUT_OPTION_HORIZONTAL_DESCRIPTION
            }
        }
    })

    page:Slider("inDelveWidgetScale", {
        name = Lockit.UI_SETTING_IN_DELVE_WIDGET_SCALE_NAME,
        tooltip = Lockit.UI_SETTING_IN_DELVE_WIDGET_SCALE_TOOLTIP,
        parent = PARENT,
        min = 0.5,
        max = 3.0,
        step = 0.1,
        format = function(value)
            return string.format("%d%%", math.floor(value * 100 + 0.5))
        end
    })
end

---@param page SettingsCorePage
local function AddAutoEnterRows(page)
    local PARENT = "delveAutoEnterEnabled"

    page:Checkbox(PARENT, {
        name = Lockit.UI_SETTING_DELVE_AUTO_ENTER_CONTROL_NAME,
        tooltip = Lockit.UI_SETTING_DELVE_AUTO_ENTER_CONTROL_TOOLTIP
    })

    page:Slider("delveAutoEnterTier", {
        name = _G["GARRISON_TIER"],
        tooltip = Lockit.UI_SETTING_DELVE_AUTO_ENTER_TIER_TOOLTIP,
        parent = PARENT,
        min = 1,
        max = DelveCompanion:GetDelvesMaxTier(),
        step = 1
    })

    -- The actual range is based on common sense. 0 for players who don't want to wait at all. 10 - presumably enough for players who may want to cancel it.
    page:Slider("delveAutoEnterDelaySec", {
        name = Lockit.UI_SETTING_DELVE_AUTO_ENTER_DELAY_NAME,
        tooltip = Lockit.UI_SETTING_DELVE_AUTO_ENTER_DELAY_TOOLTIP,
        parent = PARENT,
        min = 0,
        max = 10,
        step = 1,
        format = function(value)
            return string.format(_G["D_SECONDS"], value)
        end
    })
end

---@param page SettingsCorePage
local function AddDundunRows(page)
    local PARENT = "dundunAutoSelectAbundant"

    page:Checkbox(PARENT, {
        name = Lockit.UI_SETTING_DUNDUN_AUTO_SELECT_ABUNDANT_NAME,
        tooltip = Lockit.UI_SETTING_DUNDUN_AUTO_SELECT_ABUNDANT_TOOLTIP
    })

    page:Dropdown("dundunLesserRewardOption", {
        name = Lockit.UI_SETTING_DUNDUN_LESSER_REWARD_OPTION_NAME,
        tooltip = Lockit.UI_SETTING_DUNDUN_LESSER_REWARD_OPTION_TOOLTIP,
        parent = PARENT,
        options = GetDundunLesserRewardOptions
    })
end

---@param page SettingsCorePage
local function AddAccountSection(page)
    page:Section(Lockit.UI_SETTINGS_SECTION_TITLE_ACCOUNT)

    page:Checkbox("minimapIconEnabled", {
        name = Lockit.UI_SETTING_MINIMAP_ICON_NAME,
        tooltip = Lockit.UI_SETTING_MINIMAP_ICON_TOOLTIP
    })
    page:Checkbox("delvesListInfoWidgetsEnabled", {
        name = Lockit.UI_SETTING_DELVE_PROGRESS_WIDGETS_NAME,
        tooltip = Lockit.UI_SETTING_DELVES_LIST_INFO_WIDGETS_TOOLTIP
    })
    page:Dropdown("trackingType", {
        name = Lockit.UI_SETTING_WAYPOINT_TRACKING_TYPE_NAME,
        tooltip = GetTrackingTypeTooltip,
        options = GetTrackingTypeOptions
    })

    AddInDelveWidgetRows(page)

    page:Checkbox("displayStoryStatusInGossip", {
        name = Lockit.UI_SETTING_STORY_STATUS_IN_GOSSIP_NAME,
        tooltip = Lockit.UI_SETTING_STORY_STATUS_IN_GOSSIP_TOOLTIP
    })

    AddAutoEnterRows(page)

    page:Checkbox("delveAutoExitEnabled", {
        name = Lockit.UI_SETTING_DELVE_AUTO_EXIT_CONTROL_NAME,
        tooltip = Lockit.UI_SETTING_DELVE_AUTO_EXIT_CONTROL_TOOLTIP
    })

    if not DelveCompanion.Variables.isPTR then
        AddDundunRows(page)
    end

    page:Checkbox("labyrinthAutoEnterChambers", {
        name = Lockit.UI_SETTING_LABYRINTH_AUTO_ENTER_CHAMBERS_NAME,
        tooltip = Lockit.UI_SETTING_LABYRINTH_AUTO_ENTER_CHAMBERS_TOOLTIP
    })

    -- The setting applies on reload.
    page:CheckboxWithButton("uiSkinEnabled", {
        name = Lockit.UI_SETTING_UI_SKIN_NAME,
        tooltip = GetUISkinTooltip,
        buttonText = _G["RELOADUI"],
        onButtonClick = function()
            C_UI.Reload()
        end
    })
end

---@param page SettingsCorePage
local function AddCharacterSection(page)
    page:Section(Lockit.UI_SETTINGS_SECTION_TITLE_CHARACTER)

    page:Checkbox("keysCapTooltipEnabled", {
        name = Lockit.UI_SETTING_TOOLTIP_EXTENSION_NAME,
        tooltip = Lockit.UI_SETTING_TOOLTIP_EXTENSION_TOOLTIP
    })
end

---@param page SettingsCorePage
local function AddDebugSection(page)
    page:Section(_G["BINDING_HEADER_DEBUG"])

    page:Checkbox("logsEnabled", {
        name = Lockit.UI_SETTING_LOGS_NAME,
        tooltip = Lockit.UI_SETTING_LOGS_TOOLTIP
    })
end
--#endregion

---@param self DelveCompanionSettings
function AddonSettings:CreateOptionsPage()
    self.optionsPage = Core:AddOptionsPage(function(page)
        AddAccountSection(page)
        AddCharacterSection(page)
        AddDebugSection(page)
    end)
end
