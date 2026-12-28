local _, AddonTbl = ...

---@type DelveCompanion
local DelveCompanion = AddonTbl.DelveCompanion

---@type Expansions
local Expansions = DelveCompanion.Expansions

--#region Constants

---@type string Global name, required by `UISpecialFrames`.
local FRAME_NAME = "DelveCompanionWeeklyStatsFrame"

-- TODO: Move the texts to the Lockit.
---@type string
local TITLE_TEXT = "History"
---@type string
local FOOTER_TEXT = "Runs are saved locally. Make backups to avoid losing it."
---@type string
local EMPTY_TEXT = "No completed Delves"
---@type string Name and realm.
local CHARACTER_FORMAT = "%s - %s"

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
---@type number Indent of each nested level.
local LEVEL_INDENT = 16

---@type { template: string, height: number }[] Elements of the list by the depth of their node.
local LEVELS = {
    { template = "DelveCompanionWeeklyStatsDateRowTemplate", height = 26 },
    { template = "DelveCompanionWeeklyStatsRunRowTemplate", height = 26 },
    { template = "DelveCompanionWeeklyStatsRunDetailsTemplate", height = 68 }
}
--#endregion

---@param character DelveRunsCharacterInfo
---@return string # Name in the color of the class, and realm.
local function FormatCharacter(character)
    local name = C_ClassColor.GetClassColor(character.class):WrapTextInColorCode(character.name)
    return CHARACTER_FORMAT:format(name, character.realm)
end

--- Nodes are expanded by default.
---@param node TreeNodeMixin Its data is [DelveRun](lua://DelveRun).
local function InitRunNode(node)
    node:SetCollapsed(true)
    node:Insert(node:GetData()) -- Details.
end

--- A window with completed Delves of a character: dates, their runs, and details of each run.
--- Created on demand: use [ToggleWindow](lua://WeeklyStats.ToggleWindow).
---@class (exact) WeeklyStatsFrame : WeeklyStatsFrameXml
---@field selectedCharacter string? Key of the character selected in the dropdown.
---@field selectedExpansion number LE_EXPANSION selected in the dropdown. Independent from the one selected in the Encounter Journal.
DelveCompanion_WeeklyStatsFrameMixin = {}

---@param self WeeklyStatsFrame
function DelveCompanion_WeeklyStatsFrameMixin:SetupExpansionDropdown()
    local function IsSelected(expansion)
        return expansion == self.selectedExpansion
    end

    local function SetSelected(expansion)
        self.selectedExpansion = expansion
        self:Rebuild()
    end

    self.Header.ExpansionDropdown:SetupMenu(function(_, rootDescription)
        Expansions:AddRadios(rootDescription, IsSelected, SetSelected)
    end)
end

---@param self WeeklyStatsFrame
function DelveCompanion_WeeklyStatsFrameMixin:SetupCharacterDropdown()
    local History = DelveCompanion.WeeklyStats.History

    local function IsSelected(key)
        return key == self.selectedCharacter
    end

    local function SetSelected(key)
        self.selectedCharacter = key
        self:Rebuild()
    end

    self.Header.CharacterDropdown:SetupMenu(function(_, rootDescription)
        -- The current character goes first, even without any runs.
        local current = History:GetCurrentCharacter()
        rootDescription:CreateRadio(FormatCharacter(current), IsSelected, SetSelected, current.key)

        for _, character in ipairs(History:GetCharacters()) do
            if character.key ~= current.key then
                rootDescription:CreateRadio(FormatCharacter(character), IsSelected, SetSelected, character.key)
            end
        end
    end)
end

---@param self WeeklyStatsFrame
function DelveCompanion_WeeklyStatsFrameMixin:SetupRunsList()
    local view = CreateScrollBoxListTreeListView(LEVEL_INDENT, LIST_PADDING, LIST_PADDING, 0, 0, ROW_SPACING)

    view:SetElementFactory(function(factory, node)
        factory(LEVELS[node:GetDepth()].template, function(row)
            row:Init(node)
        end)
    end)
    view:SetElementExtentCalculator(function(_, node)
        return LEVELS[node:GetDepth()].height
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

    self.selectedCharacter = DelveCompanion.WeeklyStats.History:GetCurrentCharacter().key
    self.selectedExpansion = Expansions:GetCurrent()
    self:SetupCharacterDropdown()
    self:SetupExpansionDropdown()
    self:SetupRunsList()
end

--- Create the list for the selected character and expansion. Everything is collapsed.
---@param self WeeklyStatsFrame
---@param openToday boolean? Expand today's date, if there is one. Its runs are still collapsed.
function DelveCompanion_WeeklyStatsFrameMixin:Rebuild(openToday)
    local expansion = self.selectedExpansion

    local background = EXPANSION_BACKGROUNDS[expansion]
    if background then
        self.Background:SetAtlas(background)
    end
    self.Background:SetShown(background ~= nil)

    local History = DelveCompanion.WeeklyStats.History
    local today = History:GetDateKey(GetServerTime())
    local dates = History:GetRunsByDate({ character = self.selectedCharacter, expansion = expansion })

    local dataProvider = CreateTreeDataProvider()
    for _, runsDate in ipairs(dates) do
        local dateNode = dataProvider:Insert(runsDate)
        dateNode:SetCollapsed(not (openToday and runsDate.key == today))
        for _, run in ipairs(runsDate.runs) do
            InitRunNode(dateNode:Insert(run))
        end
    end

    self.RunsList:SetDataProvider(dataProvider)
    self.EmptyState:SetShown(#dates == 0)
end

--- Add the run to the existing list, so expanded elements and the scroll position are kept.
---@param self WeeklyStatsFrame
---@param run DelveRun
---@param character string Key of the character.
function DelveCompanion_WeeklyStatsFrameMixin:OnRunAdded(run, character)
    local record = DelveCompanion.DelvesData:Get(run.mapID)
    if character ~= self.selectedCharacter or not record or record.expansion ~= self.selectedExpansion then
        return
    end

    -- It's the newest run, so it can belong only to the first date.
    local dataProvider = self.RunsList:GetDataProvider()
    local key = DelveCompanion.WeeklyStats.History:GetDateKey(run.finishedAt)
    local dateNode = dataProvider:GetFirstChildNode()
    if not dateNode or dateNode:GetData().key ~= key then
        dateNode = dataProvider:InsertAtIndex({ key = key, time = run.finishedAt, runs = {} }, 1)
        dateNode:SetCollapsed(false)
    end

    InitRunNode(dateNode:InsertNodeAtIndex(run, 1))
    self.EmptyState:Hide()
end

---@param self WeeklyStatsFrame
function DelveCompanion_WeeklyStatsFrameMixin:OnShow()
    -- It may have been dragged before.
    self:ClearAllPoints()
    self:SetPoint("CENTER")

    -- The list is built once. Then it's updated even while the window is hidden, so its state is kept.
    if not self.RunsList:HasDataProvider() then
        self:Rebuild(true)
        EventRegistry:RegisterCallback(DelveCompanion.Definitions.Events.WEEKLY_STATS.RUN_ADDED, self.OnRunAdded, self)
    end
end

--- The only instance of the window, created when it's opened for the first time.
---@type WeeklyStatsFrame?
local window = nil

--- Open or close the window with completed Delves.
---@param self WeeklyStats
function DelveCompanion.WeeklyStats:ToggleWindow()
    if not window then
        ---@type WeeklyStatsFrame
        window = CreateFrame("Frame", FRAME_NAME, UIParent, "DelveCompanionWeeklyStatsFrameTemplate")
        table.insert(UISpecialFrames, FRAME_NAME) -- Closed with Escape.
    end

    window:SetShown(not window:IsShown())
end

--#region XML Annotations

---@class (exact) WeeklyStatsHeaderXml : Frame
---@field CharacterDropdown Button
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
