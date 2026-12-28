local addonName, AddonTbl = ...

---@type DelveCompanion
local DelveCompanion = AddonTbl.DelveCompanion

--- Table containing all addon runtime variables.
---@class (exact) Variables
---@field LootInfoFrame LootInfoFrame Loot Info frame. Can be shown from different places.
---@field WeeklyStatsFrame WeeklyStatsFrame Window with completed Delves.
---@field maxLevelReached boolean Whether player has reached max level of the current expansion.
---@field tomTomAvailable boolean Whether TomTom can be used for waypoints.
---@field mpeAvailable boolean Whether MapPinEnhanced can be used for waypoints (4.0 or newer).
---@field elvUIAvailable boolean Whether ElvUI addon is loaded.
---@field ellesmereUIAvailable boolean Whether EllesmereUI addon is loaded.
---@field isPTR boolean A flag used to check client version: Mainline or PTR.
local Variables = {
    LootInfoFrame = nil,
    WeeklyStatsFrame = nil,
    maxLevelReached = false,
    tomTomAvailable = false,
    mpeAvailable = false,
    elvUIAvailable = false,
    ellesmereUIAvailable = false,
    isPTR = (select(4, GetBuildInfo())) >= 120200
}
DelveCompanion.Variables = Variables
