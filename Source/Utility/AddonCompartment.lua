local addonName, AddonTbl = ...

---@type DelveCompanion
local DelveCompanion = AddonTbl.DelveCompanion

---@type Lockit
local Lockit = DelveCompanion.Lockit
---@type Definitions
local Definitions = DelveCompanion.Definitions

--#region Launcher

--- Actions behind all entry points of the addon: the addon compartment, the minimap icon and the slash command.
---@class (exact) Launcher
local Launcher = {}
DelveCompanion.Launcher = Launcher

--- Fill the tooltip with the description of clicks.
---@param self Launcher
---@param tooltip GameTooltip
function Launcher:SetTooltip(tooltip)
    GameTooltip_SetTitle(tooltip, Lockit.UI_ADDON_NAME, nil, true)
    GameTooltip_AddBlankLineToTooltip(tooltip)

    if InCombatLockdown() then
        GameTooltip_AddErrorLine(tooltip, _G["ERR_AFFECTING_COMBAT"], true)
    else
        GameTooltip_AddNormalLine(tooltip, Lockit.UI_COMPARTMENT_DESCRIPTION_LEFT_CLICK, true)
        GameTooltip_AddNormalLine(tooltip, Lockit.UI_COMPARTMENT_DESCRIPTION_RIGHT_CLICK, true)
    end
end

--- Open the Journey of the current Delves season. Does nothing in combat.
---@param self Launcher
function Launcher:OpenDelvesInfo()
    if InCombatLockdown() then
        return
    end

    local name = Definitions.DependencyAddonName.encounterJournal
    if not C_AddOns.IsAddOnLoaded(name) then
        C_AddOns.LoadAddOn(name)
    end

    local id = C_DelvesUI.GetDelvesFactionForSeason()
    EncounterJournal_OpenToJourney(id)
end

--- Left click opens Delves info, right click opens the settings. Does nothing in combat.
---@param self Launcher
---@param buttonName string
function Launcher:OnClick(buttonName)
    if InCombatLockdown() then
        return
    end

    if buttonName == Definitions.ButtonAlias.leftClick then
        self:OpenDelvesInfo()
    elseif buttonName == Definitions.ButtonAlias.rightClick then
        DelveCompanion.AddonSettings:Open()
    end
end
--#endregion

--#region Addon Compartment
-- Globals are required by the `TOC` file. Don't call them from the addon: use Launcher.

--- Used in `TOC` file for [AddonCompartmentFuncOnEnter](https://warcraft.wiki.gg/wiki/TOC_format#AddonCompartmentFuncOnEnter).
---@param addonName string
---@param menuButtonFrame table
function DelveCompanion_CompartmentOnEnter(addonName, menuButtonFrame)
    local tooltip = GameTooltip

    tooltip:SetOwner(menuButtonFrame, "ANCHOR_NONE")
    tooltip:SetPoint("TOPRIGHT", menuButtonFrame, "TOPLEFT")
    Launcher:SetTooltip(tooltip)

    tooltip:Show()
end

--- Used in `TOC` file for [AddonCompartmentFuncOnLeave](https://warcraft.wiki.gg/wiki/TOC_format#AddonCompartmentFuncOnLeave).
---@param addonName string
---@param menuButtonFrame table
function DelveCompanion_CompartmentOnLeave(addonName, menuButtonFrame)
    securecall(GameTooltip.Hide, GameTooltip)
end

--- Used in `TOC` file for [AddonCompartmentFunc](https://warcraft.wiki.gg/wiki/TOC_format#AddonCompartmentFunc).
---@param addonName string
---@param buttonName string
function DelveCompanion_CompartmentOnClick(addonName, buttonName)
    Launcher:OnClick(buttonName)
end

--#endregion
