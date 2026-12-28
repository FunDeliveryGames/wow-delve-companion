---@diagnostic disable: undefined-global
local T, Harness = ...

local Case = T.Suite("Expansions")

local TWW, MIDNIGHT = 10, 11
local TWW_TIER, MIDNIGHT_TIER, SEASON_TIER = 11, 12, 13

--- Load the resolver and the Delves list.
---@param serverExpansion number? The client's one by default.
---@return table h
---@return table Expansions
local function Start(serverExpansion)
    local h = Harness.New()
    h.world.serverExpansion = serverExpansion

    local addon = h:LoadAddon()
    h:LoadFile("Source/Utility/Expansions.lua", "DelveCompanion", h.addonTable)
    addon.EJExtension = {}
    h:LoadFile("Source/Modules/EJExtension/DelvesList/DelvesList.lua", "DelveCompanion", h.addonTable)

    return h, addon.Expansions
end

--- Open the expansion dropdown of the Delves tab.
---@param tier number Tier selected in the journal.
---@param SelectedCallback function?
---@return table[] radios
local function OpenDelvesDropdown(h, tier, SelectedCallback)
    h.env.EJ_GetCurrentTier = function()
        return tier
    end

    local radios = {}
    local rootDescription = {
        SetTag = function() end,
        CreateRadio = function(_, text, IsSelected, SetSelected, data)
            radios[#radios + 1] = { text = text, IsSelected = IsSelected, SetSelected = SetSelected, data = data }
        end
    }
    local dropdown = {
        SetupMenu = function(self, generator)
            generator(self, rootDescription)
        end
    }

    h.addonTable.DelveCompanion.EJExtension.DelvesList:SetupExpansionDropdownForDelves(
        { instanceSelect = { ExpansionDropdown = dropdown } }, SelectedCallback or function() end)
    return radios
end

---@return number[] expansions
local function GetListed(radios)
    local listed = {}
    for i, radio in ipairs(radios) do
        listed[i] = radio.data
    end
    return listed
end

---@return number[] expansions
local function GetSelected(radios)
    local selected = {}
    for _, radio in ipairs(radios) do
        if radio.IsSelected(radio.data) then
            selected[#selected + 1] = radio.data
        end
    end
    return selected
end

Case("expansions are converted to tiers and back", function()
    local _, Expansions = Start()

    T.Equals(Expansions:ToTier(TWW), TWW_TIER)
    T.Equals(Expansions:ToTier(MIDNIGHT), MIDNIGHT_TIER)
    for expansion = 0, MIDNIGHT do
        T.Equals(Expansions:FromTier(Expansions:ToTier(expansion)), expansion)
    end
end)

Case("Current Season is the current expansion", function()
    local _, Expansions = Start()
    T.Equals(Expansions:FromTier(SEASON_TIER), MIDNIGHT)
end)

Case("the Delves dropdown lists only expansions with Delves", function()
    local h = Start()
    local radios = OpenDelvesDropdown(h, MIDNIGHT_TIER)

    T.ListEquals(GetListed(radios), { TWW, MIDNIGHT })
    T.Equals(radios[1].text, "Expansion 10")
end)

Case("the Delves dropdown always has a selected expansion", function()
    local h = Start()

    T.ListEquals(GetSelected(OpenDelvesDropdown(h, TWW_TIER)), { TWW })
    T.ListEquals(GetSelected(OpenDelvesDropdown(h, MIDNIGHT_TIER)), { MIDNIGHT })
    T.ListEquals(GetSelected(OpenDelvesDropdown(h, SEASON_TIER)), { MIDNIGHT }, "Current Season")
end)

Case("an expansion which is not released yet is not used", function()
    local h, Expansions = Start(TWW)

    T.Equals(Expansions:GetCurrent(), TWW)
    for _, tier in ipairs({ TWW_TIER, MIDNIGHT_TIER, SEASON_TIER }) do
        local radios = OpenDelvesDropdown(h, tier)
        T.ListEquals(GetListed(radios), { TWW })
        T.ListEquals(GetSelected(radios), { TWW }, "tier " .. tier)
    end
end)
