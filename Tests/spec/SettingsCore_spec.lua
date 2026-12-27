---@diagnostic disable: undefined-global
local T, Harness = ...

local Case = T.Suite("SettingsCore")

local EVENT = "TestAddon.SettingChange"

--- Stand-in for any Blizzard frame or region: known methods are recorded, all others do nothing.
local function Widget(template)
    local widget = { template = template, scripts = {}, shown = true }
    local methods = {
        CreateFontString = function() return Widget() end,
        CreateTexture = function() return Widget() end,
        SetText = function(self, text) self.text = text end,
        SetTextToFit = function(self, text) self.text = text end,
        SetScript = function(self, name, fn) self.scripts[name] = fn end,
        SetPoint = function(self, _, relativeTo) self.anchor = relativeTo end,
        Hide = function(self) self.shown = false end,
        Layout = function(self) self.laidOut = true end
    }
    return setmetatable(widget, {
        __index = function(_, key)
            if methods[key] then
                return methods[key]
            end
            -- Methods are PascalCase with a verb. Anything else is a missing field.
            if type(key) == "string" and key:match("^Set%u") then
                return function() end
            end
        end
    })
end

--- Stub of Blizzard's Settings API. Setting objects follow `SettingMixin` / `AddOnSettingMixin`.
local function StubSettings(h)
    local env = h.env
    local ui = { rows = {}, categories = {}, frames = {}, popups = {}, missingTemplates = {} }

    env.Mixin = function(target, ...)
        for _, mixin in ipairs({ ... }) do
            for key, value in pairs(mixin) do
                target[key] = value
            end
        end
        return target
    end
    env.OPTIONS, env.CLOSE = "Options", "Close"
    env.C_XMLUtil = {
        GetTemplateInfo = function(name)
            return not ui.missingTemplates[name] and { type = "Frame" } or nil
        end
    }
    env.C_AddOns = { GetAddOnMetadata = function() return "v1" end }
    env.MinimalSliderWithSteppersMixin = { Label = { Right = 1 } }
    env.StaticPopupDialogs = {}
    env.StaticPopup_Show = function(...) ui.popups[#ui.popups + 1] = { ... } end
    env.CreateFrame = function(_, _, _, template)
        local widget = Widget(template)
        ui.frames[#ui.frames + 1] = widget
        return widget
    end

    local function Category(name, frame)
        local category = { name = name, frame = frame, GetID = function() return name end }
        ui.categories[#ui.categories + 1] = category
        return category, {}
    end

    local function Initializer(template, data)
        local initializer = { template = template, data = data, predicates = {}, cvars = {} }
        function initializer:Indent() self.indented = true end
        function initializer:AddModifyPredicate(fn) self.predicates[#self.predicates + 1] = fn end
        function initializer:AddEvaluateStateCVar(cvar) self.cvars[#self.cvars + 1] = cvar end
        return initializer
    end

    env.Settings = {
        RegisterCanvasLayoutCategory = function(frame, name) return Category(name, frame) end,
        RegisterCanvasLayoutSubcategory = function(_, frame, name) return Category(name, frame) end,
        RegisterVerticalLayoutSubcategory = function(_, name) return Category(name) end,
        RegisterAddOnCategory = function(category) category.registered = true end,
        RegisterInitializer = function(category, initializer)
            initializer.category = category
            ui.rows[#ui.rows + 1] = initializer
        end,
        OpenToCategory = function(id) ui.opened = id end,
        RegisterAddOnSetting = function(_, variable, key, tbl, variableType, _, default)
            local setting = {}
            function setting:GetVariable() return variable end
            function setting:SetValueChangedCallback(callback) self.callback = callback end
            function setting:SetValue(value)
                assert(type(value) == variableType)
                tbl[key] = value
                self.callback(self, value)
            end
            function setting:SetValueToDefault() self:SetValue(default) end
            return setting
        end,
        CreateElementInitializer = Initializer,
        CreateSettingInitializer = Initializer,
        CreateSettingInitializerData = function(setting, options, tooltip)
            return { setting = setting, options = options, tooltip = tooltip }
        end,
        CreateControlInitializer = function(template, setting, options, tooltip)
            return Initializer(template, { setting = setting, options = options, tooltip = tooltip })
        end,
        CreateSliderOptions = function(min, max, step)
            return { min = min, max = max, step = step, SetLabelFormatter = function() end }
        end,
        CreateControlTextContainer = function()
            local data = {}
            return {
                Add = function(_, value, label) data[#data + 1] = { value = value, label = label } end,
                GetData = function() return data end
            }
        end
    }
    return ui
end

local function Defaults()
    return {
        account = { enabled = true, scale = 1, mode = 1, point = { x = 0 }, off = false },
        character = { iconData = { hide = true } }
    }
end

--- Load the core for a fake addon and initialize the saves.
local function Start(saves, migrate)
    local h = Harness.New()
    local ui = StubSettings(h)
    saves = saves or {}
    h.env.AccountSave, h.env.CharacterSave = saves.account, saves.character

    local core = h:LoadSettingsCore("TestAddon", {})
    local defaults = Defaults()
    core:InitSaves({
        changeEvent = EVENT,
        account = { global = "AccountSave", defaults = defaults.account, migrate = migrate },
        character = { global = "CharacterSave", defaults = defaults.character }
    })

    local events = {}
    h.env.EventRegistry:RegisterCallback(EVENT, function(_, key, value, scope)
        events[#events + 1] = { key = key, value = value, scope = scope }
    end, events)

    return { h = h, env = h.env, ui = ui, core = core, defaults = defaults, events = events }
end

--- Same, with the root and Options pages.
local function StartWithPages(build)
    local s = Start()
    s.core:CreateRootPage({ title = "Test" })
    s.page = s.core:AddOptionsPage(build)
    return s
end

--#region Saves

Case("a fresh save gets copies of the defaults", function()
    local s = Start()
    T.Equals(s.core:Get("enabled"), true)
    T.Equals(s.env.AccountSave.scale, 1)

    s.core:Get("point").x = 5
    s.env.CharacterSave.iconData.minimapPos = 10
    T.Equals(s.defaults.account.point.x, 0, "account default")
    T.Nil(s.defaults.character.iconData.minimapPos, "character default")
end)

Case("an existing save keeps its values, gains new keys as copies and loses retired ones", function()
    local s = Start({ account = { enabled = false, retired = 1 } })
    T.Equals(s.core:Get("enabled"), false, "saved false is kept")
    T.Nil(s.env.AccountSave.retired)

    s.core:Get("point").x = 5
    T.Equals(s.defaults.account.point.x, 0)
end)

Case("migrate runs on the completed save", function()
    local s = Start({ account = { mode = 3 } }, function(save)
        T.Equals(save.scale, 1)
        save.mode = 2
    end)
    T.Equals(s.core:Get("mode"), 2)
end)

Case("a key used in both saves is an error", function()
    local h = Harness.New()
    local core = h:LoadSettingsCore("TestAddon", {})
    T.Errors(function()
        core:InitSaves({
            changeEvent = EVENT,
            account = { global = "A", defaults = { same = 1 } },
            character = { global = "B", defaults = { same = 1 } }
        })
    end, "both saves")
end)

Case("unknown keys and wrong types are errors", function()
    local s = Start()
    T.Errors(function() s.core:Get("typo") end, "unknown setting `typo`")
    T.Errors(function() s.core:Set("typo", 1) end, "unknown setting `typo`")
    T.Errors(function() s.core:Set("scale", "1") end, "requires number, got string")
    T.Errors(function() s.core:Set("enabled", nil) end, "requires boolean, got nil")
end)
--#endregion

--#region Changes

Case("Set without a row writes and broadcasts once with the scope", function()
    local s = Start()
    s.core:Set("scale", 2)
    s.core:Set("iconData", { hide = false })
    T.Equals(s.env.AccountSave.scale, 2)
    T.Equals(#s.events, 2)
    T.Equals(s.events[1].key, "scale")
    T.Equals(s.events[1].value, 2)
    T.Equals(s.events[1].scope, "account")
    T.Equals(s.events[2].scope, "character")
end)

Case("Set with a row goes through the Blizzard setting and broadcasts once", function()
    local s = StartWithPages(function(page)
        page:Checkbox("off", { name = "Off" })
    end)
    s.core:Set("off", true)
    T.Equals(s.env.AccountSave.off, true)
    T.Equals(#s.events, 1)
    T.Equals(s.events[1].key, "off")
end)

Case("a change made in the Options window broadcasts once", function()
    local s = StartWithPages(function(page)
        page:Checkbox("enabled", { name = "Enabled" })
    end)
    s.ui.rows[1].data.setting:SetValue(false)
    T.Equals(s.core:Get("enabled"), false)
    T.Equals(#s.events, 1)
end)

Case("an unchanged value does not broadcast", function()
    local s = Start()
    s.core:Set("scale", 1)
    T.Equals(#s.events, 0)
end)

Case("ResetToDefault restores a fresh copy and broadcasts", function()
    local s = Start({ account = { point = { x = 9 } } })
    s.core:ResetToDefault("point")
    T.Equals(s.core:Get("point").x, 0)
    s.core:Get("point").x = 7
    T.Equals(s.defaults.account.point.x, 0)
    T.Equals(#s.events, 1)
end)
--#endregion

--#region Pages

Case("rows use the addon's own templates", function()
    local s = StartWithPages(function(page)
        page:Section("Section")
        page:Checkbox("enabled", { name = "a" })
        page:CheckboxWithButton("off", { name = "b", buttonText = "Go", onButtonClick = function() end })
        page:Dropdown("mode", { name = "c", options = { { value = 1, name = "One" } } })
        page:Slider("scale", { name = "d", min = 1, max = 2, step = 1 })
    end)
    T.Equals(#s.ui.rows, 5)
    for _, row in ipairs(s.ui.rows) do
        T.NotNil(row.template:match("^TestAddonSettings"), row.template)
    end
    T.Equals(s.ui.rows[4].data.options()[1].label, "One")
    T.True(s.page.category.registered)
end)

Case("a missing template is a clear error", function()
    local s = Start()
    s.ui.missingTemplates.TestAddonSettingsSliderControlTemplate = true
    s.core:CreateRootPage({ title = "Test" })
    T.Errors(function()
        s.core:AddOptionsPage(function(page)
            page:Slider("scale", { name = "d", min = 1, max = 2, step = 1 })
        end)
    end, "TestAddonSettingsSliderControlTemplate")
end)

Case("a nested row follows its parent", function()
    local s = StartWithPages(function(page)
        page:Checkbox("enabled", { name = "a" })
        page:Slider("scale", { name = "b", min = 1, max = 2, step = 1, parent = "enabled" })
    end)
    local row = s.ui.rows[2]
    T.True(row.indented)
    T.Equals(row.cvars[1], "TestAddon_enabled")
    T.True(row.predicates[1]())
    s.core:Set("enabled", false)
    T.False(row.predicates[1]())
end)

Case("dropdown options may be a function, called when the list is needed", function()
    local calls = 0
    local s = StartWithPages(function(page)
        page:Dropdown("mode", {
            name = "a",
            options = function()
                calls = calls + 1
                return { { value = 1, name = "One" }, { value = 2, name = "Two" } }
            end
        })
    end)
    T.Equals(calls, 0)
    T.Equals(#s.ui.rows[1].data.options(), 2)
end)

Case("extra pages, Open and IsPageShown", function()
    local s = StartWithPages(function() end)
    local canvas = s.core:AddCanvasPage("Canvas", {})
    T.True(canvas.category.registered)

    s.core:Open()
    T.Equals(s.ui.opened, "Test")
    s.core:Open(canvas)
    T.Equals(s.ui.opened, "Canvas")

    T.False(s.core:IsPageShown(s.page), "no panel")
    local current = s.page.category
    s.env.SettingsPanel = {
        IsShown = function() return true end,
        GetCurrentCategory = function() return current end
    }
    T.True(s.core:IsPageShown(s.page))
    T.False(s.core:IsPageShown(canvas))
    T.False(s.core:IsPageShown(nil))
end)

Case("root page creates only the configured sections", function()
    local s = Start()
    local frame
    s.core:CreateRootPage({ title = "Test", onCreated = function(f) frame = f end })
    T.Equals(frame.TitlePanel.Text.text, "Test")
    T.Equals(frame.TitlePanel.Version.text, "v1")
    T.Nil(frame.SlashCommands)
    T.Nil(frame.Translators)
    T.Nil(frame.Links)
    T.False(frame.shown)
end)

Case("empty sections are not created", function()
    local s = Start()
    local frame
    s.core:CreateRootPage({
        title = "Test",
        slashCommands = "",
        translators = { title = "Thanks", list = {} },
        links = { title = "Links", popupText = "Copy %s", list = {} },
        onCreated = function(f) frame = f end
    })
    T.Nil(frame.SlashCommands)
    T.Nil(frame.Translators)
    T.Nil(frame.Links)
end)

Case("translators take the place of missing slash commands", function()
    for _, slashCommands in ipairs({ "", "/test" }) do
        local s = Start()
        local frame
        s.core:CreateRootPage({
            title = "Test",
            slashCommands = slashCommands,
            translators = { title = "Thanks", list = { { icon = "flag", names = "A" } } },
            onCreated = function(f) frame = f end
        })
        T.Equals(frame.Translators.anchor, frame.SlashCommands or frame.TitlePanel)
    end
end)

Case("root page sections and link buttons", function()
    local s = Start()
    local frame
    local buttons = {}
    s.core:CreateRootPage({
        title = "Test",
        slashCommands = "/test",
        translators = { title = "Thanks", list = { { icon = "flag", names = "A" } } },
        links = { title = "Links", popupText = "Copy %s", list = { { name = "Git", url = "url", tooltip = "t" } } },
        onLinkButton = function(button) buttons[#buttons + 1] = button end,
        onCreated = function(f) frame = f end
    })
    T.Equals(frame.SlashCommands.Text.text, "/test")
    T.True(frame.Translators.laidOut)
    T.True(frame.Links.laidOut)
    T.Equals(#buttons, 1)

    buttons[1].scripts.OnClick()
    local popup = s.ui.popups[1]
    T.NotNil(s.env.StaticPopupDialogs[popup[1]])
    T.Equals(popup[2], "Git")
    T.Equals(popup[4], "url")
end)
--#endregion

--#region Addon

Case("Delve Companion's pages build with every setting", function()
    local h = Harness.New()
    local addon = h:LoadAddon()
    local ui = StubSettings(h)
    h.env.string = setmetatable({
        join = function(separator, ...) return table.concat({ ... }, separator) end
    }, { __index = string })
    h.env.C_UI = {}
    addon.UISkin = { Apply = function() end }
    addon.GetDelvesMaxTier = function() return 11 end
    h.env.GARRISON_TIER, h.env.RELOADUI, h.env.BINDING_HEADER_DEBUG = "Tier", "Reload", "Debug"
    h.env.DelveCompanionAccountData = { trackingType = addon.Definitions.WaypointTrackingType.TomTom }

    h:LoadSettings()
    h:LoadFile("Source/Settings/RootPage.lua", "DelveCompanion", h.addonTable)
    h:LoadFile("Source/Settings/OptionsPage.lua", "DelveCompanion", h.addonTable)
    addon.AddonSettings:Init()

    T.Equals(addon.AddonSettings:Get("trackingType"), addon.Definitions.WaypointTrackingType.SuperTrack,
        "TomTom is not loaded")

    -- 3 headers + all keys but the ones without a row.
    local keys = 0
    for _, defaults in ipairs({ addon.Config.DEFAULT_ACCOUNT_DATA, addon.Config.DEFAULT_CHARACTER_DATA }) do
        for _ in pairs(defaults) do
            keys = keys + 1
        end
    end
    local withoutRow = 5 -- inDelveWidgetPoint, ldbIconData, gildedStash, delveRuns, activeDelveRun
    T.Equals(#ui.rows, 3 + keys - withoutRow)
end)

Case("the core does not reference any addon", function()
    for _, file in ipairs(Harness.SETTINGS_CORE_FILES) do
        local handle = assert(io.open(Harness.root .. "/" .. Harness.SETTINGS_CORE_DIR .. "/" .. file, "r"))
        local source = handle:read("*a")
        handle:close()
        for _, name in ipairs({ "DelveCompanion", "BetterJourneys", "LegendaryArmory", "Lockit", "Logger" }) do
            T.Nil(source:find(name, 1, true), file .. " references " .. name)
        end
    end
end)

Case("saves are accessed only through AddonSettings, with constant keys", function()
    for _, file in ipairs({
        "Source/Bootstrap.lua", "Source/Core/Logger.lua",
        "Source/Modules/GossipExtension/GossipExtension.lua",
        "Source/Modules/PlayerChoiceExtension/PlayerChoiceExtension.lua",
        "Source/Modules/ProgressTracker/ProgressTracker.lua",
        "Source/Modules/ProgressTracker/InDelveWidget/InDelveWidget.lua",
        "Source/Modules/ProgressTracker/InDelveWidget/InDelveWidgetFrame.lua",
        "Source/Modules/EJExtension/DelveEncounter/GildedStash/GildedStashFrame.lua",
        "Source/Modules/EJExtension/DelvesList/DelvesListFrame.lua",
        "Source/Modules/EJExtension/DelvesList/ListElements/DelveListElement.lua",
        "Source/Modules/TooltipExtension/TooltipExtension.lua",
        "Source/Modules/WeeklyStats/WeeklyStats.lua", "Source/Modules/WeeklyStats/RunHistory.lua",
        "Source/Modules/WeeklyStats/RunSnapshot.lua",
        "Source/Utility/MinimapIcon.lua", "Source/Utility/WaypointTracker.lua"
    }) do
        local handle = assert(io.open(Harness.root .. "/" .. file, "r"))
        local source = handle:read("*a")
        handle:close()
        T.Nil(source:match("DelveCompanion%a+Data[%.%[]"), file)
        T.Nil(source:match("AddonSettings:%a+%([\"'][^\n]*"), file .. ": use a constant for the key")
    end
end)
--#endregion
