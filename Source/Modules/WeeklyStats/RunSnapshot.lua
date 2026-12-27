local _, AddonTbl = ...

---@type DelveCompanion
local DelveCompanion = AddonTbl.DelveCompanion

--#region Constants

---@type number WidgetID of the Delve header in the Objective Tracker from [Wago](https://wago.tools/db2/UiWidget). Used if the current scenario step doesn't provide its widgets.
local DELVE_HEADER_WIDGET_ID = 6183

---@type number Position of `instanceServerID` in the returns of `GetInstanceInfo`.
local INSTANCE_SERVER_ID_INDEX = 12

---@type number Party units are `party1`-`party4`. The player is not one of them.
local MAX_PARTY_UNITS = 4

---@type number Scenario that starts when the final boss of the Labyrinth is killed.
local LABYRINTH_BOSS_KILLED_SCENARIO = 3706
---@type table<number, boolean> [Scenarios](https://wago.tools/db2/Scenario) of the Labyrinth that are not chambers. Each of the others is one: there are many, and new ones may be added.
local LABYRINTH_OTHER_SCENARIOS = {
    [3342] = true,                           -- Choosing the next chamber.
    [3721] = true,                           -- The same, when all chambers are cleared.
    [3444] = true,                           -- The final boss.
    [3678] = true,                           -- The final boss, not seen in the game.
    [LABYRINTH_BOSS_KILLED_SCENARIO] = true,
    [3424] = true                            -- Treasure Room.
}
--#endregion

--- Reads the state of the current Delve from the game. Keeps nothing.
--- Data that is missing or secret is returned as `nil`.
---@class WeeklyStatsRunSnapshot
local RunSnapshot = {}
DelveCompanion.WeeklyStats.Snapshot = RunSnapshot

---@param value any
---@return any # `nil` if the value is secret.
local function Readable(value)
    if issecretvalue and issecretvalue(value) then
        return nil
    end

    return value
end

--#region Delve

--- The Delve the player is in. Call only while a Delve is in progress.
---@param self WeeklyStatsRunSnapshot
---@return DelveRecord? # `nil` for unknown content, or if the map data is not available yet.
function RunSnapshot:GetDelve()
    local DelvesData = DelveCompanion.DelvesData
    return DelvesData:FindByMap(C_Map.GetBestMapForUnit("player"))
        or DelvesData:FindByEntranceName((GetInstanceInfo()))
end

--- Name of the active Story Variant. The game returns it in a line like `Story Variant: |cnWHITE_FONT_COLOR:Invasive Glow`.
--- Only the name is colored, so it's found without knowing the localized prefix.
---@param self WeeklyStatsRunSnapshot
---@param record DelveRecord
---@return string? story The whole line if nothing in it is colored.
function RunSnapshot:GetStory(record)
    local line = record.storyVariant
    if not line then
        return nil
    end

    local name = line:match("|cn[^:]*:(.*)") or line:match("|c%x%x%x%x%x%x%x%x(.*)")
    name = name and strtrim((name:gsub("|r.*", "")))
    return name and name ~= "" and name or line
end

---@param self WeeklyStatsRunSnapshot
---@return number? stage `nil` between the scenarios of a Labyrinth, when the game returns 0.
---@return number? scenarioID Stages can be compared only within the same scenario. Each Labyrinth chamber is a separate one.
function RunSnapshot:GetStage()
    local info = C_ScenarioInfo.GetScenarioInfo()
    local stage = info and Readable(info.currentStage)
    if not stage or stage == 0 then
        return nil, nil
    end

    return stage, Readable(info.scenarioID)
end

--- The current part of the Labyrinth. Call only while the player is in it.
---@param self WeeklyStatsRunSnapshot
---@return number? chamber Scenario ID of the current chamber. `nil` if the player is not in a chamber.
---@return boolean isCleared Whether the chamber is cleared: its scenario has no stages anymore.
---@return boolean isBossKilled Whether the final boss has just been killed. `false` again in the Treasure Room.
function RunSnapshot:GetLabyrinthState()
    local info = C_ScenarioInfo.GetScenarioInfo()
    local scenarioID, numStages = info and Readable(info.scenarioID), info and Readable(info.numStages)
    if not scenarioID or not numStages or LABYRINTH_OTHER_SCENARIOS[scenarioID] then
        return nil, false, scenarioID == LABYRINTH_BOSS_KILLED_SCENARIO
    end

    return scenarioID, numStages == 0, false
end

--- ID of the instance. Not documented, so it may be unavailable.
---@param self WeeklyStatsRunSnapshot
---@return number? serverID
function RunSnapshot:GetServerID()
    return Readable((select(INSTANCE_SERVER_ID_INDEX, GetInstanceInfo())))
end
--#endregion

--#region Tier

---@return number? tier
local function GetTierFromApi()
    local info = C_DelvesUI.GetActiveDelveTier()
    local tier = info and Readable(info.tier)
    return tier and tier > 0 and tier or nil
end

---@param widgetID number
---@return string? text Displayed tier, without color codes.
local function GetWidgetTierText(widgetID)
    local info = C_UIWidgetManager.GetScenarioHeaderDelvesWidgetVisualizationInfo(widgetID)
    local text = info and Readable(info.tierText)
    if type(text) ~= "string" then
        return nil
    end

    text = strtrim((text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]*:", ""):gsub("|r", "")))
    return text ~= "" and text or nil
end

---@return string?
local function GetTierText()
    local step = C_ScenarioInfo.GetScenarioStepInfo()
    local setID = step and step.widgetSetID

    for _, widget in ipairs(setID and C_UIWidgetManager.GetAllWidgetsBySetID(setID) or {}) do
        if widget.widgetType == Enum.UIWidgetVisualizationType.ScenarioHeaderDelves then
            local text = GetWidgetTierText(widget.widgetID)
            if text then
                return text
            end
        end
    end

    return GetWidgetTierText(DELVE_HEADER_WIDGET_ID)
end

--- The API may return 0 inside a Delve, so the text in the Objective Tracker is the fallback.
---@param self WeeklyStatsRunSnapshot
---@return number? tier
---@return string? tierText Only if the displayed tier is not a number.
function RunSnapshot:GetTier()
    local tier = GetTierFromApi()
    if tier then
        return tier, nil
    end

    local text = GetTierText()
    tier = text and tonumber(text:match("%d+"))
    if tier then
        return tier > 0 and tier or nil, nil
    end

    return nil, text
end
--#endregion

--#region Players

--- Number of players inside the Delve, including this one.
--- Not counted: companions (the game shows them as party members), and party members that are outside.
---@param self WeeklyStatsRunSnapshot
---@param record DelveRecord
---@return number
function RunSnapshot:GetPlayers(record)
    local count = 1

    for index = 1, MAX_PARTY_UNITS do
        local unit = "party" .. index
        if UnitExists(unit) and UnitIsPlayer(unit) and not UnitInPartyIsAI(unit)
            and DelveCompanion.DelvesData:FindByMap(C_Map.GetBestMapForUnit(unit)) == record
        then
            count = count + 1
        end
    end

    return count
end

---@param self WeeklyStatsRunSnapshot
---@return number? spec
---@return string? role
function RunSnapshot:GetSpec()
    local index = C_SpecializationInfo.GetSpecialization()
    if not index then
        return nil, nil
    end

    local spec, _, _, _, role = C_SpecializationInfo.GetSpecializationInfo(index)
    if not spec or spec == 0 then
        return nil, nil
    end

    return spec, role
end
--#endregion

--#region Companion

-- `C_DelvesUI` functions use the active companion if its ID is omitted.
-- Don't pass the result of `GetCompanionInfoForActivePlayer` to them: it's another kind of ID (one per season), and they return 0 for it.

--- The selected option of a node in the companion's configuration.
---@param configID number
---@param nodeID number?
---@return table? entryInfo
local function GetSelectedEntry(configID, nodeID)
    local node = nodeID and nodeID ~= 0 and C_Traits.GetNodeInfo(configID, nodeID)
    local entryID = node and node.activeEntry and node.activeEntry.entryID
    return entryID and C_Traits.GetEntryInfo(configID, entryID) or nil
end

--- Each role is a subtree of the companion's configuration. Only the selected one is active.
---@param configID number
---@return number? role A value of `Enum.CompanionRoleType`.
local function GetCompanionRole(configID)
    for _, role in pairs(Enum.CompanionRoleType) do
        local subTreeID = C_DelvesUI.GetRoleSubtreeForCompanion(role)
        local subTree = subTreeID and subTreeID ~= 0 and C_Traits.GetSubTreeInfo(configID, subTreeID)
        if subTree and subTree.isActive then
            return role
        end
    end

    return nil
end

---@param configID number
---@param curioType number A value of `Enum.CurioType`.
---@return number? spellID
local function GetCurio(configID, curioType)
    local entry = GetSelectedEntry(configID, C_DelvesUI.GetCurioNodeForCompanion(curioType))
    local definition = entry and entry.definitionID and C_Traits.GetDefinitionInfo(entry.definitionID)
    return definition and Readable(definition.overriddenSpellID or definition.spellID) or nil
end

--- Current companion and its configuration.
---@param self WeeklyStatsRunSnapshot
---@return number? companion ID of the companion in the current season.
---@return number? role A value of `Enum.CompanionRoleType`.
---@return number? combatCurio Spell ID.
---@return number? utilityCurio Spell ID.
function RunSnapshot:GetCompanion()
    local companionID = C_DelvesUI.GetCompanionInfoForActivePlayer()
    if not companionID or companionID == 0 then
        return nil
    end

    local treeID = C_DelvesUI.GetTraitTreeForCompanion()
    local configID = treeID and treeID ~= 0 and C_Traits.GetConfigIDByTreeID(treeID)
    if not configID then
        return companionID
    end

    return companionID,
        GetCompanionRole(configID),
        GetCurio(configID, Enum.CurioType.Combat),
        GetCurio(configID, Enum.CurioType.Utility)
end
--#endregion
