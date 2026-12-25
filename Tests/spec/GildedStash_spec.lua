---@diagnostic disable: undefined-global
local T, Harness = ...

local Case = T.Suite("GildedStash")

local WEEK = Harness.WEEK

local ZONE, CONTINENT, OTHER_ZONE = 2437, 2537, 2248

--- Load the addon and the frame file with a player standing in a Midnight zone.
---@param save table? Saved stash.
local function Start(save)
    local h = Harness.New()
    local world = h.world

    world.maps = {
        [ZONE] = { name = "Zul'Aman", parentMapID = CONTINENT, mapType = 3 },
        [CONTINENT] = { name = "Quel'Thalas", parentMapID = 0, mapType = 2 },
        [OTHER_ZONE] = { name = "Isle of Dorn", parentMapID = 2274, mapType = 3 },
        [2274] = { name = "Khaz Algar", parentMapID = 0, mapType = 2 }
    }
    world.playerMap = ZONE

    local addon = h:LoadAddon()
    h.env.C_DelvesUI = {
        GetDelvesFactionForSeason = function()
            return 1
        end
    }
    h.env.C_MajorFactions = {
        GetMajorFactionData = function()
            return h.factionData
        end
    }
    h.factionData = { renownLevel = 10 }
    h.env.DelveCompanionCharacterData = { gildedStash = save or {} }
    h:LoadSettings()
    h:LoadFile("Source/Modules/EJExtension/DelveEncounter/GildedStash/GildedStashFrame.lua", "DelveCompanion",
        h.addonTable)

    addon.Config.GILDED_STASH_UI_WIDGET_IDS = { 1, 2, 3 }

    --- Set the tooltip of one of the stash widgets (the 1st by default).
    function h:SetStash(text, widgetID)
        world.spellWidgets[widgetID or 1] = text
    end

    function h:Saved()
        return self.env.DelveCompanionCharacterData.gildedStash
    end

    function h:ExitDelve()
        self.env.EventRegistry:TriggerEvent(addon.Definitions.Events.PROGRESS_TRACKER.DELVE_EXITED)
    end

    return h
end

local function Region()
    local region = { shown = true }
    function region:SetShown(shown)
        self.shown = shown
    end
    function region:SetDesaturated(desaturated)
        self.desaturated = desaturated
    end
    return region
end

--- Show a fake frame: runs the mixin's OnLoad and OnShow.
local function ShowFrame(h)
    local frame = { ErrorLabel = Region(), Widget = Region() }
    for _, key in ipairs({ "Icon", "FadeBg", "CheckMark", "RedX", "Lock" }) do
        frame.Widget[key] = Region()
    end
    function frame.ErrorLabel:SetText() end
    function frame.Widget:HookScript() end
    function frame:IsVisible()
        return true
    end

    h.env.Spell = {
        CreateFromSpellID = function()
            return { ContinueOnSpellLoad = function() end }
        end
    }

    local mixin = h.env.DelveCompanion_DelveEncounterGildedStashFrameMixin
    mixin.OnLoad(frame)
    mixin.OnShow(frame)
    return frame
end

--- Assert which elements are shown.
local function AssertView(frame, expected)
    local actual = { Error = frame.ErrorLabel.shown or nil, Widget = frame.Widget.shown or nil }
    if frame.Widget.shown then
        for _, key in ipairs({ "FadeBg", "CheckMark", "RedX", "Lock" }) do
            actual[key] = frame.Widget[key].shown or nil
        end
    end
    T.KeysEqual(actual, expected)
end

--#region Reading

Case("saves the progress upon leaving a Delve, without the frame", function()
    local h = Start()
    h:SetStash("Stashes looted: 1/4")
    h:ExitDelve()

    T.Equals(h:Saved().collected, 1)
    T.Equals(h:Saved().max, 4)
    T.Equals(h:Saved().tooltip, "Stashes looted: 1/4")
    T.Equals(h:Saved().updatedAt, h:ServerTime())
end)

Case("clears the progress if it is unavailable upon leaving a Delve", function()
    local h = Start()
    h:SetStash("1/4")
    h:ExitDelve()

    h.world.playerMap = OTHER_ZONE
    h:ExitDelve()
    T.Nil(h:Saved().updatedAt)
end)

Case("parses colored, spaced and multi-digit fractions", function()
    local h = Start()
    for text, expected in pairs({
        ["|cffffd1003/4|r"] = { 3, 4 },
        ["Looted 10 / 12 this week"] = { 10, 12 },
        ["|cnNORMAL_FONT_COLOR:0/4|r"] = { 0, 4 }
    }) do
        h:SetStash(text)
        h:ExitDelve()
        T.ListEquals({ h:Saved().collected, h:Saved().max }, expected, text)
    end
end)

Case("treats unparsable and secret tooltips as unavailable", function()
    local h = Start()
    h:SetStash("No fraction")
    h:ExitDelve()
    T.Nil(h:Saved().updatedAt)

    h:SetStash("2/4")
    h.world.secretValues["2/4"] = true
    h:ExitDelve()
    T.Nil(h:Saved().updatedAt)
end)

Case("tries all widgets until one has usable data", function()
    local h = Start()
    h:SetStash("2/4", 3)
    h:ExitDelve()
    T.Equals(h:Saved().collected, 2, "only the last widget has data")

    h:SetStash("No fraction", 1)
    h:SetStash("3/4", 2)
    h:ExitDelve()
    T.Equals(h:Saved().collected, 3, "unusable widgets are skipped")
end)

Case("re-reads on login, but keeps the save if that fails", function()
    local h = Start({ updatedAt = Harness.BASE_EPOCH + 12 * 3600, collected = 1, max = 4, tooltip = "1/4" })
    h:FireEvent("PLAYER_ENTERING_WORLD", true, false)
    h:Advance(3)
    T.Equals(h:Saved().collected, 1)

    h:SetStash("2/4")
    h:FireEvent("PLAYER_ENTERING_WORLD", false, false)
    h:Advance(3)
    T.Equals(h:Saved().collected, 1, "loading screen with valid data")

    h:FireEvent("PLAYER_ENTERING_WORLD", true, false)
    h:Advance(3)
    T.Equals(h:Saved().collected, 2, "login")
end)
--#endregion

--#region Weekly reset

Case("weekly reset re-reads the progress and updates the visible frame", function()
    local h = Start()
    h:FireEvent("PLAYER_ENTERING_WORLD", true, false)
    h:SetStash("4/4")
    local frame = ShowFrame(h)
    AssertView(frame, { "Widget", "CheckMark" })

    -- The server still reports the old value shortly after the reset.
    h:Advance(h.env.C_DateAndTime.GetSecondsUntilWeeklyReset() + 10)
    h:SetStash("0/4")
    h:Advance(60)
    T.Equals(h:Saved().collected, 0)
    AssertView(frame, { "Widget", "FadeBg", "RedX" })
end)

Case("weekly reset outside the zones shows the error", function()
    local h = Start()
    h:FireEvent("PLAYER_ENTERING_WORLD", true, false)
    h:SetStash("4/4")
    local frame = ShowFrame(h)

    h.world.playerMap = OTHER_ZONE
    h:Advance(h.env.C_DateAndTime.GetSecondsUntilWeeklyReset() + 120)
    T.Nil(h:Saved().updatedAt)
    AssertView(frame, { "Error" })
end)

Case("a save from the previous week is not used", function()
    local h = Start({ updatedAt = Harness.BASE_EPOCH - WEEK, collected = 4, max = 4, tooltip = "4/4" })
    AssertView(ShowFrame(h), { "Error" })
end)
--#endregion

--#region View

Case("shows the saved progress outside the zones and doesn't re-read valid data", function()
    local h = Start()
    h:SetStash("1/4")
    h:ExitDelve()

    h:SetStash("2/4")
    AssertView(ShowFrame(h), { "Widget", "FadeBg", "RedX" })
    T.Equals(h:Saved().collected, 1)

    h.world.playerMap = OTHER_ZONE
    AssertView(ShowFrame(h), { "Widget", "FadeBg", "RedX" })
end)

Case("shows the lock below the required Journey level", function()
    local h = Start()
    h:SetStash("4/4")
    h.factionData = { renownLevel = 1 }
    local frame = ShowFrame(h)
    AssertView(frame, { "Widget", "FadeBg", "Lock" })
    T.True(frame.Widget.Icon.desaturated)
end)

Case("shows the error without faction data", function()
    local h = Start()
    h:SetStash("1/4")
    h.factionData = nil
    AssertView(ShowFrame(h), { "Error" })
end)
--#endregion
