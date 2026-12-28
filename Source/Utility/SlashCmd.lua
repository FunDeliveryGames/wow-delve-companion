local addonName, AddonTbl = ...

---@type DelveCompanion
local DelveCompanion = AddonTbl.DelveCompanion

---@type Logger
local Logger = DelveCompanion.Logger
---@type Config
local Config = DelveCompanion.Config
---@type Lockit
local Lockit = DelveCompanion.Lockit

--#region Constants

---@type string Subcommand: `/delvecomp history` opens or closes the window with completed Delves.
local HISTORY_COMMAND = "history"

---@type string Debug subcommand: `/delvecomp data` prints Delves data, `/delvecomp data reset` simulates a daily reset.
local DEBUG_DATA_COMMAND = "data"
---@type string
local DEBUG_DATA_RESET_ARG = "reset"

---@type string Debug subcommand: `/delvecomp runs` prints this week's runs and the state of the current Delve, `/delvecomp runs all` prints runs of all characters.
local DEBUG_RUNS_COMMAND = "runs"
---@type string
local DEBUG_RUNS_ALL_ARG = "all"
--#endregion

--- Name of an enum value, for debug output.
---@param enum table<string, number>
---@param value number
---@return string
local function GetEnumName(enum, value)
    for name, enumValue in pairs(enum) do
        if enumValue == value then
            return name
        end
    end

    return tostring(value)
end

--- Debug output of DelvesData. Not localized on purpose.
---@param arg string?
local function HandleDataCommand(arg)
    local DelvesData = DelveCompanion.DelvesData

    if arg == DEBUG_DATA_RESET_ARG then
        print("[DelveCompanion] Simulating a daily reset: refreshes in 5 and 60 seconds.")
        DelvesData:HandleReset("Daily")
        return
    end

    local lastUpdate = DelvesData:GetLastUpdate()
    print(string.format("[DelveCompanion] Delves data. Last full refresh: %s",
        lastUpdate and string.format("%.0f s ago", GetTime() - lastUpdate) or "never"))

    local kinds = DelveCompanion.Definitions.DelveKind
    local statuses = DelveCompanion.Definitions.DelveStoryStatus
    for record in DelvesData:IterateAll() do
        print(string.format("  [%d] %s (%d) | %s | bountiful: %s | poi: %s | story: %s (%s)",
            record.expansion, record.delveName, record.id,
            GetEnumName(kinds, record.kind),
            tostring(record.isBountiful), tostring(record.poiID),
            GetEnumName(statuses, record.storyStatus), tostring(record.storyVariant)))
    end
end

---@param run DelveRun|ActiveDelveRun
---@return string
local function FormatRun(run)
    local record = DelveCompanion.DelvesData:Get(run.mapID)
    local labyrinth = run.labyrinth and string.format(" | chambers: %d | final boss killed: %s",
        run.labyrinth.chambers, tostring(run.labyrinth.isBossKilled == true)) or ""
    return string.format("%s (%d) | tier: %s | story: %s | bountiful: %s | started: %s | deaths: %d | players: %d%s%s",
        record and record.delveName or "?", run.mapID, tostring(run.tier or run.tierText), tostring(run.story),
        tostring(run.bountiful == true), date("%a %d.%m %H:%M:%S", run.startedAt), run.deaths, run.players,
        labyrinth, run.joinedLate and " | joined late" or "")
end

---@param run DelveRun
---@return string
local function FormatCompletedRun(run)
    return string.format("%s | finished: %s | duration: %d s | players at the end: %d | spec: %s (%s) | companion: %s, role %s, curios %s / %s",
        FormatRun(run), date("%a %d.%m %H:%M:%S", run.finishedAt), run.duration, run.playersAtEnd,
        tostring(run.spec), tostring(run.role), tostring(run.companion),
        run.companionRole and GetEnumName(Enum.CompanionRoleType, run.companionRole) or "nil",
        tostring(run.combatCurio), tostring(run.utilityCurio))
end

--- Each step of reading the companion's configuration, to see which one returns nothing.
local function PrintCompanionConfig()
    local treeID = C_DelvesUI.GetTraitTreeForCompanion()
    local configID = treeID and C_Traits.GetConfigIDByTreeID(treeID)
    print(string.format("  Companion config: tree %s | config: %s", tostring(treeID),
        tostring(configID)))
    if not configID then
        return
    end

    for name, role in pairs(Enum.CompanionRoleType) do
        local subTreeID = C_DelvesUI.GetRoleSubtreeForCompanion(role)
        local subTree = subTreeID and C_Traits.GetSubTreeInfo(configID, subTreeID)
        print(string.format("    Role %s: subtree %s | active: %s", name, tostring(subTreeID),
            tostring(subTree and subTree.isActive)))
    end

    local nodes = {
        { name = "Role", id = C_DelvesUI.GetRoleNodeForCompanion() },
        { name = "Combat curio", id = C_DelvesUI.GetCurioNodeForCompanion(Enum.CurioType.Combat) },
        { name = "Utility curio", id = C_DelvesUI.GetCurioNodeForCompanion(Enum.CurioType.Utility) }
    }
    for _, node in ipairs(nodes) do
        local info = node.id and C_Traits.GetNodeInfo(configID, node.id)
        local entryID = info and info.activeEntry and info.activeEntry.entryID
        local entry = entryID and C_Traits.GetEntryInfo(configID, entryID)
        print(string.format("    %s: node %s (found: %s) | visible: %s | rank: %s | committed: %s | entry: %s | definition: %s",
            node.name, tostring(node.id), tostring(info and info.ID), tostring(info and info.isVisible),
            tostring(info and info.activeRank),
            info and info.entryIDsWithCommittedRanks and table.concat(info.entryIDsWithCommittedRanks, ", ") or "nil",
            tostring(entryID), tostring(entry and entry.definitionID)))
    end
end

--- What the game reports about the current Delve.
local function PrintDelveState()
    local Snapshot = DelveCompanion.WeeklyStats.Snapshot
    local tracker = DelveCompanion.ProgressTracker
    local scenario = C_ScenarioInfo.GetScenarioInfo()
    local step = C_ScenarioInfo.GetScenarioStepInfo()
    local delve = tracker.isDelveInProgress and Snapshot:GetDelve() or nil
    local activeTier = C_DelvesUI.GetActiveDelveTier()

    print(string.format("  In Delve: %s | IsDelveComplete: %s | IsDelveInProgress: %s | HasActiveDelve: %s",
        tostring(tracker.isDelveInProgress), tostring(C_PartyInfo.IsDelveComplete()),
        tostring(C_PartyInfo.IsDelveInProgress()), tostring(C_DelvesUI.HasActiveDelve())))
    print(string.format("  Map: %s | Delve: %s | instanceServerID: %s",
        tostring(C_Map.GetBestMapForUnit("player")), delve and delve.delveName or "nil",
        tostring(Snapshot:GetServerID())))
    if scenario then
        print(string.format("  Scenario: %s | stage: %s/%s | step: %s (%s)",
            tostring(scenario.scenarioID), tostring(scenario.currentStage), tostring(scenario.numStages),
            tostring(step and step.stepID), tostring(step and step.title)))
    end
    if delve then
        local tier, tierText = Snapshot:GetTier()
        print(string.format("  GetActiveDelveTier: %s | tier: %s | tier text: %s | players: %d",
            tostring(activeTier and activeTier.tier), tostring(tier), tostring(tierText), Snapshot:GetPlayers(delve)))
    end

    local companion, role, combatCurio, utilityCurio = Snapshot:GetCompanion()
    print(string.format("  Companion: %s | role: %s | curios: %s / %s", tostring(companion),
        role and GetEnumName(Enum.CompanionRoleType, role) or "nil", tostring(combatCurio), tostring(utilityCurio)))
    if companion then
        PrintCompanionConfig()
    end
end

--- Debug output of WeeklyStats. Not localized on purpose.
---@param arg string?
local function HandleRunsCommand(arg)
    local WeeklyStats = DelveCompanion.WeeklyStats
    local History = WeeklyStats.History

    if arg == DEBUG_RUNS_ALL_ARG then
        print("[DelveCompanion] Completed Delves of all characters.")
        for _, character in ipairs(History:GetCharacters()) do
            local filter = { character = character.key }
            local summary = History:GetSummary(filter)
            print(string.format("%s-%s: %d runs, %d s, %d deaths, highest tier: %d", character.name, character.realm,
                summary.runs, summary.duration, summary.deaths, summary.highestTier))
            for _, run in ipairs(History:GetRuns(filter)) do
                print("  " .. FormatCompletedRun(run))
            end
        end
        return
    end

    print("[DelveCompanion] Completed Delves this week.")
    for _, run in ipairs(History:GetRuns({ week = History:GetCurrentWeek() })) do
        print("  " .. FormatCompletedRun(run))
    end

    local activeRun = WeeklyStats:GetActiveRun()
    print("In progress:")
    if activeRun then
        print(string.format("  %s | duration: %d s | paused: %s", FormatRun(activeRun),
            WeeklyStats:GetDuration(activeRun, GetServerTime()), tostring(WeeklyStats.runningSince == nil)))
    end
    PrintDelveState()
end

SLASH_DELVECOMPANION_SHOWDELVES1 = "/delvecompanion"
SLASH_DELVECOMPANION_SHOWDELVES2 = "/delvecomp"
SLASH_DELVECOMPANION_SHOWDELVES3 = "/delves"
SlashCmdList["DELVECOMPANION_SHOWDELVES"] = function(msg)
    local command, arg = strsplit(" ", strlower(strtrim(msg or "")), 2)
    if command == HISTORY_COMMAND then
        local frame = DelveCompanion:GetWeeklyStatsFrame()
        frame:SetShown(not frame:IsShown())
        return
    elseif command == DEBUG_DATA_COMMAND then
        HandleDataCommand(arg)
        return
    elseif command == DEBUG_RUNS_COMMAND then
        HandleRunsCommand(arg)
        return
    end

    DelveCompanion_CompartmentOnClick(addonName, DelveCompanion.Definitions.ButtonAlias.leftClick)
end
