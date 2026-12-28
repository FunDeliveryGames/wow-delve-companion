local _, AddonTbl = ...

---@type DelveCompanion
local DelveCompanion = AddonTbl.DelveCompanion

---@type Config
local Config = DelveCompanion.Config

--- Converts expansions (LE_EXPANSION, starting from 0) to Encounter Journal tiers (starting from 1) and back.
--- The addon works with expansions. Tiers should be used only to call the journal's API.
--- Blizzard's `GetEJTierDataTableID` and `GetEJTierData` are not used, because they are available only after the journal is loaded.
---@class (exact) Expansions
local Expansions = {}
DelveCompanion.Expansions = Expansions

--- The latest expansion available on the server.
--- `LE_EXPANSION_LEVEL_CURRENT` is the one of the client, so it's ahead of the server during a pre-patch.
---@param self Expansions
---@return number expansion LE_EXPANSION.
function Expansions:GetCurrent()
    return GetServerExpansionLevel()
end

---@param self Expansions
---@param expansion number LE_EXPANSION.
---@return number tier
function Expansions:ToTier(expansion)
    return expansion + 1
end

--- "Current Season" is the tier after the last expansion, so it's resolved to the current expansion.
---@param self Expansions
---@param tier number
---@return number expansion LE_EXPANSION. Never later than the current one.
function Expansions:FromTier(tier)
    return math.min(tier - 1, self:GetCurrent())
end

--- Fill a dropdown menu with the expansions having Delves.
---@param self Expansions
---@param rootDescription table
---@param IsSelected fun(expansion: number): boolean
---@param SetSelected fun(expansion: number)
function Expansions:AddRadios(rootDescription, IsSelected, SetSelected)
    for expansion = Config.DELVES_MIN_EXPANSION, self:GetCurrent() do
        rootDescription:CreateRadio(GetExpansionName(expansion), IsSelected, SetSelected, expansion)
    end
end
