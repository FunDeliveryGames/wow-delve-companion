local addonName, AddonTbl = ...

---@type DelveCompanion
local DelveCompanion = AddonTbl.DelveCompanion

---@type Logger
local Logger = DelveCompanion.Logger
---@type Lockit
local Lockit = DelveCompanion.Lockit

--- Shared, addon-independent part. See `Libs/wow-utility/Source/WaypointTracker/README.md`.
---@type WaypointTracker
local Core = AddonTbl.WaypointTracker

--#region Constants

---@type string
local TRACKING_TYPE_SAVE_KEY = "trackingType"

local BOUNTIFUL_ICON_SEQUENCE = "|A:delves-bountiful:24:24|a"
local WAYPOINT_REGULAR_ATLAS_NAME = "delves-regular"
local WAYPOINT_BOUNTIFUL_ATLAS_NAME = "delves-bountiful"
local NEMESIS_TOOLTIP_SPLIT_MARKER = "~"
--#endregion

--- Waypoints to the Delves, set with the [tracking type](lua://WaypointTrackingType) selected in the options.
--- Any change triggers `Definitions.Events.WAYPOINT_CHANGED`.
---@class (exact) DelveWaypointTracker
local WaypointTracker = {}
DelveCompanion.WaypointTracker = WaypointTracker

--- Whether the waypoint must use the coordinates from the Config.
--- Blizzard removes POIs of Nemesis Delves from the map with the season change. These Delves can still be entered.
---@param record DelveRecord
---@return boolean
local function UseCoordinates(record)
    return record.config.coordinates ~= nil
        and record.parentMapID ~= nil
        and C_AreaPoiInfo.GetAreaPOIInfo(record.parentMapID, record.poiID) == nil
end

---@param record DelveRecord
---@return WaypointData
local function GetWaypointData(record)
    local data = {
        key = record.id,
        title = record.delveName,
        mapID = record.parentMapID,
        atlas = record.isBountiful and WAYPOINT_BOUNTIFUL_ATLAS_NAME or WAYPOINT_REGULAR_ATLAS_NAME
    }

    if UseCoordinates(record) then
        data.x = record.config.coordinates.x / 100
        data.y = record.config.coordinates.y / 100
    else
        data.poiID = record.poiID
    end

    return data
end

--- Requires the saves to be initialized.
---@param self DelveWaypointTracker
function WaypointTracker:Init()
    Core:Init({
        title = Lockit.UI_ADDON_NAME,
        icon = C_AddOns.GetAddOnMetadata(addonName, "IconTexture"),
        provider = DelveCompanion.AddonSettings:Get(TRACKING_TYPE_SAVE_KEY),
        changeEvent = DelveCompanion.Definitions.Events.WAYPOINT_CHANGED,
        log = function(message)
            Logger:Log("%s", message)
        end
    })

    ---@param key string
    ---@param value any
    local function OnSettingChanged(_, key, value)
        if key == TRACKING_TYPE_SAVE_KEY then
            Core:SetProvider(value)
        end
    end

    EventRegistry:RegisterCallback(DelveCompanion.Definitions.Events.SETTING_CHANGE, OnSettingChanged, self)
end

--- Whether the player has a waypoint to the Delve.
---@param self DelveWaypointTracker
---@param record DelveRecord
---@return boolean
function WaypointTracker:IsActive(record)
    return Core:IsActive(GetWaypointData(record))
end

--- Whether a click should call `Toggle`.
---@param self DelveWaypointTracker
---@return boolean
function WaypointTracker:IsToggleInput()
    return IsShiftKeyDown()
end

--- Set the waypoint to the Delve, or clear it if it's already set.
---@param self DelveWaypointTracker
---@param record DelveRecord?
function WaypointTracker:Toggle(record)
    if not record then
        return
    end

    Core:Toggle(GetWaypointData(record))
end

---@param self DelveWaypointTracker
---@param owner Frame
---@param anchor TooltipAnchor
---@param record DelveRecord?
function WaypointTracker:DisplayTooltip(owner, anchor, record)
    if not record then
        return
    end

    local tooltip = GameTooltip
    tooltip:SetOwner(owner, anchor)
    tooltip:ClearLines()

    local title = record.delveName
    local iconsSequence = ""
    local isNemesisDelve = record.kind == DelveCompanion.Definitions.DelveKind.Nemesis

    if record.isBountiful then
        iconsSequence = string.join("", iconsSequence, BOUNTIFUL_ICON_SEQUENCE)
    end

    -- Title + icons
    GameTooltip_AddColoredDoubleLine(tooltip,
        title, iconsSequence,
        _G["NORMAL_FONT_COLOR"], _G["NORMAL_FONT_COLOR"],
        true)

    -- Active story + completion state
    do
        if record.storyVariant ~= nil then
            -- NotTracked variants are displayed as completed (see DelveStoryStatus).
            local isCompleted = record.storyStatus ~= DelveCompanion.Definitions.DelveStoryStatus.NotCompleted
            local completionText = isCompleted
                and Lockit.UI_DELVE_STORY_VARIANT_COMPLETED_SEQUENCE
                or Lockit.UI_DELVE_STORY_VARIANT_NOT_COMPLETED_SEQUENCE
            local completionColor = isCompleted
                and _G["DIM_GREEN_FONT_COLOR"]
                or _G["WARNING_FONT_COLOR"]
            GameTooltip_AddColoredDoubleLine(tooltip, record.storyVariant, completionText,
                _G["NORMAL_FONT_COLOR"], completionColor, true)
        end
    end

    -- Nemesis info
    if isNemesisDelve then
        local nemesisLine, seasonLine = string.split(NEMESIS_TOOLTIP_SPLIT_MARKER,
            record.config.nemesisInfo.delveTooltipLine, 2)
        local seasonColor = record.config.nemesisInfo.isCurrentSeason
            and _G["HIGHLIGHT_FONT_COLOR"]
            or _G["QUEST_ACTIVE_TRIVIAL_GRAY"]

        GameTooltip_AddColoredDoubleLine(tooltip,
            nemesisLine, seasonLine,
            _G["NORMAL_FONT_COLOR"], seasonColor,
            true)
    end

    GameTooltip_AddBlankLineToTooltip(tooltip)
    -- Parent map
    GameTooltip_AddHighlightLine(tooltip, record.parentMapName, true)

    -- Tracking instruction
    do
        if self:IsActive(record) then
            GameTooltip_AddHighlightLine(tooltip, Lockit.UI_DELVE_INSTANCE_BUTTON_TOOLTIP_CURRENT_TEXT, true)
            GameTooltip_AddInstructionLine(tooltip, Lockit.UI_DELVE_INSTANCE_BUTTON_TOOLTIP_CLEAR_INSTRUCTION, true)
        else
            GameTooltip_AddInstructionLine(tooltip, Lockit.UI_DELVE_INSTANCE_BUTTON_TOOLTIP_CLICK_INSTRUCTION, true)
        end
    end

    -- Level restiction warning for Nemesis Delves
    if isNemesisDelve and UnitLevel("player") < record.levelRequired then
        GameTooltip_AddBlankLineToTooltip(tooltip)
        GameTooltip_AddColoredLine(tooltip,
            string.format(_G["BATTLEGROUND_REQUIRED_LEVEL_TOOLTIP"], tostring(record.levelRequired)),
            _G["WARNING_FONT_COLOR"],
            true)
    end

    tooltip:Show()
end
