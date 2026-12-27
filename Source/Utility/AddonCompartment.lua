local addonName, AddonTbl = ...

---@type DelveCompanion
local DelveCompanion = AddonTbl.DelveCompanion

---@type Lockit
local Lockit = DelveCompanion.Lockit
---@type Definitions
local Definitions = DelveCompanion.Definitions

--#region Addon Compartment

---@param tooltip GameTooltip
function DelveCompanion_CompartmentSetTooltipContent(tooltip)
    GameTooltip_SetTitle(tooltip, Lockit.UI_ADDON_NAME, nil, true)
    GameTooltip_AddBlankLineToTooltip(tooltip)

    if InCombatLockdown() then
        GameTooltip_AddErrorLine(tooltip, _G["ERR_AFFECTING_COMBAT"], true)
    else
        GameTooltip_AddNormalLine(tooltip, Lockit.UI_COMPARTMENT_DESCRIPTION_LEFT_CLICK, true)
        GameTooltip_AddNormalLine(tooltip, Lockit.UI_COMPARTMENT_DESCRIPTION_RIGHT_CLICK, true)
    end
end

function DelveCompanion_CompartmentOpenDelvesInfo()
    local name = Definitions.DependencyAddonName.encounterJournal
    if not C_AddOns.IsAddOnLoaded(name) then
        C_AddOns.LoadAddOn(name)
    end

    local id = C_DelvesUI.GetDelvesFactionForSeason()
    EncounterJournal_OpenToJourney(id)
end

--- Used in `TOC` file for [AddonCompartmentFuncOnEnter](https://warcraft.wiki.gg/wiki/TOC_format#AddonCompartmentFuncOnEnter).
---@param addonName string
---@param menuButtonFrame table
function DelveCompanion_CompartmentOnEnter(addonName, menuButtonFrame)
    local tooltip = GameTooltip

    tooltip:SetOwner(menuButtonFrame, "ANCHOR_NONE")
    tooltip:SetPoint("TOPRIGHT", menuButtonFrame, "TOPLEFT")
    DelveCompanion_CompartmentSetTooltipContent(tooltip)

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
    if InCombatLockdown() then
        return
    end

    if buttonName == Definitions.ButtonAlias.leftClick then
        DelveCompanion_CompartmentOpenDelvesInfo()
    elseif buttonName == Definitions.ButtonAlias.rightClick then
        DelveCompanion.AddonSettings:Open()
    end
end

--#endregion
