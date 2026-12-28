local _, AddonTbl = ...

---@type DelveCompanion
local DelveCompanion = AddonTbl.DelveCompanion

--#region Constants

-- TODO: Move the texts to the Lockit.
---@type string `%s`: number of the tier, or `??` in Nemesis Delves.
local TIER_FORMAT = "T%s"
---@type string
local CHAMBERS_FORMAT = "Chambers: %d"
---@type string
local FINAL_BOSS_TEXT = "Final Boss |A:common-icon-checkmark:12:12|a"

---@type string Displayed instead of unknown data.
local UNKNOWN_TEXT = "-"
---@type string `||` is displayed as a single `|`.
local INFO_SEPARATOR = " || "

---@type table<number, string> Atlases by `Enum.CompanionRoleType`. The same ones are used in the Companion's ability list.
local COMPANION_ROLE_ATLASES = {
    [Enum.CompanionRoleType.Dps] = "UI-LFG-RoleIcon-DPS-Micro-Raid",
    [Enum.CompanionRoleType.Heal] = "UI-LFG-RoleIcon-Healer-Micro-Raid",
    [Enum.CompanionRoleType.Tank] = "UI-LFG-RoleIcon-Tank-Micro-Raid"
}
--#endregion

--#region Formatting

---@param time number Server time.
---@return string # Short date in the format of the client's locale.
local function FormatDate(time)
    local info = date("*t", time)
    return FormatShortDate(info.day, info.month, info.year % 100)
end

---@param run DelveRun
---@return string
local function FormatTier(run)
    local tier = run.tier or run.tierText
    return tier and TIER_FORMAT:format(tier) or UNKNOWN_TEXT
end

---@param seconds number
---@return string
local function FormatDuration(seconds)
    local totalMinutes = math.max(1, math.floor(seconds / 60))
    local hours, minutes = math.floor(totalMinutes / 60), totalMinutes % 60
    if hours > 0 then
        return format(_G["GARRISON_DURATION_HOURS_MINUTES"], hours, minutes)
    end

    return format(_G["GARRISON_DURATION_MINUTES"], minutes)
end

--- Name, Story Variant and progress in the Labyrinth. Missing parts are skipped.
---@param run DelveRun
---@return string
local function FormatInfo(run)
    local record = DelveCompanion.DelvesData:Get(run.mapID)
    local parts = { record and record.delveName or UNKNOWN_TEXT }

    if run.story then
        parts[#parts + 1] = run.story
    end
    if run.labyrinth then
        parts[#parts + 1] = CHAMBERS_FORMAT:format(run.labyrinth.chambers)
        if run.labyrinth.isBossKilled then
            parts[#parts + 1] = FINAL_BOSS_TEXT
        end
    end

    return table.concat(parts, INFO_SEPARATOR)
end
--#endregion

--- A completed Delve in the list. Rows are reused for different runs.
---@class (exact) WeeklyStatsRunRow : WeeklyStatsRunRowXml
DelveCompanion_WeeklyStatsRunRowMixin = {}

---@param widget CustomActionWidget
---@param spellID number?
local function SetCurio(widget, spellID)
    if spellID then
        widget:SetFrameInfo(DelveCompanion.Definitions.CodeType.Spell, spellID)
    end
    widget:SetShown(spellID ~= nil)
end

---@param self WeeklyStatsRunRow
---@param run DelveRun
function DelveCompanion_WeeklyStatsRunRowMixin:Init(run)
    self.Date:SetText(FormatDate(run.finishedAt))
    self.BountifulIcon:SetShown(run.bountiful == true)
    self.Tier:SetText(FormatTier(run))
    self.Info:SetText(FormatInfo(run))
    self.Duration:SetText(FormatDuration(run.duration))
    self.Deaths:SetText(run.deaths)

    -- By ID, not by index as in `C_SpecializationInfo.GetSpecializationInfo`: it works for any class.
    local specIcon = run.spec and select(4, GetSpecializationInfoByID(run.spec))
    self.SpecIcon:SetTexture(specIcon)
    self.SpecIcon:SetShown(specIcon ~= nil)

    local roleAtlas = COMPANION_ROLE_ATLASES[run.companionRole]
    if roleAtlas then
        self.CompanionRoleIcon:SetAtlas(roleAtlas)
    end
    self.CompanionRoleIcon:SetShown(roleAtlas ~= nil)
    SetCurio(self.CombatCurio, run.combatCurio)
    SetCurio(self.UtilityCurio, run.utilityCurio)
end

--#region XML Annotations

--- `DelveCompanionWeeklyStatsRunRowTemplate`
---@class (exact) WeeklyStatsRunRowXml : Frame
---@field Background Texture
---@field Date FontString
---@field BountifulIcon Texture
---@field Tier FontString
---@field Info FontString
---@field Duration FontString
---@field DeathsIcon Texture
---@field Deaths FontString
---@field SpecIcon Texture
---@field CompanionRoleIcon Texture
---@field CombatCurio CustomActionWidget
---@field UtilityCurio CustomActionWidget
--#endregion
