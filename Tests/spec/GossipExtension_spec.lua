---@diagnostic disable: undefined-global
local T, Harness = ...

local Case = T.Suite("GossipExtension")

local SHOW_EVENT = "PLAYER_INTERACTION_MANAGER_FRAME_SHOW"
local GOSSIP, MERCHANT, TIERED_ENTRANCE = 3, 5, 78
local TIER, DELAY_SEC = 8, 5

--- Frame stand-in: remembers its text and shown state, ignores other calls.
local function Region()
    local region = { shown = false, scripts = {} }
    function region:Show() self.shown = true end
    function region:Hide() self.shown = false end
    function region:SetShown(shown) self.shown = shown end
    function region:IsShown() return self.shown end
    function region:SetText(text) self.text = text end
    function region:SetChecked() end
    function region:HookScript(name, fn) self.scripts[name] = fn end
    return region
end

--- Load the module with auto enter on. The entrance isn't a known Delve, so only the auto enter flow runs.
local function Start()
    local h = Harness.New()
    local env = h.env
    h.entered = {}

    env.DELVES_DIFFICULTY_PICKER_ENTER = "Enter"
    env.Enum.PlayerInteractionType = { Gossip = GOSSIP, TieredEntrance = TIERED_ENTRANCE }
    env.Enum.TieredEntranceType = { Delve = 1 }
    env.GetCVarTableValue = function()
        return 11
    end
    env.C_DelvesUI = {
        GetTieredEntranceType = function() return 1 end,
        GetDelveEntranceHeaderString = function() return nil end,
        GetTieredEntrancePDEID = function() return 1 end,
        HasActiveDelve = function() return false end,
        SelectDelveEntranceTier = function(tier)
            h.entered[#h.entered + 1] = tier
        end
    }

    h.teleports = 0
    env.C_PartyInfo = {
        DelveTeleportOut = function()
            h.teleports = h.teleports + 1
        end
    }
    env.hooksecurefunc = function(name, hook)
        T.Equals(name, "StaticPopup_Show")
        h.OnPopupShown = hook
    end

    local picker = Region()
    picker.EnterDelveButton = Region()
    env.DelvesDifficultyPickerFrame = picker
    h.picker = picker

    local addon = h:LoadAddon()
    env.DelveCompanionAccountData = {
        delveAutoEnterEnabled = true,
        delveAutoEnterTier = TIER,
        delveAutoEnterDelaySec = DELAY_SEC
    }
    h:LoadSettings()
    h:LoadTiming("DelveCompanion", h.addonTable)
    h:LoadFile("Source/Modules/GossipExtension/GossipExtension.lua", "DelveCompanion", h.addonTable)
    addon.ProgressTracker = { IsInDelve = function() return false end }
    addon.LootInfo = Region()

    local gossip = addon.GossipExtension
    gossip.CreateLootInfoButton = function(self) self.LootInfoButton = Region() end
    gossip.CreateAutoEnterCancelButton = function(self) self.CancelAutoEnterButton = Region() end
    gossip.CreateAutoExitCheckbox = function(self) self.AutoExitCheckbox = Region() end
    gossip.CreateAutoEnterCheckbox = function(self)
        self.AutoEnterCheckbox = Region()
        self.AutoEnterCheckbox.Text = Region()
    end
    gossip:Init()

    --- Open the picker and wait until the countdown starts.
    function h:Open()
        picker:Show()
        self:FireEvent(SHOW_EVENT, TIERED_ENTRANCE)
        self:Advance(0.25)
    end

    function h:Close()
        picker:Hide()
        picker.scripts.OnHide(picker)
    end

    function h:ExitDelve()
        env.EventRegistry:TriggerEvent(addon.Definitions.Events.PROGRESS_TRACKER.DELVE_EXITED)
    end

    return h, gossip
end

Case("enters after the countdown", function()
    local h, gossip = Start()

    h:Open()
    T.Equals(h.picker.EnterDelveButton.text, "Enter: 5")
    T.True(gossip.CancelAutoEnterButton.shown)
    h:Advance(DELAY_SEC - 1)
    T.Equals(h.picker.EnterDelveButton.text, "Enter: 1")
    T.Equals(#h.entered, 0)

    h:Advance(1)
    T.ListEquals(h.entered, { TIER })
    T.Equals(h.picker.EnterDelveButton.text, "Enter")
    T.False(gossip.CancelAutoEnterButton.shown)
end)

Case("reopening the picker starts the countdown over and enters once", function()
    local h = Start()

    h:Open()
    h:Advance(3.5)
    h:Close()
    h:Open()
    T.Equals(h.picker.EnterDelveButton.text, "Enter: 5")

    h:Advance(DELAY_SEC - 0.1)
    T.Equals(#h.entered, 0, "the full delay applies")
    T.Equals(h.picker.EnterDelveButton.text, "Enter: 1", "one chain updates the button")
    h:Advance(DELAY_SEC)
    T.ListEquals(h.entered, { TIER })
end)

Case("closing the picker stops the countdown", function()
    local h = Start()

    h:Open()
    h:Close()
    T.Equals(h:ActiveTimers(), 0)
    h:Advance(20)
    T.Equals(#h.entered, 0)
end)

Case("a cancelled countdown stays cancelled until the picker is reopened", function()
    local h, gossip = Start()

    h:Open()
    h:Advance(1)
    gossip:CancelAutoEnter()
    T.Equals(h.picker.EnterDelveButton.text, "Enter")
    T.False(gossip.CancelAutoEnterButton.shown)

    h:Open() -- Shown again without having been hidden.
    h:Advance(20)
    T.Equals(#h.entered, 0)

    h:Close()
    h:Open()
    h:Advance(DELAY_SEC)
    T.ListEquals(h.entered, { TIER })
end)

Case("another exit starts the cooldown over", function()
    local h, gossip = Start()

    h:ExitDelve()
    h:Advance(8)
    h:ExitDelve()
    h:Advance(8)
    T.True(gossip.exitCooldown:IsActive(), "16 s after the first exit, 8 s after the second")

    h:Open()
    h:Advance(1)
    T.Equals(h.picker.EnterDelveButton.text, "Enter", "no countdown during the cooldown")

    h:Advance(1)
    T.False(gossip.exitCooldown:IsActive())
    h:Open()
    h:Advance(DELAY_SEC)
    T.ListEquals(h.entered, { TIER })
end)

Case("leaving a Delve stops a running countdown", function()
    local h = Start()

    h:Open()
    h:ExitDelve()
    T.Equals(h.picker.EnterDelveButton.text, "Enter")
    h:Advance(20)
    T.Equals(#h.entered, 0)
end)

Case("reopening the picker doesn't end the exit cooldown", function()
    local h, gossip = Start()

    h:Open()
    h:ExitDelve()
    h:Close()
    h:Open()
    T.Equals(h.picker.EnterDelveButton.text, "Enter", "no countdown during the cooldown")
    T.False(gossip.CancelAutoEnterButton.shown)
    h:Advance(9)
    T.Equals(#h.entered, 0)

    h:Close()
    h:Advance(1)
    h:Open()
    T.Equals(h.picker.EnterDelveButton.text, "Enter: 5", "the cooldown is over")
end)

Case("an unrelated window doesn't replace a pending one", function()
    local h = Start()

    h.picker:Show()
    h:FireEvent(SHOW_EVENT, TIERED_ENTRANCE)
    h:FireEvent(SHOW_EVENT, MERCHANT)
    h:Advance(0.25)
    T.Equals(h.picker.EnterDelveButton.text, "Enter: 5")
end)

Case("auto exit leaves the Delve only from its own popup and when enabled", function()
    local h = Start()
    local settings = h.addonTable.DelveCompanion.AddonSettings

    h.OnPopupShown("ANY", nil, nil, 424700)
    T.Equals(h.teleports, 0, "disabled by default")

    settings:Set("delveAutoExitEnabled", true)
    h.OnPopupShown("ANY", nil, nil, 1)
    h.OnPopupShown("ANY")
    T.Equals(h.teleports, 0, "other popups")
    h.OnPopupShown("ANY", nil, nil, 424700)
    T.Equals(h.teleports, 1)
end)
