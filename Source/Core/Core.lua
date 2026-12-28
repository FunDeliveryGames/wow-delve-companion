local addonName, AddonTbl = ...

--- Addon master-table containing references to all components.
---@class (exact) DelveCompanion
---@field Logger Logger
---@field Config Config
---@field Lockit Lockit
---@field Definitions Definitions
---@field Variables Variables
---@field DelvesData DelvesData
---@field ProgressTracker ProgressTracker
---@field AddonSettings DelveCompanionSettings
---@field EJExtension EJExtension
---@field InDelveWidget InDelveWidget
---@field Launcher Launcher
---@field LootInfo LootInfo
---@field MinimapIcon DelveCompanionMinimapIcon
---@field GossipExtension GossipExtension
---@field UISkin UISkin
---@field Expansions Expansions
---@field WaypointTracker DelveWaypointTracker
---@field PlayerChoiceExtension PlayerChoiceExtension
---@field TooltipExtension TooltipExtension
---@field WeeklyStats WeeklyStats
local DelveCompanion = {}
AddonTbl.DelveCompanion = DelveCompanion

--- Try to retrieve `uiMapID` of the parent map with `Enum.UIMapType.Continent` for the given [uiMapID](https://warcraft.wiki.gg/wiki/UiMapID).
---@param self DelveCompanion
---@param mapID number [uiMapID](https://warcraft.wiki.gg/wiki/UiMapID) for which the Continent is retrieved.
---@return number|nil # Retrieved `uiMapID` of the Continent, or `nil` otherwise.
function DelveCompanion:GetContinentMapIDForMap(mapID)
    if not mapID then
        return nil
    end

    local mapInfo = C_Map.GetMapInfo(mapID)
    while mapInfo and mapInfo.mapType ~= Enum.UIMapType.Continent do
        mapInfo = C_Map.GetMapInfo(mapInfo.parentMapID)
    end

    if mapInfo then
        return mapInfo.mapID
    end

    return nil
end

-- Helper function to get the highest Delve tier available.
---@param self DelveCompanion
function DelveCompanion:GetDelvesMaxTier()
    return #DelveCompanion.Config.DELVES_LOOT_INFO_DATA
end
