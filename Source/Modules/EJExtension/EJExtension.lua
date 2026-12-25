local addonName, AddonTbl = ...

---@type DelveCompanion
local DelveCompanion = AddonTbl.DelveCompanion
---@type Logger
local Logger = DelveCompanion.Logger
---@type Config
local Config = DelveCompanion.Config

--#region Constants

--- Blizzard functions after which UI suites re-chain the stock tabs (ElvUI's `RepositionTabs` hooks them).
---@type string[]
local EJ_TAB_REFRESH_FUNCTIONS = {
    "EncounterJournal_CheckAndDisplaySuggestedContentTab",
    "EncounterJournal_CheckAndDisplayTradingPostTab"
}

--- The stock Encounter Journal tab chain. Used unless the active UI suite chains the tabs its own way (ElvUI).
local DEFAULT_TAB_LAYOUT = { point = "LEFT", relativePoint = "RIGHT", x = 3, y = 0 }
--#endregion

---@class (exact) EJExtension
---@field DelvesList DelvesList
---@field DelveEncounter DelveEncounter
local EJExtension = {}
DelveCompanion.EJExtension = EJExtension

-- Whether `EJ_TAB_REFRESH_FUNCTIONS` are hooked.
---@type boolean
local tabRefreshHooked = false

--- With a UI suite, re-apply the tab layout after the suite re-chains the stock tabs.
--- Installed on the first OnShow, after the suites' Encounter Journal skins, so these hooks run after theirs.
local function HookTabRefresh()
    if tabRefreshHooked or not DelveCompanion.UISkin:IsActive() then
        return
    end
    tabRefreshHooked = true

    for _, functionName in ipairs(EJ_TAB_REFRESH_FUNCTIONS) do
        if type(_G[functionName]) == "function" then
            hooksecurefunc(functionName, function()
                EJExtension:LayoutTabs()
            end)
        end
    end
end

local function OnExpansionDropdownSelected(tier)
    EJ_SelectTier(tier)

    local EncounterJournal = EncounterJournal

    local tierData = GetEJTierData(tier)
    do
        -- JourneysFrame has an internal variable to control the current displayed expansion. It should be set to properly reflect expansion switch done on the Delves tab.

        if EncounterJournal.JourneysFrame then
            -- If tier is greater than EJ_TIER_DATA, either we have "current season" selected, or an expansion is missing. Fall back on the current expansion.
            -- EJ_TIER_DATA is a local table so ExpansionEnumToEJTierDataTableId is used instead.
            if tier > #ExpansionEnumToEJTierDataTableId then
                EncounterJournal.JourneysFrame.expansionFilter = LE_EXPANSION_LEVEL_CURRENT
            else
                EncounterJournal.JourneysFrame.expansionFilter = tierData.expansionLevel
            end
        end
    end

    -- As it's a custom function for the dropdown, DelvesList is always shown here.
    do
        EJExtension.DelvesList.Frame:Refresh()
    end
end

local function EJ_OnShowHook()
    -- Logger:Log("[EJExtension] OnShow hook")

    ---@type Frame
    local EncounterJournal = EncounterJournal

    EJExtension:LayoutTabs()
    if DelveCompanion.UISkin:IsActive() then
        HookTabRefresh()

        -- A UI suite may re-chain the tabs later in the same OnShow.
        RunNextFrame(function()
            EJExtension:LayoutTabs()
        end)
    end

    -- Being closed, EncounterJournal remembers the last opened tab.
    -- While OnContentTabSet is called before OnShow, the expansion dropdown gets reset somewhere in between.
    -- And if the last tab is the Delves tab, the dropdown will contain all expansions. So it should be set here for Delves.
    if EncounterJournal.selectedTab == EJExtension.DelvesList.TabButton:GetID() then
        EJExtension.DelvesList:SetupExpansionDropdownForDelves(EncounterJournal, OnExpansionDropdownSelected)
    end
end

local function OnContentTabSet(id)
    -- Logger:Log("EJ_ContentTab_Select Hook. Tab ID: %d", id)

    local EncounterJournal = EncounterJournal
    local DelvesList = EJExtension.DelvesList

    if id ~= DelvesList.TabButton:GetID() then
        DelvesList.Frame:Hide()
        PanelTemplates_DeselectTab(DelvesList.TabButton)
        DelveCompanion.UISkin:SetTabSelected(DelveCompanion.UISkin.Host.journal, DelvesList.TabButton, false)

        return
    end

    EJ_HideNonInstancePanels()
    EncounterJournal_ShowGreatVaultButton()

    -- If the Delves tab is opened with an earlier expansion selected, set the selected EJ Tier to the current expansion.
    if EJ_GetCurrentTier() < DelvesList.delvesMinTier then
        OnExpansionDropdownSelected(GetServerExpansionLevel() + 1)
    end
    DelvesList:SetupExpansionDropdownForDelves(EncounterJournal, OnExpansionDropdownSelected)
    EncounterJournal_EnableExpansionDropdown(-40, -30, EncounterJournal)
    EncounterJournal.instanceSelect.ExpansionDropdown:SetShown(true)
    EncounterJournal.instanceSelect.Title:SetShown(false)

    PanelTemplates_SelectTab(DelvesList.TabButton)
    DelveCompanion.UISkin:SetTabSelected(DelveCompanion.UISkin.Host.journal, DelvesList.TabButton, true)
    DelvesList.Frame:Show()
end

---@param self EJExtension
function EJExtension:Init()
    -- Logger:Log("[EJExtension] Init started...")

    ---@type Frame
    local EncounterJournal = EncounterJournal

    if not EncounterJournal then
        Logger:Log("[EJExtension] EncounterJournal is nil. Cannot init!")
        return
    end

    -- DelvesList
    do
        self.DelvesList:Init(EncounterJournal)
    end

    -- JourneysFrame
    do
        self.DelveEncounter:Init(EncounterJournal.JourneysFrame)
    end

    EncounterJournal:HookScript("OnShow", EJ_OnShowHook)

    hooksecurefunc("EJ_ContentTab_Select",
        function(id)
            OnContentTabSet(id)
        end
    )
end

--- Insert the Delves tab after the Suggested Content tab. The spacing follows the active UI suite, if any.
---@param self EJExtension
function EJExtension:LayoutTabs()
    ---@type Frame
    local EncounterJournal = EncounterJournal
    local delvesTab = self.DelvesList.TabButton
    if not (EncounterJournal and delvesTab) then
        return
    end

    local UISkin = DelveCompanion.UISkin
    local point, relativePoint, offsetX, offsetY = UISkin:GetTabLayout(UISkin.Host.journal, delvesTab)
    if not point then
        point, relativePoint = DEFAULT_TAB_LAYOUT.point, DEFAULT_TAB_LAYOUT.relativePoint
        offsetX, offsetY = DEFAULT_TAB_LAYOUT.x, DEFAULT_TAB_LAYOUT.y
    end

    ---@param tab Button?
    ---@param relativeTo Button?
    local function SetTabAnchor(tab, relativeTo)
        if not (tab and relativeTo) then
            return
        end

        tab:ClearAllPoints()
        tab:SetPoint(point, relativeTo, relativePoint, offsetX, offsetY)
    end

    SetTabAnchor(delvesTab, EncounterJournal.suggestTab)
    SetTabAnchor(EncounterJournal.dungeonsTab, delvesTab)
    SetTabAnchor(EncounterJournal.raidsTab, EncounterJournal.dungeonsTab)
    SetTabAnchor(EncounterJournal.TutorialsTab, EncounterJournal.raidsTab)

    -- Suites may resize the stock tabs (e.g. EllesmereUI trims their height).
    if UISkin:IsActive() and EncounterJournal.dungeonsTab then
        delvesTab:SetHeight(EncounterJournal.dungeonsTab:GetHeight())
    end
end
