local addonName, AddonTbl = ...

---@type DelveCompanion
local DelveCompanion = AddonTbl.DelveCompanion

---@type Logger
local Logger = DelveCompanion.Logger
---@type Config
local Config = DelveCompanion.Config
---@type Lockit
local Lockit = DelveCompanion.Lockit

--#region Constants

---@type string
local ENABLED_SAVE_KEY = "keysCapTooltipEnabled"

--- Fired by `AreaPOIPinMixin:OnMouseEnter` once the tooltip of a map pin is shown, and again on every tooltip update while it's hovered.
---@type string
local POI_MOUSE_OVER_EVENT = "AreaPOIPin.MouseOver"

--- Min gap between the Story Variant and its status.
---@type number
local STORY_STATUS_GAP = 20

--- Distance between the right edge of a tooltip and its content.
---@type number
local TOOLTIP_RIGHT_INSET = 10
--#endregion

---@class (exact) TooltipExtension
local TooltipExtension = {}
DelveCompanion.TooltipExtension = TooltipExtension

--- Compose a text with the amount of collected currency
---@param collected number
---@param max number
---@return string
local function GetCollectedText(collected, max)
    local wrapColor = collected ~= max
        and _G["GREEN_FONT_COLOR"]
        or _G["WHITE_FONT_COLOR"]

    local text = wrapColor:WrapTextInColorCode(
        format(_G["GENERIC_FRACTION_STRING"], collected, max))

    return text
end

--- Compose a locale for [Delver's Bounty](https://www.wowhead.com/item=233071/delvers-bounty) looted this week.
---@return string # Composed locale.
local function GetMapInfoText()
    local collectedCount = 0
    if C_QuestLog.IsQuestFlaggedCompleted(Config.BOUNTY_MAP_QUEST) then
        collectedCount = 1
    end

    local weekText = strtrim(format(_G["CURRENCY_THIS_WEEK"], ""))
    local mapAmountText = GetCollectedText(collectedCount, Config.BOUNTY_MAP_MAX_PER_WEEK)

    local mapInfoText = format("%s%s", _G["NORMAL_FONT_COLOR"]:WrapTextInColorCode(weekText .. ": "), mapAmountText)

    return mapInfoText
end

--- Helper function to parse a tooltip and find a line containing the text.
---@param tooltip GameTooltip
---@param textToFind string Plain text, not a pattern.
---@return FontString|nil # The matching line, or `nil` if no matching line is found or it contains a secret value.
local function FindLineInTooltip(tooltip, textToFind)
    for i = 1, tooltip:NumLines(), 1 do
        ---@type FontString
        local line = tooltip:GetLeftLine(i)

        if line == nil then
            break
        end

        local text = line:GetText()

        if issecretvalue(text) or text == nil then
            break
        end

        if strfind(text, textToFind, 1, true) then
            return line
        end
    end

    return nil
end

---@return boolean
local function CanProcessTooltip()
    if not DelveCompanion.AddonSettings:Get(ENABLED_SAVE_KEY) then
        return false
    end
    if InCombatLockdown() then
        return false
    end

    return true
end

---@param tooltipDataHandler table [TooltipDataHandlerMixin](https://www.townlong-yak.com/framexml/live/Blizzard_SharedXMLGame/TooltipDataHandler.lua#189).
---@return table|nil data
local function GetPrimaryData(tooltipDataHandler)
    if tooltipDataHandler == nil or issecrettable(tooltipDataHandler) then
        return nil
    end

    local data = tooltipDataHandler:GetPrimaryTooltipData()
    if data == nil or issecrettable(data) then
        return nil
    end

    return data
end

--- Post Call for a `GameTooltip` of type `Enum.TooltipDataType.Item`. Used to add additional lines into the tooltip.
---@param tooltipDataHandler table [TooltipDataHandlerMixin](https://www.townlong-yak.com/framexml/live/Blizzard_SharedXMLGame/TooltipDataHandler.lua#189).
local function TooltipPostCallItem(tooltipDataHandler)
    if not CanProcessTooltip() then
        return
    end

    local primaryData = GetPrimaryData(tooltipDataHandler)

    if primaryData == nil then
        return
    end

    local tooltipId = primaryData.id
    if issecretvalue(tooltipId) then
        return
    end

    if tooltipId == Config.BOUNTY_MAP then
        -- Logger:Log("[TooltipExtension] Bounty map tooltip")

        ---@type string
        local lineToMatch = _G["ITEM_UNIQUE"]
        local line = FindLineInTooltip(tooltipDataHandler, lineToMatch)

        if line then
            local text = line:GetText()
            local mapInfoText = GetMapInfoText()

            -- The post call may run several times for the same lines, e.g. when more data is appended to the tooltip.
            if not strfind(text, mapInfoText, 1, true) then
                line:SetText(text .. "\n" .. mapInfoText)
            end
        end
    end
end

--- Text of the Story Variant status, displayed to the right of the Story Variant line in the tooltip of a Delve.
--- Together they look like a double line. Created on the first use.
---@class (exact) StoryStatusFrame : Frame
---@field Text FontString

---@type StoryStatusFrame|nil
local storyStatusFrame = nil

local function HideStoryStatus()
    if storyStatusFrame then
        storyStatusFrame:Hide()
        storyStatusFrame:ClearAllPoints()
    end
end

---@param tooltip GameTooltip
---@return StoryStatusFrame
local function GetStoryStatusFrame(tooltip)
    if not storyStatusFrame then
        ---@type StoryStatusFrame
        ---@diagnostic disable-next-line: assign-type-mismatch
        local frame = CreateFrame("Frame", nil, tooltip)
        frame.Text = frame:CreateFontString(nil, "ARTWORK", "GameTooltipText")
        frame.Text:SetPoint("TOPRIGHT")
        frame.Text:SetJustifyH("RIGHT")
        frame:Hide()
        storyStatusFrame = frame

        -- The tooltip is shared: the status must not stay when it's reused for something else.
        tooltip:HookScript("OnTooltipCleared", HideStoryStatus)
        tooltip:HookScript("OnHide", HideStoryStatus)
    end

    return storyStatusFrame
end

---@param storyStatus number A value of DelveStoryStatus.
---@return string|nil text `nil` if the status is unknown.
---@return ColorMixin|nil color
local function GetStoryStatusText(storyStatus)
    local statuses = DelveCompanion.Definitions.DelveStoryStatus
    if storyStatus == statuses.Unknown then
        return nil, nil
    end

    if storyStatus == statuses.NotCompleted then
        return Lockit.UI_DELVE_STORY_VARIANT_NOT_COMPLETED_SEQUENCE, _G["WARNING_FONT_COLOR"]
    end

    -- NotTracked variants are displayed as completed (see DelveStoryStatus).
    return Lockit.UI_DELVE_STORY_VARIANT_COMPLETED_SEQUENCE, _G["DIM_GREEN_FONT_COLOR"]
end

--- Find the Story Variant line of a Delve tooltip. The line is a UI widget inserted into the tooltip, not one of the tooltip lines.
--- Blizzard's tables and frame fields are only read here: writing to them would spread taint.
---@param tooltip GameTooltip
---@param storyVariant string Text of the line.
---@return FontString|nil
local function FindStoryLine(tooltip, storyVariant)
    local container = tooltip.widgetContainer
    if not (container and container.widgetFrames) then
        return nil
    end

    for _, widgetFrame in pairs(container.widgetFrames) do
        if widgetFrame.widgetType == Enum.UIWidgetVisualizationType.TextWithState then
            ---@type FontString
            local line = widgetFrame.Text
            local text = line:GetText()

            if not issecretvalue(text) and text == storyVariant then
                return line
            end
        end
    end

    return nil
end

--- Display the status on the right side of the tooltip, level with the Story Variant line. Widens the tooltip to fit both.
---@param tooltip GameTooltip
---@param line FontString The Story Variant line.
---@param text string
---@param color ColorMixin
local function ShowStoryStatus(tooltip, line, text, color)
    -- The line may have a fixed width: a longer text is wrapped, a shorter one leaves free space for the status.
    local lineWidth, textWidth = line:GetWidth(), line:GetUnboundedStringWidth()
    local tooltipWidth = tooltip:GetMinimumWidth()
    if issecretvalue(lineWidth) or issecretvalue(textWidth) or issecretvalue(tooltipWidth) then
        return
    end

    local frame = GetStoryStatusFrame(tooltip)
    -- UI suites may change the font of the tooltip.
    frame.Text:SetFontObject(line:GetFontObject() or _G["GameTooltipText"])
    frame.Text:SetText(text)
    frame.Text:SetTextColor(color:GetRGB())

    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", line, "TOPLEFT")
    frame:SetPoint("BOTTOMRIGHT", tooltip, "BOTTOMRIGHT", -TOOLTIP_RIGHT_INSET, 0)
    frame:Show()

    local requiredWidth = math.min(lineWidth, textWidth) + STORY_STATUS_GAP + frame.Text:GetUnboundedStringWidth()
    if requiredWidth > tooltipWidth then
        tooltip:SetMinimumWidth(requiredWidth)
        tooltip:Show()
    end
end

--- Handler of `AreaPOIPin.MouseOver`. Used to display the Story Variant status in the tooltips of Delves on the World Map.
---@param _ TooltipExtension
---@param pin table [AreaPOIPinMixin](https://www.townlong-yak.com/framexml/live/Blizzard_SharedMapDataProviders/AreaPOIDataProvider.lua)
---@param tooltipShown boolean
---@param areaPoiID number
local function OnPoiMouseOver(_, pin, tooltipShown, areaPoiID)
    HideStoryStatus()

    if not tooltipShown or issecretvalue(areaPoiID) or not CanProcessTooltip() then
        return
    end

    local record = DelveCompanion.DelvesData:GetByPoi(areaPoiID)
    if not (record and record.storyVariant) then
        return
    end

    local text, color = GetStoryStatusText(record.storyStatus)
    if not (text and color) then
        return
    end

    local tooltip = GameTooltip
    if tooltip:GetOwner() ~= pin then
        return
    end

    local line = FindStoryLine(tooltip, record.storyVariant)
    if line then
        ShowStoryStatus(tooltip, line, text, color)
    end
end

---@param self TooltipExtension
function TooltipExtension:Init()
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, TooltipPostCallItem)
    EventRegistry:RegisterCallback(POI_MOUSE_OVER_EVENT, OnPoiMouseOver, self)
end
