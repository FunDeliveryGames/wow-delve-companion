local addonName, AddonTbl = ...

---@type DelveCompanion
local DelveCompanion = AddonTbl.DelveCompanion

---@type Logger
local Logger = DelveCompanion.Logger
---@type Config
local Config = DelveCompanion.Config
---@type Lockit
local Lockit = DelveCompanion.Lockit
---@type Timing
local Timing = AddonTbl.Timing

--#region Constants

---@type string
local ENABLED_SAVE_KEY = "inDelveWidgetEnabled"

---@type number
local SETUP_DELAY_SEC = 1
--#endregion

---@class (exact) InDelveWidget
---@field frame InDelveWidgetFrame
---@field setupTimer TimingTimer Active while the delayed setup is pending.
local InDelveWidget = {}
DelveCompanion.InDelveWidget = InDelveWidget

--- It's called before PLAYER_LOGIN so WoW saves its position and handles repositioning between sessions.
---@param self InDelveWidget
function InDelveWidget:PreloadFrame()
    -- Logger:Log("[InDelveWidget] PreloadFrame...")

    ---@type InDelveWidgetFrame
    local widgetFrame = CreateFrame("Frame", "DelveCompanion.InDelveWidgetFrame",
        UIParent, "DelvelCompanionInDelveWidgetFrameTemplate")
    DelveCompanion.UISkin:Apply("InDelveWidget", widgetFrame)
    self.frame = widgetFrame
end

---@param self InDelveWidget
function InDelveWidget:Init()
    -- Logger:Log("[InDelveWidget] Init started...")

    -- Timer is required for a case when player switches between characters while one of them is in a Delve.
    -- For unknown reason, the continent cannot be retrieved immediately logging back to the character in a Delve. And the widget gets broken.
    self.setupTimer = Timing.NewTimer(SETUP_DELAY_SEC, function(isForced)
        self:SetupWidget(isForced)
    end)

    do
        ---@param owner InDelveWidget
        local function RefreshInternal(owner)
            owner:Refresh(false)
        end

        EventRegistry:RegisterCallback(DelveCompanion.Definitions.Events.PROGRESS_TRACKER.DELVE_IN_PROGRESS,
            RefreshInternal, self)
        EventRegistry:RegisterCallback(DelveCompanion.Definitions.Events.PROGRESS_TRACKER.DELVE_EXITED,
            RefreshInternal, self)
    end

    do
        ---@param owner InDelveWidget
        local function OnSettingChanged(owner, changedVarKey, isEnabled)
            if not (changedVarKey == ENABLED_SAVE_KEY) then
                return
            end
            -- Logger:Log("[InDelveWidget] OnSettingChanged. Enabled: %s...", tostring(isEnabled))

            owner:Refresh(true)
        end

        EventRegistry:RegisterCallback(DelveCompanion.Definitions.Events.SETTING_CHANGE, OnSettingChanged, self)
    end

    do
        local function OnOptionsVisibilityChanged()
            self:Refresh(true)
        end

        -- CategoryChanged does not fire when the panel reopens on the same page
        EventRegistry:RegisterCallback("Settings.CategoryChanged", OnOptionsVisibilityChanged, self)
        if SettingsPanel then
            SettingsPanel:HookScript("OnShow", OnOptionsVisibilityChanged)
            SettingsPanel:HookScript("OnHide", OnOptionsVisibilityChanged)
        end
    end

    if DelveCompanion.ProgressTracker.isDelveInProgress then
        -- Logger:Log("[InDelveWidget] Already in Delve. Forced setup.")
        self:Refresh(true)
    end
end

--- Whether the addon's own options page is on screen, which is when the widget is previewed.
--- So its size and position can be set outside a Delve.
---@return boolean
local function IsAddOnOptionsShown()
    return DelveCompanion.AddonSettings:IsOptionsShown()
end

---@param self InDelveWidget
---@param isForced boolean
function InDelveWidget:Refresh(isForced)
    -- Logger:Log("[InDelveWidget] Refresh...")

    local isInDelve = DelveCompanion.ProgressTracker.isDelveInProgress
    local isPreview = IsAddOnOptionsShown()

    if not DelveCompanion.AddonSettings:Get(ENABLED_SAVE_KEY) or not (isInDelve or isPreview) then
        self:HideWidget()
        return
    end

    self.frame.previewMode = isPreview

    if self.frame.isSet then
        self.frame:Refresh()
        return
    end

    -- The first request wins: repeated ones must not postpone the setup.
    if not self.setupTimer:IsActive() then
        self.setupTimer:Start(isForced)
    end
end

--- Prepare and show the widget. Called after a delay, so the conditions are checked again.
---@param self InDelveWidget
---@param isForced boolean
function InDelveWidget:SetupWidget(isForced)
    local isStillEnabled = DelveCompanion.AddonSettings:Get(ENABLED_SAVE_KEY)
    local isStillVisible = DelveCompanion.ProgressTracker.isDelveInProgress or IsAddOnOptionsShown()
    if not isStillEnabled or not isStillVisible then
        self:HideWidget()
        return
    end

    local record = DelveCompanion.DelvesData:Get(C_Map.GetBestMapForUnit("player"))
    self.frame.delveExpansion = record and record.expansion or nil
    self.frame.hasDundun = not DelveCompanion.Variables.isPTR and record and
        (record.isBountiful and record.kind ~= DelveCompanion.Definitions.DelveKind.Labyrinth) or false

    self.frame:PrepareWidget(isForced)
    self.frame:Show()
end

---@param self InDelveWidget
function InDelveWidget:HideWidget()
    -- Logger:Log("[InDelveWidget] Hide widget...")

    self.setupTimer:Cancel()
    self.frame:Hide()
end
