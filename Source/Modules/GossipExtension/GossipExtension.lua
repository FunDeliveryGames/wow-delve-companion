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
local AUTO_ENTER_SAVE_KEY = "delveAutoEnterEnabled"
---@type string
local AUTO_ENTER_TIER_SAVE_KEY = "delveAutoEnterTier"
---@type string
local AUTO_EXIT_SAVE_KEY = "delveAutoExitEnabled"
---@type string
local AUTO_ENTER_DELAY_SAVE_KEY = "delveAutoEnterDelaySec"
---@type string
local STORY_STATUS_SAVE_KEY = "displayStoryStatusInGossip"
---@type string
local DUNDUN_ABUNDANT_SAVE_KEY = "dundunAutoSelectAbundant"
---@type string
local DUNDUN_LESSER_REWARD_SAVE_KEY = "dundunLesserRewardOption"

---@type string
local EVENT_FRAME_NAME = "DelveCompanionGossipExtensionFrame"
---@type string
local DELVE_PICKER_KIT = "delves-difficulty-picker"
---@type string
local LOOT_INFO_BUTTON_PARENT_KEY = "LootInfoButton"
---@type string
local CANCEL_AUTO_ENTER_BUTTON_PARENT_KEY = "CancelAutoEnterButton"
---@type string
local AUTO_ENTER_CHECKBOX_PARENT_KEY = "AutoEnterCheckbox"
---@type string
local AUTO_EXIT_CHECKBOX_PARENT_KEY = "AutoExitCheckbox"

---@type number Delay before processing a shown window, so that Blizzard's frame is set up.
local EVENT_PROCESSING_DELAY_SEC = 0.25
---@type number
local AUTO_ENTER_COUNTDOWN_TICK_SEC = 1
---@type number No auto enter for this long after leaving a Delve.
local EXIT_COOLDOWN_SEC = 10

---@type number `data` of the StaticPopup which offers to leave the completed Delve.
local EXIT_DELVE_STATIC_POPUP_ID = 424700
--#endregion

---@class (exact) GossipExtension
---@field eventFrame Frame
---@field isDiffPickerSetupDone boolean
---@field LootInfoButton MagicButton
---@field CancelAutoEnterButton Button
---@field AutoEnterCheckbox CheckButton
---@field AutoExitCheckbox CheckButton
---@field autoEnterCancelled boolean The player cancelled auto enter. Stays set until the picker is hidden.
---@field eventTimer TimingTimer
---@field autoEnterCountdown TimingCountdown
---@field exitCooldown TimingTimer Auto enter is blocked while it's active. Keeps running when the picker is hidden.
local GossipExtension = {}
DelveCompanion.GossipExtension = GossipExtension

---@param self GossipExtension
function GossipExtension:Init()
    -- Logger:Log("[GossipExtension] Init started...")

    self.isDiffPickerSetupDone = false
    self.autoEnterCancelled = false

    self.autoEnterCountdown = Timing.NewCountdown(AUTO_ENTER_COUNTDOWN_TICK_SEC,
        function(remainingSec)
            if self:IsEnteringPossible() then
                -- Logger:Log("[GossipExtension] Auto Enter countdown: %d.", remainingSec)
                self:UpdateEnterButton(remainingSec)
            else
                self:StopAutoEnter()
            end
        end,
        function(tier)
            self:EnterDelve(tier)
        end)
    self.exitCooldown = Timing.NewTimer(EXIT_COOLDOWN_SEC, function()
        -- Logger:Log("[GossipExtension] Exit cooldown finished")
    end)

    do
        self.eventTimer = Timing.NewTimer(EVENT_PROCESSING_DELAY_SEC, function(...)
            self:ProcessEvent(...)
        end)

        local frame = CreateFrame("Frame", EVENT_FRAME_NAME, UIParent)
        frame:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW")

        frame:SetScript("OnEvent", function(owner, eventName, interactionType, ...)
            -- Other windows are skipped here, so they can't replace a pending one that matters.
            if interactionType == Enum.PlayerInteractionType.Gossip
                or interactionType == Enum.PlayerInteractionType.TieredEntrance then
                self.eventTimer:Start(eventName, interactionType, ...)
            end
        end)
        self.eventFrame = frame
    end

    do
        ---@param owner GossipExtension
        local function OnDelveExited(owner)
            owner:StartExitCooldown()
        end

        EventRegistry:RegisterCallback(DelveCompanion.Definitions.Events.PROGRESS_TRACKER.DELVE_EXITED,
            OnDelveExited, self)
    end

    --- Auto exit Delves when the popup is shown.
    ---@param which string The name of the StaticPopup being shown.
    ---@param data number ID of the shown StaticPopup.
    hooksecurefunc("StaticPopup_Show", function(which, text_arg1, text_arg2, data)
        if data == EXIT_DELVE_STATIC_POPUP_ID and DelveCompanion.AddonSettings:Get(AUTO_EXIT_SAVE_KEY) then
            C_PartyInfo.DelveTeleportOut()
        end
    end)
end

---@param self GossipExtension
function GossipExtension:ProcessEvent(eventName, interactionType, ...)
    -- Logger:Log("[GossipExtension] Processing event: %s", eventName)

    if eventName == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then
        if interactionType == Enum.PlayerInteractionType.Gossip then
            -- Logger:Log("[GossipExtension] Regular Gossip shown...")
            local options = C_GossipInfo.GetOptions()
            for _, value in ipairs(options) do
                local optionId = value.gossipOptionID

                if DelveCompanion.AddonSettings:Get(DUNDUN_ABUNDANT_SAVE_KEY) then
                    if optionId == Config.AFFIX_DUNDUN_OPTION_IDS.abundant then
                        -- Logger:Log("[GossipExtension] Select Dundun Abundant option...")
                        C_GossipInfo.SelectOption(optionId)
                        break
                    elseif optionId == DelveCompanion.AddonSettings:Get(DUNDUN_LESSER_REWARD_SAVE_KEY) then
                        -- Logger:Log("[GossipExtension] Select Dundun Lesser option: `%s`.", value.name)
                        C_GossipInfo.SelectOption(optionId)
                    end
                end
            end
        elseif interactionType == Enum.PlayerInteractionType.TieredEntrance and C_DelvesUI.GetTieredEntranceType() == Enum.TieredEntranceType.Delve then
            -- Logger:Log("[GossipExtension] Delve Entrance shown...")

            if not self.isDiffPickerSetupDone then
                self:SetupDiffPicker()
            end

            local delve = self:GetEntranceDelve()
            local kinds = DelveCompanion.Definitions.DelveKind
            local isNemesis = delve ~= nil and delve.kind == kinds.Nemesis
            local isBountiful = false

            -- Story status applies to regular Delves only.
            -- The Bountiful key check ignores Labyrinth.
            if delve and delve.kind == kinds.Regular then
                isBountiful = delve.isBountiful

                if DelveCompanion.AddonSettings:Get(STORY_STATUS_SAVE_KEY) then
                    self:DisplayStoryStatus(delve.storyStatus)
                end
            end

            self.AutoExitCheckbox:Show()
            self.AutoExitCheckbox:SetChecked(DelveCompanion.AddonSettings:Get(AUTO_EXIT_SAVE_KEY))

            do
                local cbText = string.format(Lockit.UI_DELVE_AUTO_ENTER_SELECTED_TIER,
                    DelveCompanion.AddonSettings:Get(AUTO_ENTER_TIER_SAVE_KEY))
                self.AutoEnterCheckbox.Text:SetText(cbText)
                self.AutoEnterCheckbox:SetShown(not isNemesis)
                self.AutoEnterCheckbox:SetChecked(DelveCompanion.AddonSettings:Get(AUTO_ENTER_SAVE_KEY))
            end
            self.autoEnterCountdown:Cancel()
            self:UpdateEnterButton(0)
            self.LootInfoButton:SetShown(not isNemesis)

            if DelveCompanion.AddonSettings:Get(AUTO_ENTER_SAVE_KEY) then
                local tier = DelveCompanion.AddonSettings:Get(AUTO_ENTER_TIER_SAVE_KEY)
                if C_DelvesUI.HasActiveDelve() then
                    tier = self:GetDelveInProgressTier()
                end

                if tier < 1 or tier > DelveCompanion:GetDelvesMaxTier() then
                    return
                end

                local canEnter = not isNemesis
                    and not DelveCompanion.ProgressTracker:IsInDelve()
                    and not self.exitCooldown:IsActive()
                    and self:CanAutoEnter(tier, isBountiful)

                if canEnter then
                    -- Logger:Log("[GossipExtension] Can enter Tier %d", tier)

                    local delay = DelveCompanion.AddonSettings:Get(AUTO_ENTER_DELAY_SAVE_KEY)
                    if delay > 0 then
                        -- Logger:Log("[GossipExtension] Entering Tier %d in %d seconds.", tier, delay)
                        self:EnterWithDelay(delay, tier)
                    else
                        self:EnterDelve(tier)
                    end
                end
            end
        end
    end
end

-- Prepare necessary elements in [DelvesDifficultyPickerFrame](https://www.townlong-yak.com/framexml/live/Blizzard_DelvesDifficultyPicker/Blizzard_DelvesDifficultyPicker.xml).
---@param self GossipExtension
function GossipExtension:SetupDiffPicker()
    self:CreateLootInfoButton()
    self:CreateAutoEnterCancelButton()

    -- Order matters: Auto Exit checkbox must be created before Auto Enter checkbox, because the latter is positioned relative to the former.
    self:CreateAutoExitCheckbox()  -- 1st
    self:CreateAutoEnterCheckbox() -- 2nd

    DelvesDifficultyPickerFrame:HookScript("OnHide", function()
        self:OnDiffPickerHidden()
    end)

    self.isDiffPickerSetupDone = true
end

---@param self GossipExtension
function GossipExtension:OnDiffPickerHidden()
    self.autoEnterCountdown:Cancel()
    self.autoEnterCancelled = false

    self.LootInfoButton:Hide()
    DelveCompanion.LootInfo:Hide()
    self.CancelAutoEnterButton:Hide()
    self.AutoEnterCheckbox:Hide()
    self.AutoExitCheckbox:Hide()
end

-- Determine which Delve player is going to enter, and refresh its data (it may be stale, e.g. after a daily reset).
---@param self GossipExtension
---@return DelveRecord? delve `nil` if the entrance doesn't match any known Delve.
function GossipExtension:GetEntranceDelve()
    local DelvesData = DelveCompanion.DelvesData

    local delve = DelvesData:FindByEntranceName(C_DelvesUI.GetDelveEntranceHeaderString())
    if delve then
        DelvesData:RefreshNow("gossip", { records = { delve } })
    end

    return delve
end

-- Get Tier of the in progress Delve.
---@param self GossipExtension
---@return number
function GossipExtension:GetDelveInProgressTier()
    local optionInfo = C_DelvesUI.GetActiveDelveTier()
    if not optionInfo then
        -- Presumably, it cannot happen. But if does, return a tier that's higher than possible.
        local impossibleTier = DelveCompanion:GetDelvesMaxTier() + 1
        return impossibleTier
    end

    return optionInfo.tier
end

-- Retrieve the highest unlocked Delve Tier stored in CVar. From [Blizzard_DelvesDifficultyPicker.lua](https://www.townlong-yak.com/framexml/live/Blizzard_DelvesDifficultyPicker/Blizzard_DelvesDifficultyPicker.lua)
---@param self GossipExtension
---@return number highestTier
function GossipExtension:GetHighestUnlockedTier()
    local HIGHEST_TIER_UNLOCKED_CVAR = "highestUnlockedTieredEntranceTier"
    local pdeID = C_DelvesUI.GetTieredEntrancePDEID()
    local defaultTier = 0

    return GetCVarTableValue(HIGHEST_TIER_UNLOCKED_CVAR, pdeID, defaultTier)
end

-- Helper function to check that auto enter request is valid. Required primarly for the delayed entering.
---@param self GossipExtension
function GossipExtension:IsEnteringPossible()
    return DelvesDifficultyPickerFrame:IsShown()
        and not self.exitCooldown:IsActive()
        and not self.autoEnterCancelled
end

--#region Auto Enter

---@param self GossipExtension
---@param tier number Tier the player wants to auto enter.
---@param isBountiful boolean Whether the Delve is Bountiful now.
---@return boolean canEnter Whether the Delve can be entered.
function GossipExtension:CanAutoEnter(tier, isBountiful)
    -- Logger:Log("[GossipExtension] Checking eligibility to enter Tier %d.", tier)

    local highestTier = self:GetHighestUnlockedTier()
    -- Logger:Log("[GossipExtension] Highest unlocked: Tier %d.", highestTier)

    -- Check that the desired Tier is available.
    if highestTier < tier then
        -- Logger:Log("[GossipExtension] Cannot enter: the desired Tier %d is unavailable.", tier)
        return false
    end

    -- Do not enter if no key for a Bountiful Delve.
    if isBountiful then
        local keysCount = C_CurrencyInfo.GetCurrencyInfo(Config.BOUNTIFUL_KEY_CURRENCY_CODE).quantity
        local shardsCount = C_CurrencyInfo.GetCurrencyInfo(Config.KEY_SHARDS_CURRENCY_CODE).quantity

        if keysCount < 1 and shardsCount < Config.SHARDS_FOR_KEY then
            -- Logger:Log("[GossipExtension] Cannot enter Bountiful Delve: no keys.")
            return false
        end
    end

    return true
end

---@param self GossipExtension
---@param delaySec number A delay (in seconds) that should elapse before entering the Delve.
---@param tier number Delve Tier to enter.
function GossipExtension:EnterWithDelay(delaySec, tier)
    if not self:IsEnteringPossible() then
        return
    end

    self.autoEnterCountdown:Start(delaySec, tier)
end

-- Stop the running countdown, if any, and restore the enter button.
---@param self GossipExtension
function GossipExtension:StopAutoEnter()
    if not self.autoEnterCountdown:IsActive() then
        return
    end

    self.autoEnterCountdown:Cancel()
    self:UpdateEnterButton(0)
end

---@param self GossipExtension
---@param tier number Delve Tier to enter.
function GossipExtension:EnterDelve(tier)
    if not self:IsEnteringPossible() then
        return
    end

    self:UpdateEnterButton(0)

    -- Logger:Log("[GossipExtension] Entering Tier %d...", tier)
    C_DelvesUI.SelectDelveEntranceTier(tier)
end

---@param self GossipExtension
function GossipExtension:StartExitCooldown()
    -- Logger:Log("[GossipExtension] Start Exit cooldown for: %d seconds.", EXIT_COOLDOWN_SEC)
    self:StopAutoEnter()
    self.exitCooldown:Start()
end

---@param self GossipExtension
---@param countdown number
function GossipExtension:UpdateEnterButton(countdown)
    if not DelvesDifficultyPickerFrame:IsShown() then
        return
    end

    ---@type Button
    local button = DelvesDifficultyPickerFrame.EnterDelveButton
    local defaultText = _G["DELVES_DIFFICULTY_PICKER_ENTER"]

    if countdown < 1 then
        button:SetText(defaultText)
        self.CancelAutoEnterButton:Hide()
    else
        local newText = string.format("%s: %d", defaultText, countdown)
        button:SetText(newText)
        self.CancelAutoEnterButton:Show()
    end
end

---@param self GossipExtension
function GossipExtension:CancelAutoEnter()
    self.autoEnterCancelled = true
    self.autoEnterCountdown:Cancel()
    self.CancelAutoEnterButton:Hide()
    self:UpdateEnterButton(0)
end

---@param self GossipExtension
function GossipExtension:CreateAutoEnterCancelButton()
    local button = CreateFrame("Button",
        "$DelveCompanion." .. CANCEL_AUTO_ENTER_BUTTON_PARENT_KEY,
        DelvesDifficultyPickerFrame,
        "UIPanelCloseButtonNoScripts")
    button:Hide()
    self.CancelAutoEnterButton = button

    local buttonSize = 40
    button:SetSize(buttonSize, buttonSize)
    button:SetParentKey(CANCEL_AUTO_ENTER_BUTTON_PARENT_KEY)
    button:SetPoint("LEFT", DelvesDifficultyPickerFrame.EnterDelveButton, "RIGHT", 10, -1)
    DelveCompanion.UISkin:Apply("PickerCloseButton", button)

    button:HookScript("OnClick", function()
        self:CancelAutoEnter()
    end)
    button:HookScript("OnEnter", function()
        local tooltip = GameTooltip
        tooltip:SetOwner(button, "ANCHOR_TOP")
        GameTooltip_AddInstructionLine(tooltip, Lockit.UI_DELVE_AUTO_ENTER_CANCEL_TOOLTIP_INSTRUCTION, true)

        tooltip:Show()
    end)
    button:HookScript("OnLeave", function()
        securecall(GameTooltip.Hide, GameTooltip)
    end)
end

---@param self GossipExtension
function GossipExtension:CreateAutoEnterCheckbox()
    local cb = CreateFrame("CheckButton",
        "$DelveCompanion." .. AUTO_ENTER_CHECKBOX_PARENT_KEY,
        DelvesDifficultyPickerFrame,
        "UICheckButtonTemplate"
    )
    self.AutoEnterCheckbox = cb
    cb:SetPoint("BOTTOMLEFT", self.AutoExitCheckbox, "TOPLEFT", 0, -3)
    cb.Text:SetWidth(75)
    DelveCompanion.UISkin:Apply("PickerCheckbox", cb)

    cb:HookScript("OnShow", function()
        cb:SetChecked(DelveCompanion.AddonSettings:Get(AUTO_ENTER_SAVE_KEY))
    end)
    cb:HookScript("OnEnter", function()
        local tooltip = GameTooltip
        tooltip:SetOwner(cb, "ANCHOR_TOP")
        GameTooltip_SetTitle(tooltip,
            string.format(Lockit.UI_DELVE_AUTO_ENTER_SELECTED_TIER, DelveCompanion.AddonSettings:Get(AUTO_ENTER_TIER_SAVE_KEY)),
            HIGHLIGHT_FONT_COLOR)
        GameTooltip_AddNormalLine(tooltip, Lockit.UI_DELVE_AUTO_ENTER_INFO, true)

        tooltip:Show()
    end)
    cb:HookScript("OnLeave", function()
        securecall(GameTooltip.Hide, GameTooltip)
    end)
    cb:HookScript("OnClick", function()
        DelveCompanion.AddonSettings:Set(AUTO_ENTER_SAVE_KEY, cb:GetChecked())
    end)
end

---@param self GossipExtension
function GossipExtension:CreateAutoExitCheckbox()
    local cb = CreateFrame("CheckButton",
        "$DelveCompanion." .. AUTO_EXIT_CHECKBOX_PARENT_KEY,
        DelvesDifficultyPickerFrame,
        "UICheckButtonTemplate"
    )
    self.AutoExitCheckbox = cb
    cb:SetPoint("BOTTOMLEFT", DelvesDifficultyPickerFrame, "BOTTOMLEFT", 0, -2)
    cb.Text:SetWidth(75)
    cb.Text:SetText(Lockit.UI_DELVE_AUTO_EXIT_CONTROL_NAME)
    DelveCompanion.UISkin:Apply("PickerCheckbox", cb)

    cb:HookScript("OnShow", function()
        cb:SetChecked(DelveCompanion.AddonSettings:Get(AUTO_EXIT_SAVE_KEY))
    end)
    cb:HookScript("OnEnter", function()
        local tooltip = GameTooltip
        tooltip:SetOwner(cb, "ANCHOR_TOP")
        GameTooltip_SetTitle(tooltip,
            Lockit.UI_DELVE_AUTO_EXIT_CONTROL_NAME,
            HIGHLIGHT_FONT_COLOR)
        GameTooltip_AddNormalLine(tooltip, Lockit.UI_SETTING_DELVE_AUTO_EXIT_CONTROL_TOOLTIP, true)

        tooltip:Show()
    end)
    cb:HookScript("OnLeave", function()
        securecall(GameTooltip.Hide, GameTooltip)
    end)
    cb:HookScript("OnClick", function()
        DelveCompanion.AddonSettings:Set(AUTO_EXIT_SAVE_KEY, cb:GetChecked())
    end)
end

--#endregion

--#region Story Variant status

---@param self GossipExtension
---@param storyStatus number A value of DelveStoryStatus. Nothing is displayed for `Unknown`.
function GossipExtension:DisplayStoryStatus(storyStatus)
    if not DelvesDifficultyPickerFrame:IsShown() then
        return
    end

    local statuses = DelveCompanion.Definitions.DelveStoryStatus
    if storyStatus == statuses.Unknown then
        return
    end

    -- NotTracked variants are displayed as completed (see DelveStoryStatus).
    local isCompleted = storyStatus ~= statuses.NotCompleted
    local sequence = isCompleted
        and string.format("|cnDIM_GREEN_FONT_COLOR:%s|r", Lockit.UI_DELVE_STORY_VARIANT_COMPLETED_SEQUENCE)
        or string.format("|cnWARNING_FONT_COLOR:%s|r", Lockit.UI_DELVE_STORY_VARIANT_NOT_COMPLETED_SEQUENCE)
    local statusText = string.format("|cnHIGHLIGHT_FONT_COLOR:%s:|r\n%s", _G["STORY_PROGRESS"], sequence)
    local descriptionText = string.format("%s\n\n%s", statusText, C_DelvesUI.GetDelveEntranceDescriptionString())

    local newHeight = DelvesDifficultyPickerFrame.Description:GetHeight() + 500
    DelvesDifficultyPickerFrame.Description:SetText(descriptionText)
    DelvesDifficultyPickerFrame.Description:SetHeight(newHeight)
end

--#endregion

--#region Loot Info

--- Add a button to open Delves' Loot info.
---@param self GossipExtension
function GossipExtension:CreateLootInfoButton()
    ---@type Frame
    local pickerFrame = DelvesDifficultyPickerFrame

    local button = CreateFrame("Button",
        "$DelveCompanion." .. LOOT_INFO_BUTTON_PARENT_KEY,
        pickerFrame,
        "DelveCompanionLootInfoButtonTemplate")
    button:Hide()
    self.LootInfoButton = button

    button:SetParentKey(LOOT_INFO_BUTTON_PARENT_KEY)
    button:SetPoint("BOTTOMRIGHT", pickerFrame, "BOTTOMRIGHT", -2, 3)
    button:SetTextToFit(_G["LOOT"])
    DelveCompanion.UISkin:Apply("PickerButton", button)

    button:HookScript("OnClick", function()
        if InCombatLockdown() then
            return
        end

        securecall(GameTooltip.Hide, GameTooltip)
        DelveCompanion.LootInfo:Toggle("TOPLEFT", pickerFrame, "TOPRIGHT", 3, 5, true)
    end)

    button:HookScript("OnEnter", function()
        if DelveCompanion.LootInfo:IsShown() then
            return
        end

        local tooltip = GameTooltip
        tooltip:SetOwner(button, "ANCHOR_TOP")
        GameTooltip_AddInstructionLine(tooltip, Lockit.UI_LOOT_INFO_BUTTON_TOOLTIP_INSTRUCTION, true)

        tooltip:Show()
    end)

    button:HookScript("OnLeave", function()
        securecall(GameTooltip.Hide, GameTooltip)
    end)
end

--#endregion
