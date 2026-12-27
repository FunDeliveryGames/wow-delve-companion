---@diagnostic disable: undefined-global
local T, Harness = ...

local Case = T.Suite("WaypointTracker")

local ADDON = "TestAddon"
local CHANGED = "Test.WaypointChanged"
local MAP = 2248

local POI = { key = "mines", title = "Earthcrawl Mines", mapID = MAP, poiID = 7863, atlas = "delves-regular" }
local COORDINATES = { key = "lair", title = "Zekvir's Lair", mapID = MAP, x = 0.3274, y = 0.7687 }

--#region Fakes

--- Blizzard's map and navigation. `game.pois[poiID]` = position of a POI on the map.
local function FakeGame(h)
    local env = h.env
    local game = { pois = { [7863] = { x = 0.38, y = 0.74 } }, userWaypointAllowed = true }

    env.Enum.SuperTrackingMapPinType = { AreaPOI = 0, QuestOffer = 1 }
    env.C_AreaPoiInfo.GetAreaPOIInfo = function(_, poiID)
        return game.pois[poiID] and { areaPoiID = poiID, position = game.pois[poiID] } or nil
    end
    env.C_SuperTrack = {
        SetSuperTrackedMapPin = function(pinType, pinID)
            game.pin, game.trackingUserWaypoint = { pinType, pinID }, false
            h:FireEvent("SUPER_TRACKING_CHANGED")
        end,
        GetSuperTrackedMapPin = function()
            if game.pin then
                return game.pin[1], game.pin[2]
            end
        end,
        ClearSuperTrackedMapPin = function()
            game.pin = nil
            h:FireEvent("SUPER_TRACKING_CHANGED")
        end,
        SetSuperTrackedUserWaypoint = function(tracked)
            game.trackingUserWaypoint = tracked
            game.pin = nil
            h:FireEvent("SUPER_TRACKING_CHANGED")
        end,
        IsSuperTrackingUserWaypoint = function()
            return game.trackingUserWaypoint == true
        end
    }
    env.C_Map.CanSetUserWaypointOnMap = function()
        return game.userWaypointAllowed
    end
    env.C_Map.SetUserWaypoint = function(point)
        game.userWaypoint = point
    end
    env.C_Map.GetUserWaypoint = function()
        return game.userWaypoint
    end
    env.C_Map.ClearUserWaypoint = function()
        game.userWaypoint = nil
    end
    env.UiMapPoint = {
        CreateFromCoordinates = function(mapID, x, y)
            -- The game rounds coordinates.
            return { uiMapID = mapID, position = { x = x + 0.00001, y = y - 0.00001 } }
        end
    }
    return game
end

--- TomTom 4.5: returns the existing waypoint for the same place, has public callbacks.
local function FakeTomTom(h, options)
    local tomtom = { added = {}, active = {}, callbacks = {} }
    local function Key(waypoint)
        return table.concat({ waypoint[1], waypoint[2], waypoint[3], waypoint.title }, ":")
    end
    function tomtom:AddWaypoint(mapID, x, y, opts)
        local waypoint = { mapID, x, y, title = opts.title, opts = opts }
        self.added[#self.added + 1] = waypoint
        self.active[Key(waypoint)] = self.active[Key(waypoint)] or waypoint
        return self.active[Key(waypoint)]
    end
    function tomtom:IsValidWaypoint(waypoint)
        return self.active[Key(waypoint)] ~= nil
    end
    function tomtom:RemoveWaypoint(waypoint)
        self.active[Key(waypoint)] = nil
        for _, callback in pairs(self.callbacks) do
            callback("WaypointRemoved", waypoint)
        end
    end
    if not (options and options.noCallbacks) then
        tomtom.RegisterCallback = function(owner, event, fn)
            assert(event == "WaypointRemoved")
            tomtom.callbacks[owner] = fn
        end
    end
    h.env.TomTom = tomtom
    return tomtom
end

--- MapPinEnhanced 4: groups owned by addons, saved 0.5 s after a change.
local function FakeMPE(h)
    local mpe = { groups = {}, registered = {}, nextID = 1 }

    function mpe.Save(groupID)
        h.env.C_Timer.After(0.5, function()
            local pins = {}
            for _, pin in ipairs(mpe.groups[groupID].pins) do
                pins[#pins + 1] = { pinID = pin.pinID, title = pin.title }
            end
            h.env.MapPinEnhancedDB.groups[groupID] = { pins = pins, pinArchive = {} }
        end)
    end

    function mpe.Delete(groupID, pinID)
        for index, pin in ipairs(mpe.groups[groupID].pins) do
            if pin.pinID == pinID then
                table.remove(mpe.groups[groupID].pins, index)
                mpe.Save(groupID)
                return true
            end
        end
        return false
    end

    h.env.MapPinEnhancedDB = h.env.MapPinEnhancedDB or { groups = {} }
    h.env.MapPinEnhanced = {
        AddPin = function()
            error("the ungrouped list must not be used")
        end,
        RegisterGroup = function(info)
            mpe.registered[#mpe.registered + 1] = info
            local group = mpe.groups[info.groupID] or { pins = {} }
            mpe.groups[info.groupID] = group

            local proxy = {}
            function proxy:AddPin(data)
                if mpe.busy then
                    return nil
                end
                local pin = { pinID = "pin" .. mpe.nextID, title = data.title, data = data }
                mpe.nextID = mpe.nextID + 1
                group.pins[#group.pins + 1] = pin
                mpe.Save(info.groupID)
                return pin.pinID
            end
            function proxy:DeletePin(pinID)
                return mpe.Delete(info.groupID, pinID)
            end
            return proxy
        end
    }
    return mpe
end

--- Load the component into a blank addon table: it must not need Delve Companion.
local function Start(options)
    options = options or {}
    local h = options.h or Harness.New()
    local game = FakeGame(h)
    local tomtom = options.tomtom and FakeTomTom(h, options)
    local mpe = options.mpe and FakeMPE(h)

    local tracker = h:LoadWaypointTracker(ADDON, {})
    local state = { h = h, game = game, tomtom = tomtom, mpe = mpe, tracker = tracker, changes = 0, logs = {} }
    h.env.EventRegistry:RegisterCallback(CHANGED, function()
        state.changes = state.changes + 1
    end, state)

    tracker:Init({
        title = "Test Addon",
        icon = "interface/icons/test",
        provider = options.provider and tracker.Provider[options.provider],
        changeEvent = CHANGED,
        log = function(message)
            state.logs[#state.logs + 1] = message
        end
    })
    state.changes = 0
    return tracker, state
end
--#endregion

--#region Facade

Case("the component does not reference any addon", function()
    for _, file in ipairs(Harness.WAYPOINT_TRACKER_FILES) do
        local handle = assert(io.open(Harness.root .. "/" .. Harness.WAYPOINT_TRACKER_DIR .. "/" .. file, "r"))
        local source = handle:read("*a")
        handle:close()
        for _, name in ipairs({ "DelveCompanion", "BetterJourneys", "LegendaryArmory", "Lockit", "Logger" }) do
            T.Nil(source:find(name, 1, true), file .. " references " .. name)
        end
    end
end)

Case("provider ids match the values stored in the saves", function()
    local tracker = Start()
    T.Equals(tracker.Provider.SuperTrack, 1)
    T.Equals(tracker.Provider.TomTom, 2)
    T.Equals(tracker.Provider.MapPinEnhanced, 3)
end)

Case("an unavailable provider is replaced with SuperTrack", function()
    local tracker = Start({ provider = "TomTom" })
    T.False(tracker:IsAvailable(tracker.Provider.TomTom))
    T.False(tracker:IsAvailable(tracker.Provider.MapPinEnhanced))
    T.False(tracker:IsAvailable(99))
    T.Equals(tracker:GetProvider(), tracker.Provider.SuperTrack)
end)

Case("MapPinEnhanced without groups (v3) is unavailable", function()
    local tracker, state = Start()
    state.h.env.MapPinEnhanced = { AddPin = function() end }
    T.False(tracker:IsAvailable(tracker.Provider.MapPinEnhanced))
end)

Case("switching the provider keeps its waypoints and reports the change", function()
    local tracker, state = Start({ tomtom = true })
    tracker:Set(POI)
    state.changes = 0

    tracker:SetProvider(tracker.Provider.TomTom)
    T.Equals(state.changes, 1)
    T.False(tracker:IsActive(POI))
    tracker:SetProvider(tracker.Provider.TomTom)
    T.Equals(state.changes, 1, "same provider")

    -- Only the selected provider reports changes.
    state.h:FireEvent("SUPER_TRACKING_CHANGED")
    T.Equals(state.changes, 1)

    tracker:SetProvider(tracker.Provider.SuperTrack)
    T.True(tracker:IsActive(POI))
end)

Case("a waypoint has exactly one target", function()
    local tracker = Start()
    local invalid = {
        both = { key = 1, title = "A", mapID = MAP, poiID = 1, x = 0.5, y = 0.5 },
        none = { key = 1, title = "A", mapID = MAP },
        partial = { key = 1, title = "A", mapID = MAP, x = 0.5 },
        ["no map"] = { key = 1, title = "A", x = 0.5, y = 0.5 },
        ["no key"] = { title = "A", mapID = MAP, poiID = 1 },
        ["no title"] = { key = 1, mapID = MAP, poiID = 1 }
    }
    for name, data in pairs(invalid) do
        for _, method in ipairs({ "Set", "Clear", "IsActive", "Toggle" }) do
            T.False((pcall(tracker[method], tracker, data)), name .. ": " .. method)
        end
    end
end)

Case("a failing provider is logged and doesn't break the caller", function()
    local tracker, state = Start({ tomtom = true, provider = "TomTom" })
    state.tomtom.AddWaypoint = function()
        error("100% broken")
    end

    T.False(tracker:Set(POI))
    T.False(tracker:IsActive(POI))
    T.Equals(state.changes, 0)
    T.NotNil(state.logs[1]:find("100% broken", 1, true))
end)
--#endregion

--#region All providers

for _, provider in ipairs({ "SuperTrack", "TomTom", "MapPinEnhanced" }) do
    for kind, data in pairs({ POI = POI, coordinates = COORDINATES }) do
        Case(("%s: set and clear a waypoint to %s"):format(provider, kind), function()
            local tracker, state = Start({ provider = provider, tomtom = true, mpe = true })
            T.Equals(tracker:GetProvider(), tracker.Provider[provider])
            T.False(tracker:IsActive(data))

            T.True(tracker:Set(data))
            T.True(tracker:IsActive(data))
            T.True(state.changes > 0, "Set is reported")
            state.h:Advance(10)
            T.True(tracker:IsActive(data), "still active later")

            state.changes = 0
            tracker:Toggle(data)
            T.False(tracker:IsActive(data))
            T.True(state.changes > 0, "Clear is reported")
            state.h:Advance(10)
            T.False(tracker:IsActive(data), "still cleared later")

            tracker:Toggle(data)
            T.True(tracker:IsActive(data))
        end)
    end
end

for _, provider in ipairs({ "TomTom", "MapPinEnhanced" }) do
    Case(provider .. ": a POI missing from the map can't be set", function()
        local tracker, state = Start({ provider = provider, tomtom = true, mpe = true })
        state.game.pois = {}

        T.False(tracker:Set(POI))
        T.False(tracker:IsActive(POI))
        T.Equals(state.changes, 0)
        T.Nil(state.logs[1]:find("failed", 1, true), "not an error")

        state.game.pois = { [POI.poiID] = {} } -- POI info without a position.
        T.False(tracker:Set(POI))
    end)
end
--#endregion

--#region SuperTrack

Case("SuperTrack: each kind of target uses its own pin", function()
    local tracker, state = Start()
    tracker:Set(POI)
    T.ListEquals(state.game.pin, { 0, POI.poiID })
    T.Nil(state.game.userWaypoint)

    tracker:Set(COORDINATES)
    T.Equals(state.game.userWaypoint.uiMapID, MAP)
    T.True(state.game.trackingUserWaypoint)
    T.False(tracker:IsActive(POI))

    tracker:Clear(COORDINATES)
    T.Nil(state.game.userWaypoint)
    T.False(state.game.trackingUserWaypoint)
end)

Case("SuperTrack: a POI is never replaced with coordinates", function()
    local tracker, state = Start()
    state.game.pois = {}
    T.True(tracker:Set(POI))
    T.ListEquals(state.game.pin, { 0, POI.poiID })
    T.Nil(state.game.userWaypoint)
end)

Case("SuperTrack: a map without user waypoints can't be used", function()
    local tracker, state = Start()
    state.game.userWaypointAllowed = false
    T.False(tracker:Set(COORDINATES))
    T.Nil(state.game.userWaypoint)
end)

Case("SuperTrack: pins of others are never cleared", function()
    local tracker, state = Start()
    local other = { 0, 1234 }
    state.game.pin = other
    tracker:Clear(POI)
    T.Equals(state.game.pin, other)

    state.game.pin = { 1, POI.poiID } -- Same id, another type.
    T.False(tracker:IsActive(POI))

    local playerPin = { uiMapID = MAP, position = { x = 0.1, y = 0.1 } }
    state.game.userWaypoint, state.game.trackingUserWaypoint = playerPin, true
    tracker:Clear(COORDINATES)
    T.Equals(state.game.userWaypoint, playerPin)
end)

Case("SuperTrack: changes made by the player are reported", function()
    local tracker, state = Start()
    tracker:Set(POI)
    state.changes = 0
    state.h.env.C_SuperTrack.ClearSuperTrackedMapPin()
    T.Equals(state.changes, 1)
    T.False(tracker:IsActive(POI))
end)
--#endregion

--#region TomTom

Case("TomTom: waypoint options", function()
    local tracker, state = Start({ tomtom = true, provider = "TomTom" })
    tracker:Set(POI)
    tracker:Set(COORDINATES)

    local poi, coordinates = state.tomtom.added[1], state.tomtom.added[2]
    T.ListEquals({ poi[1], poi[2], poi[3] }, { MAP, 0.38, 0.74 })
    T.ListEquals({ coordinates[1], coordinates[2], coordinates[3] }, { MAP, COORDINATES.x, COORDINATES.y })
    T.Equals(poi.opts.title, POI.title)
    T.Equals(poi.opts.from, "Test Addon")
    T.False(poi.opts.persistent)
    T.Equals(poi.opts.cleardistance, 10)
    T.Nil(poi.opts.callbacks, "TomTom's own callbacks have the needed guards")
end)

Case("TomTom: only the removal of own waypoints is reported", function()
    local tracker, state = Start({ tomtom = true, provider = "TomTom" })
    local foreign = state.tomtom:AddWaypoint(MAP, 0.1, 0.1, { title = "Other" })
    tracker:Set(POI)
    state.changes = 0

    state.tomtom:RemoveWaypoint(foreign)
    T.Equals(state.changes, 0)
    state.tomtom:RemoveWaypoint(state.tomtom.added[2])
    T.Equals(state.changes, 1)
    T.False(tracker:IsActive(POI))
end)

Case("TomTom: works without callbacks", function()
    local tracker, state = Start({ tomtom = true, noCallbacks = true, provider = "TomTom" })
    tracker:Set(POI)
    state.tomtom:RemoveWaypoint(state.tomtom.added[1])
    T.False(tracker:IsActive(POI))
    T.Equals(#state.logs, 0)
end)
--#endregion

--#region MapPinEnhanced

Case("MapPinEnhanced: pins go to the addon's group", function()
    local tracker, state = Start({ mpe = true, provider = "MapPinEnhanced" })
    T.Equals(#state.mpe.registered, 0, "no group until it's needed")
    tracker:Set(POI)

    local info = state.mpe.registered[1]
    T.Equals(info.groupID, ADDON)
    T.Equals(info.source, ADDON)
    T.Equals(info.name, "Test Addon")
    T.Equals(info.icon, "interface/icons/test")

    local data = state.mpe.groups[ADDON].pins[1].data
    T.ListEquals({ data.mapID, data.x, data.y }, { MAP, 0.38, 0.74 })
    T.Equals(data.texture, POI.atlas)
    T.True(data.usesAtlas)
    T.True(data.setTracked)
end)

Case("MapPinEnhanced: setting twice doesn't add a duplicate", function()
    local tracker, state = Start({ mpe = true, provider = "MapPinEnhanced" })
    T.True(tracker:Set(POI))
    T.True(tracker:Set(POI))
    state.h:Advance(10)
    T.True(tracker:Set(POI))
    T.Equals(#state.mpe.groups[ADDON].pins, 1)
end)

Case("MapPinEnhanced: a saved pin is found and cleared after a reload", function()
    local tracker, state = Start({ mpe = true, provider = "MapPinEnhanced" })
    tracker:Set(POI)
    state.h:Advance(10)

    local reloaded = state.h:LoadWaypointTracker(ADDON, {})
    reloaded:Init({ title = "Test Addon", provider = reloaded.Provider.MapPinEnhanced })
    T.True(reloaded:IsActive(POI))
    T.False(reloaded:IsActive(COORDINATES))
    reloaded:Clear(POI)
    T.False(reloaded:IsActive(POI))
    T.Equals(#state.mpe.groups[ADDON].pins, 0)
end)

Case("MapPinEnhanced: a removed pin is reported once it's saved", function()
    local tracker, state = Start({ mpe = true, provider = "MapPinEnhanced" })
    tracker:Set(POI)
    state.h:Advance(10)
    state.changes = 0

    state.mpe.Delete(ADDON, "pin1")
    state.h:FireEvent("SUPER_TRACKING_CHANGED")
    state.h:FireEvent("SUPER_TRACKING_CHANGED")
    T.Equals(state.changes, 0)
    state.h:Advance(3)
    T.Equals(state.changes, 1)
    T.False(tracker:IsActive(POI))
end)

Case("MapPinEnhanced: pins of a hidden group count, cleared and foreign ones don't", function()
    local tracker, state = Start({ mpe = true, provider = "MapPinEnhanced" })
    local groups = state.h.env.MapPinEnhancedDB.groups

    groups.Other = { pins = { { pinID = "a", title = POI.title } } }
    state.h.env.MapPinEnhancedDB.storedPins = { { title = POI.title, texture = POI.atlas } } -- Left by v3.
    T.False(tracker:IsActive(POI))

    groups[ADDON] = { pins = {}, pinArchive = { b = { state = "cleared", data = { title = POI.title } } } }
    T.False(tracker:IsActive(POI))
    groups[ADDON].pinArchive.b.state = "hidden"
    T.True(tracker:IsActive(POI))
end)

Case("MapPinEnhanced: a rejected pin isn't active", function()
    local tracker, state = Start({ mpe = true, provider = "MapPinEnhanced" })
    state.mpe.busy = true
    T.False(tracker:Set(POI))
    T.False(tracker:IsActive(POI))
end)

Case("MapPinEnhanced: works without any saved data", function()
    local tracker, state = Start({ mpe = true, provider = "MapPinEnhanced" })
    state.h.env.MapPinEnhancedDB = nil
    T.False(tracker:IsActive(POI))
    T.Equals(#state.logs, 0)
end)
--#endregion

--#region Delve Companion

local TOC_ICON = "interface/icons/toc_icon"

--- Start Delve Companion's waypoints.
local function StartAddon()
    local h = Harness.New()
    local addon = h:LoadAddon()
    local game = FakeGame(h)
    local tomtom = FakeTomTom(h)
    local mpe = FakeMPE(h)
    h.env.C_AddOns = {
        GetAddOnMetadata = function(_, field)
            return field == "IconTexture" and TOC_ICON or nil
        end
    }
    addon.Variables.tomTomAvailable = true
    h:LoadSettings()
    h:LoadFile("Source/Utility/WaypointTracker.lua", "DelveCompanion", h.addonTable)
    addon.WaypointTracker:Init()

    local record = {
        id = 2348,
        delveName = "Zekvir's Lair",
        parentMapID = MAP,
        poiID = 7875,
        isBountiful = false,
        config = { coordinates = { x = 32.74, y = 76.87 } }
    }
    return addon, record, game, tomtom, mpe
end

Case("Delve Companion: a Delve on the map gets a waypoint to its POI", function()
    local addon, record, game = StartAddon()
    game.pois[record.poiID] = { x = 0.3, y = 0.7 }
    addon.WaypointTracker:Toggle(record)
    T.ListEquals(game.pin, { 0, record.poiID })
    T.True(addon.WaypointTracker:IsActive(record))
    addon.WaypointTracker:Toggle(record)
    T.Nil(game.pin)
end)

Case("Delve Companion: a Nemesis Delve without a POI gets a waypoint to its coordinates", function()
    local addon, record, game = StartAddon()
    addon.WaypointTracker:Toggle(record)
    T.Nil(game.pin)
    T.True(math.abs(game.userWaypoint.position.x - 0.3274) < 0.001)
    T.True(addon.WaypointTracker:IsActive(record))
end)

Case("Delve Companion: a Delve with neither doesn't raise an error", function()
    local addon, record, game = StartAddon()
    record.config = {}
    addon.WaypointTracker:Toggle(record)
    T.ListEquals(game.pin, { 0, record.poiID })

    addon.AddonSettings:Set("trackingType", addon.Definitions.WaypointTrackingType.TomTom)
    addon.WaypointTracker:Toggle(record)
    T.False(addon.WaypointTracker:IsActive(record))
end)

Case("Delve Companion: the setting switches the provider", function()
    local addon, record, _, tomtom = StartAddon()
    addon.AddonSettings:Set("trackingType", addon.Definitions.WaypointTrackingType.TomTom)
    addon.WaypointTracker:Toggle(record)
    T.Equals(#tomtom.added, 1)
    T.Equals(tomtom.added[1].opts.from, "Delve Companion")
    T.True(addon.WaypointTracker:IsActive(record))
end)

Case("Delve Companion: the MapPinEnhanced group has the icon from the TOC", function()
    local addon, record, _, _, mpe = StartAddon()
    addon.AddonSettings:Set("trackingType", addon.Definitions.WaypointTrackingType.MapPinEnhanced)
    addon.WaypointTracker:Toggle(record)
    T.Equals(mpe.registered[1].icon, TOC_ICON)
end)
--#endregion
