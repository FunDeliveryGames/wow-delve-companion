local _, AddonTbl = ...

---@type DelveCompanion
local DelveCompanion = AddonTbl.DelveCompanion

--#region Constants

-- TODO: Move the texts to the Lockit.
---@type string
local DURATION_FORMAT = "Duration: %s"
---@type string
local SOLO_TEXT = "Solo"
---@type string `%d`: number of players.
local PARTY_FORMAT = "Party (%d)"
---@type string Not a name: each season may have another companion.
local COMPANION_TEXT = "Companion:"
---@type string
local STORY_FORMAT = "Story Variant: %s"
---@type string
local CHAMBERS_FORMAT = "Chambers: %s"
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

---@param run DelveRun
---@return string
local function FormatLabyrinth(run)
    local labyrinth = run.labyrinth
    local text = CHAMBERS_FORMAT:format(labyrinth and labyrinth.chambers or UNKNOWN_TEXT)
    if labyrinth and labyrinth.isBossKilled then
        text = text .. INFO_SEPARATOR .. FINAL_BOSS_TEXT
    end
    return text
end

--- The part that depends on the kind of the Delve.
---@param run DelveRun
---@return string
local function FormatProgress(run)
    local kinds = DelveCompanion.Definitions.DelveKind
    local record = DelveCompanion.DelvesData:Get(run.mapID)
    local kind = record and record.kind or kinds.Regular

    if kind == kinds.Labyrinth then
        return FormatLabyrinth(run)
    elseif kind == kinds.Regular then
        return STORY_FORMAT:format(run.story or UNKNOWN_TEXT)
    end

    return "" -- Nothing to display for Nemesis Delves.
end
--#endregion

--- The third level of the list: details of a completed Delve.
---@class (exact) WeeklyStatsRunDetails : WeeklyStatsRunDetailsXml
DelveCompanion_WeeklyStatsRunDetailsMixin = {}

---@param widget CustomActionWidget
---@param spellID number?
local function SetCurio(widget, spellID)
    if spellID then
        widget:SetFrameInfo(DelveCompanion.Definitions.CodeType.Spell, spellID)
    end
    widget:SetShown(spellID ~= nil)
end

---@param self WeeklyStatsRunDetails
---@param run DelveRun
function DelveCompanion_WeeklyStatsRunDetailsMixin:SetCompanion(run)
    local roleAtlas = COMPANION_ROLE_ATLASES[run.companionRole]
    if roleAtlas then
        self.CompanionRoleIcon:SetAtlas(roleAtlas)
    end
    self.CompanionRoleIcon:SetShown(roleAtlas ~= nil)
    SetCurio(self.CombatCurio, run.combatCurio)
    SetCurio(self.UtilityCurio, run.utilityCurio)

    local isKnown = roleAtlas or run.combatCurio or run.utilityCurio
    self.Companion:SetText(isKnown and COMPANION_TEXT or COMPANION_TEXT .. " " .. UNKNOWN_TEXT)
end

---@param self WeeklyStatsRunDetails
---@param node TreeNodeMixin Its data is [DelveRun](lua://DelveRun).
function DelveCompanion_WeeklyStatsRunDetailsMixin:Init(node)
    ---@type DelveRun
    local run = node:GetData()

    self.Duration:SetText(DURATION_FORMAT:format(FormatDuration(run.duration)))
    self.Party:SetText(run.players > 1 and PARTY_FORMAT:format(run.players) or SOLO_TEXT)
    self:SetCompanion(run)
    self.Progress:SetText(FormatProgress(run))
end

--#region XML Annotations

--- `DelveCompanionWeeklyStatsRunDetailsTemplate`
---@class (exact) WeeklyStatsRunDetailsXml : Frame
---@field Background Texture
---@field BottomBorder Texture
---@field Duration FontString
---@field Party FontString
---@field Companion FontString
---@field CompanionRoleIcon Texture
---@field CombatCurio CustomActionWidget
---@field UtilityCurio CustomActionWidget
---@field Progress FontString Story Variant, or progress in the Labyrinth.
--#endregion
