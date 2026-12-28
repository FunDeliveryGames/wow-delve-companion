local _, AddonTbl = ...

---@type DelveCompanion
local DelveCompanion = AddonTbl.DelveCompanion

---@type Config
local Config = DelveCompanion.Config

--#region Constants

-- TODO: Move the texts to the Lockit.
---@type string
local TITLE_TEXT = "History"
---@type string
local FOOTER_TEXT = "Runs are saved locally. Make backups to avoid losing it."
---@type string
local EMPTY_TEXT = "No completed Delves"

---@type table<number, string> Atlases by LE_EXPANSION. The same ones are used in the Encounter Journal.
--- Its `GetEJTierData` is not used, because it's available only after the journal is loaded.
local EXPANSION_BACKGROUNDS = {
    [LE_EXPANSION_WAR_WITHIN] = "UI-EJ-TheWarWithin",
    [LE_EXPANSION_MIDNIGHT] = "UI-EJ-Midnight"
}

---@type number
local LIST_PADDING = 4
---@type number
local ROW_SPACING = 4
--#endregion

--- Encounter Journal tiers are expansions starting from 1. "Current Season" is the last one, after the current expansion.
---@param tier number
---@return number expansion LE_EXPANSION.
local function GetTierExpansion(tier)
    return math.min(tier - 1, LE_EXPANSION_LEVEL_CURRENT)
end

--- A window with completed Delves of the current character.
--- Created on demand: use [GetWeeklyStatsFrame](lua://DelveCompanion.GetWeeklyStatsFrame).
---@class (exact) WeeklyStatsFrame : WeeklyStatsFrameXml
---@field selectedTier number Encounter Journal tier selected in the dropdown. Independent from the one selected in the journal.
DelveCompanion_WeeklyStatsFrameMixin = {}

---@param self WeeklyStatsFrame
function DelveCompanion_WeeklyStatsFrameMixin:SetupExpansionDropdown()
    local function IsSelected(tier)
        return tier == self.selectedTier
    end

    local function SetSelected(tier)
        self.selectedTier = tier
        self:Refresh()
    end

    self.Header.ExpansionDropdown:SetupMenu(function(_, rootDescription)
        for tier = Config.DELVES_MIN_EXPANSION + 1, EJ_GetNumTiers() - 1 do
            local text = EJ_GetTierInfo(tier)
            rootDescription:CreateRadio(text, IsSelected, SetSelected, tier)
        end
    end)
end

---@param self WeeklyStatsFrame
function DelveCompanion_WeeklyStatsFrameMixin:SetupRunsList()
    local view = CreateScrollBoxListLinearView(LIST_PADDING, LIST_PADDING, 0, 0, ROW_SPACING)

    ---@param row WeeklyStatsRunRow
    ---@param run DelveRun
    view:SetElementInitializer("DelveCompanionWeeklyStatsRunRowTemplate", function(row, run)
        row:Init(run)
    end)

    ScrollUtil.InitScrollBoxListWithScrollBar(self.RunsList, self.ScrollBar, view)
end

---@param self WeeklyStatsFrame
function DelveCompanion_WeeklyStatsFrameMixin:OnLoad()
    ---@see DefaultPanelBaseTemplate Blizzard's template
    ---@diagnostic disable-next-line undefined-field
    self.TitleContainer.TitleText:SetText(TITLE_TEXT)
    self.Footer.Text:SetText(FOOTER_TEXT)
    self.EmptyState.Text:SetText(EMPTY_TEXT)

    self.selectedTier = EJ_GetNumTiers() - 1
    self:SetupExpansionDropdown()
    self:SetupRunsList()
end

---@param self WeeklyStatsFrame
---@param retainScrollPosition boolean? Keep the scroll position (used when a run is added).
function DelveCompanion_WeeklyStatsFrameMixin:Refresh(retainScrollPosition)
    local expansion = GetTierExpansion(self.selectedTier)

    -- Both functions return more values, which must not be passed on.
    local name = UnitName("player")
    local class = UnitClassBase("player")
    self.Header.CharacterName:SetText(C_ClassColor.GetClassColor(class):WrapTextInColorCode(name))

    local background = EXPANSION_BACKGROUNDS[expansion]
    if background then
        self.Background:SetAtlas(background)
    end
    self.Background:SetShown(background ~= nil)

    -- From the newest to the oldest.
    local runs = DelveCompanion.WeeklyStats.History:GetRuns({ expansion = expansion })
    local dataProvider = CreateDataProvider()
    for index = #runs, 1, -1 do
        dataProvider:Insert(runs[index])
    end

    if retainScrollPosition then
        self.RunsList:SetDataProvider(dataProvider, ScrollBoxConstants.RetainScrollPosition)
    else
        self.RunsList:SetDataProvider(dataProvider)
    end
    self.EmptyState:SetShown(#runs == 0)
end

---@param self WeeklyStatsFrame
function DelveCompanion_WeeklyStatsFrameMixin:OnRunAdded()
    self:Refresh(true)
end

---@param self WeeklyStatsFrame
function DelveCompanion_WeeklyStatsFrameMixin:OnShow()
    -- It may have been dragged before.
    self:ClearAllPoints()
    self:SetPoint("CENTER")

    self:Refresh()

    EventRegistry:RegisterCallback(DelveCompanion.Definitions.Events.WEEKLY_STATS.RUN_ADDED, self.OnRunAdded, self)
end

---@param self WeeklyStatsFrame
function DelveCompanion_WeeklyStatsFrameMixin:OnHide()
    EventRegistry:UnregisterCallback(DelveCompanion.Definitions.Events.WEEKLY_STATS.RUN_ADDED, self)
end

--#region XML Annotations

---@class (exact) WeeklyStatsHeaderXml : Frame
---@field CharacterName FontString
---@field ExpansionDropdown Button

---@class (exact) WeeklyStatsTextXml : Frame
---@field Text FontString

--- `DelveCompanionWeeklyStatsFrameTemplate`
---@class (exact) WeeklyStatsFrameXml : Frame
---@field Background Texture
---@field CloseButton Button
---@field DragBar Button
---@field Header WeeklyStatsHeaderXml
---@field Footer WeeklyStatsTextXml
---@field RunsList Frame
---@field ScrollBar EventFrame
---@field EmptyState WeeklyStatsTextXml
--#endregion
