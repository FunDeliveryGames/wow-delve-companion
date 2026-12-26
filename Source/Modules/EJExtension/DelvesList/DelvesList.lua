local addonName, AddonTbl = ...

---@type DelveCompanion
local DelveCompanion = AddonTbl.DelveCompanion

---@type Logger
local Logger = DelveCompanion.Logger
---@type Config
local Config = DelveCompanion.Config

--#region Constants

---@type string
local DELVES_TAB_PARENT_KEY = "DelvesTab"

---@type number
local EJ_DELVES_TAB_BUTTON_ID = 8

--- Displayed next to the tab title while any Delve has an incomplete Story Variant.
---@type string
local INCOMPLETE_STORY_ICON = "|A:QuestLegendary:15:15|a"
--#endregion

---@class (exact) DelvesList
---@field delvesMinTier number
---@field Frame DelvesListFrame
---@field TabButton Button
---@field InfoFrame DelvesInfoFrame
local DelvesList = {}
DelveCompanion.EJExtension.DelvesList = DelvesList

---@param self DelvesList
---@param SelectedCallback function
function DelvesList:SetupExpansionDropdownForDelves(EncounterJournal, SelectedCallback)
    local function IsSelected(tier)
        return tier == EJ_GetCurrentTier()
    end

    EncounterJournal.instanceSelect.ExpansionDropdown:SetupMenu(function(dropdown, rootDescription)
        rootDescription:SetTag("MENU_EJ_EXPANSION")
        for tier = self.delvesMinTier, EJ_GetNumTiers() do
            local text = EJ_GetTierInfo(tier)
            rootDescription:CreateRadio(text, IsSelected, SelectedCallback, tier)
        end
    end)
end

--- Callback to handle a click on a delve in the list.
---@param _ any
---@param delveData DelveRecord
local function OnDelveButtonClicked(_, delveData)
    if delveData == nil then
        return
    end

    DelvesList.InfoFrame.data = delveData

    DelvesList.InfoFrame:Setup()
    DelvesList.InfoFrame:Show()
end

--- Whether the active Story Variant of at least one Delve (of any expansion) is not completed.
---@return boolean
local function HasIncompleteStory()
    local notCompleted = DelveCompanion.Definitions.DelveStoryStatus.NotCompleted
    for record in DelveCompanion.DelvesData:IterateAll() do
        if record.storyStatus == notCompleted then
            return true
        end
    end

    return false
end

--- Set the tab title, with an icon if there is an incomplete Story Variant.
---@param self DelvesList
function DelvesList:UpdateTabText()
    local button = self.TabButton
    local title = _G["DELVES_LABEL"]
    button:SetText(HasIncompleteStory() and format("%s  %s", title, INCOMPLETE_STORY_ICON) or title)

    -- The template fits the tab to its text only when the tab is shown.
    if button:IsVisible() then
        local parent = button:GetParent()
        PanelTemplates_TabResize(button, parent.tabPadding, nil, parent.minTabWidth, parent.maxTabWidth)
    end
end

--- Story data is refreshed on login, after leaving a Delve, on achievement progress and after the daily reset.
---@param self DelvesList
---@param changes DelvesDataChanges
function DelvesList:OnDelvesDataUpdated(changes)
    if changes.fields.storyStatus then
        self:UpdateTabText()
    end
end

--- Create a tab button in EncounterJournal to open Delves list.
---@param self DelvesList
---@param EncounterJournal Frame
function DelvesList:CreateDelvesTabButton(EncounterJournal)
    ---@type Button
    local button = CreateFrame("Button", "$parent." .. DELVES_TAB_PARENT_KEY, EncounterJournal,
        "BottomEncounterTierTabTemplate")
    button:SetParentKey(DELVES_TAB_PARENT_KEY)
    button:SetID(EJ_DELVES_TAB_BUTTON_ID)
    -- The template's OnClick also calls `C_EncounterJournal.SetTab`, which is protected and can't be called by addons. So just select the tab.
    button:SetScript("OnClick", function(tab)
        EJ_ContentTab_Select(tab:GetID())
    end)

    self.TabButton = button
    self:UpdateTabText()
    DelveCompanion.UISkin:Apply("DelvesTab", button)

    EventRegistry:RegisterCallback(DelveCompanion.Definitions.Events.DELVES_DATA.UPDATED,
        self.OnDelvesDataUpdated, self)
end

--- Create a tab button in EncounterJournal to open Delves list.
---@param self DelvesList
---@param EncounterJournal Frame
function DelvesList:CreateDelvesListFrame(EncounterJournal)
    ---@type DelvesListFrame
    local frame = CreateFrame("Frame", "$parent.DelvesListFrame", EncounterJournal,
        "DelveCompanionDelvesListFrameTemplate")

    self.Frame = frame
end

--- Initialize Delves list.
---@param self DelvesList
---@param EncounterJournal Frame
function DelvesList:Init(EncounterJournal)
    do
        self:CreateDelvesTabButton(EncounterJournal)
    end

    do
        self.delvesMinTier = GetEJTierDataTableID(Config.DELVES_MIN_EXPANSION)
        self:CreateDelvesListFrame(EncounterJournal)
    end

    do
        -- ---@type DelvesInfoFrame
        -- local infoFrame = CreateFrame("Frame", "$parent.DelveInfoFrame", delvesListFrame,
        --     "DelveCompanionDelveInfoFrameTemplate")
        -- DelvesList.InfoFrame = infoFrame

        -- EventRegistry:RegisterCallback(DelveCompanion.Definitions.Events.DELVE_INSTANCE_BUTTON_CLICK,
        --     OnDelveButtonClicked, DelveCompanion.DelvesList)
    end
end
