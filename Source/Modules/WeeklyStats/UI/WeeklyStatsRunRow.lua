local _, AddonTbl = ...

---@type DelveCompanion
local DelveCompanion = AddonTbl.DelveCompanion

--#region Constants

-- TODO: Move the texts to the Lockit.
---@type string `%s`: number of the tier, or `??` in Nemesis Delves.
local TIER_FORMAT = "T%s"
---@type string Displayed instead of unknown data.
local UNKNOWN_TEXT = "-"

---@type string
local BOUNTIFUL_ATLAS = "delves-bountiful"
---@type table<number, string> Atlases by [DelveKind](lua://DelveKind). The same ones are used in the Delves list.
local KIND_ATLASES = {
    [DelveCompanion.Definitions.DelveKind.Labyrinth] = "overworld-active-64x64",
    [DelveCompanion.Definitions.DelveKind.Nemesis] = "GM-icon-difficulty-mythicSelected-hover"
}
--#endregion

---@param run DelveRun
---@return string
local function FormatTier(run)
    local tier = run.tier or run.tierText
    return tier and TIER_FORMAT:format(tier) or UNKNOWN_TEXT
end

--- The second level of the list: a completed Delve.
---@class WeeklyStatsRunRow : WeeklyStatsExpandableRow, WeeklyStatsRunRowXml
DelveCompanion_WeeklyStatsRunRowMixin = {}

---@param self WeeklyStatsRunRow
---@param node TreeNodeMixin Its data is [DelveRun](lua://DelveRun).
function DelveCompanion_WeeklyStatsRunRowMixin:Init(node)
    self:InitNode(node)

    ---@type DelveRun
    local run = node:GetData()
    local record = DelveCompanion.DelvesData:Get(run.mapID)

    local kindAtlas = record and KIND_ATLASES[record.kind] or run.bountiful and BOUNTIFUL_ATLAS
    if kindAtlas then
        self.KindIcon:SetAtlas(kindAtlas)
    end
    self.KindIcon:SetShown(kindAtlas ~= nil)

    self.Tier:SetText(FormatTier(run))
    self.Title:SetText(record and record.delveName or UNKNOWN_TEXT)
    self.Deaths:SetText(run.deaths)

    -- By ID, not by index as in `C_SpecializationInfo.GetSpecializationInfo`: it works for any class.
    local specIcon = run.spec and select(4, GetSpecializationInfoByID(run.spec))
    self.SpecIcon:SetTexture(specIcon)
    self.SpecIcon:SetShown(specIcon ~= nil)
end

--#region XML Annotations

--- `DelveCompanionWeeklyStatsRunRowTemplate`
---@class WeeklyStatsRunRowXml
---@field KindIcon Texture
---@field Tier FontString
---@field Deaths FontString
---@field DeathsIcon Texture
---@field SpecIcon Texture
--#endregion
