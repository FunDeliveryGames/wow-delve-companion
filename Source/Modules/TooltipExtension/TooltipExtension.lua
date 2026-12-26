local addonName, AddonTbl = ...

---@type DelveCompanion
local DelveCompanion = AddonTbl.DelveCompanion

---@type Logger
local Logger = DelveCompanion.Logger
---@type Config
local Config = DelveCompanion.Config

--#region Constants

---@type string
local ENABLED_SAVE_KEY = "keysCapTooltipEnabled"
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

---@param self TooltipExtension
function TooltipExtension:Init()
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, TooltipPostCallItem)
end
