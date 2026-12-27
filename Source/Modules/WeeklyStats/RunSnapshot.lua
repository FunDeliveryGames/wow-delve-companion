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

--- Find the Delve a map belongs to. Delves can have several floors, each with its own map.
---@param mapID number?
---@return DelveRecord?
local function GetDelveByMap(mapID)
    local DelvesData = DelveCompanion.DelvesData
    if not mapID then
        return nil
    end

    local currentID = mapID
    while currentID and currentID ~= 0 do
        local record = DelvesData:Get(currentID)
        if record then
            return record
        end

        local mapInfo = C_Map.GetMapInfo(currentID)
        currentID = mapInfo and mapInfo.parentMapID
    end

    local mapInfo = C_Map.GetMapInfo(mapID)
    return mapInfo and DelvesData:FindByEntranceName(mapInfo.name)
end

--- The Delve the player is in. Call only while a Delve is in progress.
---@param self WeeklyStatsRunSnapshot
---@return DelveRecord? # `nil` for unknown content, or if the map data is not available yet.
function RunSnapshot:GetDelve()
    return GetDelveByMap(C_Map.GetBestMapForUnit("player"))
        or DelveCompanion.DelvesData:FindByEntranceName((GetInstanceInfo()))
end

---@param self WeeklyStatsRunSnapshot
---@return number? stage
function RunSnapshot:GetStage()
    local info = C_ScenarioInfo.GetScenarioInfo()
    return info and Readable(info.currentStage)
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
            and GetDelveByMap(C_Map.GetBestMapForUnit(unit)) == record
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

--- The selected option of a node in the companion's configuration.
---@param configID number
---@param nodeID number?
---@return table? entryInfo
local function GetSelectedEntry(configID, nodeID)
    local node = nodeID and nodeID ~= 0 and C_Traits.GetNodeInfo(configID, nodeID)
    local entryID = node and node.activeEntry and node.activeEntry.entryID
    return entryID and C_Traits.GetEntryInfo(configID, entryID) or nil
end

---@param configID number
---@param companionID number
---@return number? role A value of `Enum.CompanionRoleType`.
local function GetCompanionRole(configID, companionID)
    local entry = GetSelectedEntry(configID, C_DelvesUI.GetRoleNodeForCompanion(companionID))
    if not (entry and entry.subTreeID) then
        return nil
    end

    for _, role in pairs(Enum.CompanionRoleType) do
        if C_DelvesUI.GetRoleSubtreeForCompanion(role, companionID) == entry.subTreeID then
            return role
        end
    end

    return nil
end

---@param configID number
---@param companionID number
---@param curioType number A value of `Enum.CurioType`.
---@return number? spellID
local function GetCurio(configID, companionID, curioType)
    local entry = GetSelectedEntry(configID, C_DelvesUI.GetCurioNodeForCompanion(curioType, companionID))
    local definition = entry and entry.definitionID and C_Traits.GetDefinitionInfo(entry.definitionID)
    return definition and Readable(definition.overriddenSpellID or definition.spellID) or nil
end

--- Current companion and its configuration.
---@param self WeeklyStatsRunSnapshot
---@return number? companion
---@return number? role A value of `Enum.CompanionRoleType`.
---@return number? combatCurio Spell ID.
---@return number? utilityCurio Spell ID.
function RunSnapshot:GetCompanion()
    local companionID = C_DelvesUI.GetCompanionInfoForActivePlayer()
    if not companionID or companionID == 0 then
        return nil
    end

    local treeID = C_DelvesUI.GetTraitTreeForCompanion(companionID)
    local configID = treeID and treeID ~= 0 and C_Traits.GetConfigIDByTreeID(treeID)
    if not configID then
        return companionID
    end

    return companionID,
        GetCompanionRole(configID, companionID),
        GetCurio(configID, companionID, Enum.CurioType.Combat),
        GetCurio(configID, companionID, Enum.CurioType.Utility)
end
--#endregion
