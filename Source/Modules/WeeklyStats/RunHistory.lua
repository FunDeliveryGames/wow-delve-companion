local _, AddonTbl = ...

---@type DelveCompanion
local DelveCompanion = AddonTbl.DelveCompanion

local LRT = LibStub("LibResetTracker-1.0")

--#region Constants

---@type string
local RUNS_SAVE_KEY = "delveRuns"

---@type number Weeks are compared with this tolerance: daylight saving time shifts the reset by an hour.
local WEEK_TOLERANCE_SEC = 2 * 86400
--#endregion

--- Which runs to return. All conditions must match.
---@class (exact) DelveRunsFilter
---@field character string? Key of the character. The current one by default.
---@field allCharacters boolean? Runs of all characters. `character` is ignored.
---@field week number? Start of the week, e.g. `GetCurrentWeek()`. Any week by default.
---@field expansion number? LE_EXPANSION the Delve belongs to. Any expansion by default.

---@class (exact) DelveRunsSummary
---@field runs number
---@field duration number Total seconds.
---@field deaths number
---@field highestTier number `0` if unknown.

---@class (exact) DelveRunsCharacterInfo
---@field key string Use it in [DelveRunsFilter](lua://DelveRunsFilter).
---@field name string
---@field realm string
---@field class string

--- Runs completed on the same day.
---@class (exact) DelveRunsDate
---@field key string Compare it with `GetDateKey(time)`.
---@field time number Server time of the newest run.
---@field runs DelveRun[] From the newest to the oldest.

--- Completed Delves of all characters. The only code that uses their save. Returned runs are read-only.
---@class WeeklyStatsRunHistory
local RunHistory = {}
DelveCompanion.WeeklyStats.History = RunHistory

---@return string? key Key of the current character.
local function GetCurrentCharacterKey()
    return UnitGUID("player")
end

---@param run DelveRun
---@param filter DelveRunsFilter
---@return boolean
local function IsMatching(run, filter)
    if filter.week and not (run.week and math.abs(run.week - filter.week) < WEEK_TOLERANCE_SEC) then
        return false
    end

    if filter.expansion then
        local record = DelveCompanion.DelvesData:Get(run.mapID)
        return record ~= nil and record.expansion == filter.expansion
    end

    return true
end

--- Save a completed run of the current character.
---@param self WeeklyStatsRunHistory
---@param run DelveRun
---@return string? character Key of the character. `nil` if the run can't be saved.
function RunHistory:Add(run)
    local key = GetCurrentCharacterKey()
    if not key then
        return nil
    end

    local save = DelveCompanion.AddonSettings:Get(RUNS_SAVE_KEY)
    local character = save.characters[key]
    if not character then
        character = { runs = {} }
        save.characters[key] = character
    end

    -- Updated every time: characters can be renamed.
    character.name = UnitName("player")
    character.realm = GetRealmName()
    character.class = UnitClassBase("player")
    table.insert(character.runs, run)

    DelveCompanion.AddonSettings:Set(RUNS_SAVE_KEY, save)
    return key
end

--- Start of the current week. `nil` if it's unavailable.
---@param self WeeklyStatsRunHistory
---@return number?
function RunHistory:GetCurrentWeek()
    return LRT:GetPeriodStart(LRT.Period.Weekly)
end

--- The current character. Doesn't depend on the save, so it's available without any runs.
---@param self WeeklyStatsRunHistory
---@return DelveRunsCharacterInfo
function RunHistory:GetCurrentCharacter()
    -- Some of these functions return more values, which must not be passed on.
    local name = UnitName("player")
    local class = UnitClassBase("player")

    return {
        key = GetCurrentCharacterKey(),
        name = name,
        realm = GetRealmName(),
        class = class
    }
end

--- Characters that have completed any Delve, by name.
---@param self WeeklyStatsRunHistory
---@return DelveRunsCharacterInfo[]
function RunHistory:GetCharacters()
    local list = {}
    for key, character in pairs(DelveCompanion.AddonSettings:Get(RUNS_SAVE_KEY).characters) do
        list[#list + 1] = {
            key = key,
            name = character.name,
            realm = character.realm,
            class = character.class
        }
    end

    table.sort(list, function(a, b)
        if a.name ~= b.name then
            return a.name < b.name
        end
        return a.key < b.key
    end)
    return list
end

--- Runs matching the filter, from the oldest to the newest. Without a filter: all runs of the current character.
---@param self WeeklyStatsRunHistory
---@param filter DelveRunsFilter?
---@return DelveRun[]
function RunHistory:GetRuns(filter)
    filter = filter or {}

    local characters = DelveCompanion.AddonSettings:Get(RUNS_SAVE_KEY).characters
    if not filter.allCharacters then
        local key = filter.character or GetCurrentCharacterKey()
        characters = { key and characters[key] }
    end

    local list = {}
    for _, character in pairs(characters) do
        for _, run in ipairs(character.runs) do
            if IsMatching(run, filter) then
                list[#list + 1] = run
            end
        end
    end

    if filter.allCharacters then
        table.sort(list, function(a, b)
            return a.finishedAt < b.finishedAt
        end)
    end
    return list
end

--- Calendar day in the local time zone. Different times of one day have the same key.
---@param self WeeklyStatsRunHistory
---@param time number Server time.
---@return string
function RunHistory:GetDateKey(time)
    return date("%Y%m%d", time) --[[@as string]]
end

--- Runs matching the filter, grouped by the day of the completion. From the newest to the oldest.
---@param self WeeklyStatsRunHistory
---@param filter DelveRunsFilter?
---@return DelveRunsDate[]
function RunHistory:GetRunsByDate(filter)
    local runs = self:GetRuns(filter)

    local list = {}
    for index = #runs, 1, -1 do
        local run = runs[index]
        local key = self:GetDateKey(run.finishedAt)
        local last = list[#list]
        if not last or last.key ~= key then
            last = { key = key, time = run.finishedAt, runs = {} }
            list[#list + 1] = last
        end
        table.insert(last.runs, run)
    end
    return list
end

---@param self WeeklyStatsRunHistory
---@param filter DelveRunsFilter?
---@return DelveRunsSummary
function RunHistory:GetSummary(filter)
    local summary = { runs = 0, duration = 0, deaths = 0, highestTier = 0 }

    for _, run in ipairs(self:GetRuns(filter)) do
        summary.runs = summary.runs + 1
        summary.duration = summary.duration + run.duration
        summary.deaths = summary.deaths + run.deaths
        summary.highestTier = math.max(summary.highestTier, run.tier or 0)
    end

    return summary
end
