---@diagnostic disable: undefined-global
local T, Harness = ...

local Case = T.Suite("ActionWidget")

local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

--#region Fakes

--- A region or frame which records its state. Unknown methods raise an error, like in the game.
local function FakeRegion(kind)
    local region = { kind = kind, shown = true, points = {}, attributes = {}, scripts = {} }

    function region:SetPoint(point, ...)
        self.points[#self.points + 1] = { point, ... }
    end
    function region:SetAllPoints(target)
        self.points = {}
        self.allPoints = target
    end
    function region:ClearAllPoints()
        self.points = {}
        self.allPoints = nil
    end
    function region:SetSize(x, y)
        self.size = { x, y }
    end
    function region:Show()
        self.shown = true
    end
    function region:Hide()
        self.shown = false
    end
    function region:SetShown(shown)
        self.shown = shown
    end

    local setters = {
        "Texture", "Atlas", "ColorTexture", "VertexColor", "Desaturated", "JustifyH", "Text", "FontObject", "Width",
        "WordWrap", "MaxLines", "Enabled", "SwipeTexture", "EdgeTexture", "BlingTexture"
    }
    for _, name in ipairs(setters) do
        region["Set" .. name] = function(self, value)
            self[name] = value
        end
    end
    function region:SetAttribute(name, value)
        self.attributes[name] = value
    end
    function region:SetScript(name, fn)
        self.scripts[name] = fn
    end
    return region
end

--- Start the component in a blank addon table: it must not need Delve Companion.
local function Start()
    local h = Harness.New()
    local env = h.env
    local addonTable = {}
    local game = { cooldowns = {}, tooltip = {} }

    env.C_Item = {
        GetItemIconByID = function(code)
            return code ~= 404 and "item" .. code or nil
        end,
        GetItemCooldown = function(code)
            game.cooldowns[#game.cooldowns + 1] = code
            return 10, 30, true
        end
    }
    env.C_Spell = {
        GetSpellTexture = function(code)
            return "spell" .. code, "original"
        end
    }
    env.C_CurrencyInfo = {
        GetCurrencyInfo = function(code)
            if code ~= 404 then
                return { iconFileID = "currency" .. code }
            end
        end
    }
    env.GetAchievementInfo = function(code)
        if code ~= 404 then
            return code, "name", 10, true, 1, 1, 26, "description", 0, "achievement" .. code, "reward"
        end
    end
    env.GetAchievementLink = function(code)
        return code ~= 404 and "link" .. code or nil
    end
    env.CooldownFrame_Set = function(cooldown, start, duration, enable)
        cooldown.active = enable and start > 0 and duration > 0
    end
    env.CooldownFrame_Clear = function(cooldown)
        cooldown.active = false
    end
    env.Mixin = function(object, ...)
        for _, mixin in ipairs({ ... }) do
            for key, value in pairs(mixin) do
                object[key] = value
            end
        end
        return object
    end
    env.AutoScalingFontStringMixin = { ScaleTextToFit = function() end }
    env.CreateFrame = function(frameType, _, _, template)
        local frame = FakeRegion(frameType)
        frame.template = template
        return frame
    end

    env.GameTooltip = { calls = {} }
    for _, name in ipairs({ "SetOwner", "SetItemByID", "SetSpellByID", "SetCurrencyByID", "SetHyperlink",
        "SetToyByItemID", "Show", "Hide" }) do
        env.GameTooltip[name] = function(self, value)
            self.calls[#self.calls + 1] = name
            self.value = value
        end
    end

    return h, h:LoadActionWidget("TestAddon", addonTable), game
end

--- Create a widget the way the XML template does: KeyValues and buttons first, then `OnLoad`.
local function NewWidget(h, ActionWidget, keyValues)
    local widget = FakeRegion("Frame")
    h.env.Mixin(widget, ActionWidget.Mixin, { iconSizeX = 24, iconSizeY = 24, displayLabel = true }, keyValues or {})
    widget.ClickCatcher = FakeRegion("Button")
    widget.InsecureAction = FakeRegion("Button")

    local function Create(kind)
        return function(_, _, layer, _, subLevel)
            local region = FakeRegion(kind)
            region.layer = layer
            region.subLevel = subLevel
            return region
        end
    end
    widget.CreateTexture = Create("Texture")
    widget.CreateMaskTexture = Create("MaskTexture")
    widget.CreateFontString = Create("FontString")

    widget:OnLoad()
    return widget
end
--#endregion

--#region Independence

Case("doesn't reference any addon", function()
    for _, file in ipairs({ "ActionWidget.lua", "Include.xml", "README.md" }) do
        local handle = assert(io.open(Harness.root .. "/" .. Harness.ACTION_WIDGET_DIR .. "/" .. file, "r"))
        local source = handle:read("*a")
        handle:close()

        for _, name in ipairs({ "DelveCompanion", "BetterJourneys", "LegendaryArmory", "Lockit", "Logger" }) do
            T.Nil(source:find(name, 1, true), file .. " references " .. name)
        end
    end
end)

Case("exports itself to the addon table only", function()
    local h, ActionWidget = Start()

    T.NotNil(ActionWidget)
    T.Nil(rawget(h.env, "ActionWidget"), "no global")
    T.Nil(rawget(h.env, "CustomActionWidgetMixin"), "no global mixin")
end)

Case("the addon's definitions use the shared code types", function()
    local h = Harness.New()
    local DelveCompanion = h:LoadAddon()

    T.Equals(DelveCompanion.Definitions.CodeType, h.addonTable.ActionWidget.CodeType)
end)
--#endregion

--#region Layout

Case("creates the layout on load", function()
    local h, ActionWidget = Start()
    local widget = NewWidget(h, ActionWidget, { iconSizeX = 30, iconSizeY = 20 })

    T.Equals(widget.Icon.Texture, UNKNOWN_ICON)
    T.ListEquals(widget.Icon.size, { 30, 20 })
    T.Equals(widget.Icon.points[1][1], "CENTER")
    T.True(widget.Icon.shown)
    T.Equals(widget.Cooldown.template, "CooldownFrameTemplate")
    T.Equals(widget.InteractionBlockedOverlay.subLevel, 1, "above the label")

    for _, key in ipairs({ "IconBorder", "InteractionBlockedOverlay", "Cooldown" }) do
        T.Equals(widget[key].allPoints, widget.Icon, key .. " covers the icon")
    end
    for _, key in ipairs({ "IconBorder", "InteractionBlockedOverlay", "CircleMask" }) do
        T.False(widget[key].shown, key .. " is hidden")
    end
end)

Case("places the label on the requested side of the icon", function()
    local h, ActionWidget = Start()
    local expected = {
        TOPLEFT = "TOPRIGHT",
        TOP = "BOTTOM",
        TOPRIGHT = "TOPLEFT",
        LEFT = "RIGHT",
        CENTER = "CENTER",
        RIGHT = "LEFT",
        BOTTOMLEFT = "BOTTOMRIGHT",
        BOTTOM = "TOP",
        BOTTOMRIGHT = "BOTTOMLEFT"
    }

    for relPoint, point in pairs(expected) do
        local widget = NewWidget(h, ActionWidget, { labelRelPoint = relPoint, labelOffsetX = 2, labelOffsetY = 3 })
        T.Equals(#widget.Label.points, 1, relPoint)
        T.ListEquals(widget.Label.points[1], { point, widget.Icon, relPoint, 2, 3 }, relPoint)
        T.Equals(widget.Label.JustifyH, relPoint == "RIGHT" and "LEFT" or "RIGHT", relPoint .. " justification")
    end
end)

Case("places the label on the left by default, or for an invalid side", function()
    local h, ActionWidget = Start()

    for _, keyValues in ipairs({ {}, { labelRelPoint = "MIDDLE" } }) do
        local widget = NewWidget(h, ActionWidget, keyValues)
        T.ListEquals(widget.Label.points[1], { "RIGHT", widget.Icon, "LEFT", -5, 0 })
    end
end)

Case("limits the label's width only for autoscaling", function()
    local h, ActionWidget = Start()

    for _, keyValues in ipairs({ {}, { useAutoScaling = true }, { labelMaxWidth = 32 } }) do
        local label = NewWidget(h, ActionWidget, keyValues).Label
        T.Nil(label.Width)
        T.Nil(label.ScaleTextToFit)
    end

    local justify = { LEFT = "RIGHT", RIGHT = "LEFT", BOTTOMRIGHT = "LEFT", TOP = "CENTER" }
    for relPoint, expected in pairs(justify) do
        local label = NewWidget(h, ActionWidget,
            { useAutoScaling = true, labelMaxWidth = 32, labelRelPoint = relPoint }).Label
        T.Equals(label.Width, 32)
        T.Equals(label.MaxLines, 1)
        T.False(label.WordWrap)
        T.NotNil(label.ScaleTextToFit)
        T.Equals(label.JustifyH, expected, relPoint)
    end
end)
--#endregion

--#region Entity

Case("shows the icon and the tooltip of every entity type", function()
    local h, ActionWidget = Start()
    local types = ActionWidget.CodeType
    local expected = {
        [types.Item] = { icon = "item7", tooltip = "SetItemByID" },
        [types.Spell] = { icon = "spell7", tooltip = "SetSpellByID" },
        [types.Currency] = { icon = "currency7", tooltip = "SetCurrencyByID" },
        [types.Achievement] = { icon = "achievement7", tooltip = "SetHyperlink" },
        [types.Toy] = { icon = "item7", tooltip = "SetToyByItemID" }
    }

    for _, frameType in pairs(types) do
        local widget = NewWidget(h, ActionWidget)
        widget:SetFrameInfo(frameType, 7)
        T.Equals(widget.Icon.Texture, expected[frameType].icon)

        h.env.GameTooltip.calls = {}
        widget:OnEnter()
        T.ListEquals(h.env.GameTooltip.calls, { "SetOwner", expected[frameType].tooltip, "Show" }, frameType)
    end
end)

Case("a reused widget doesn't keep the previous icon when the new entity has none", function()
    local h, ActionWidget = Start()
    local types = ActionWidget.CodeType

    for _, frameType in ipairs({ types.Item, types.Currency, types.Achievement, types.Toy }) do
        local widget = NewWidget(h, ActionWidget)
        widget:SetFrameInfo(types.Item, 7)
        widget:SetFrameInfo(frameType, 404)
        T.Equals(widget.Icon.Texture, UNKNOWN_ICON, frameType)
        widget:OnEnter() -- Must not raise an error.
    end
end)

Case("an atlas replaces the entity's icon", function()
    local h, ActionWidget = Start()
    local widget = NewWidget(h, ActionWidget, { atlasTexture = "atlas" })
    widget:SetFrameInfo(ActionWidget.CodeType.Spell, 7)

    T.Equals(widget.Icon.Atlas, "atlas")
    T.Equals(widget.Icon.Texture, UNKNOWN_ICON, "the entity's texture isn't set")
end)

Case("ignores invalid entities", function()
    local h, ActionWidget = Start()
    local widget = NewWidget(h, ActionWidget)
    widget:SetFrameInfo(ActionWidget.CodeType.Item, 7)

    widget:SetFrameInfo("unknown", 8)
    widget:SetFrameInfo(nil, 8)
    widget:SetFrameInfo(ActionWidget.CodeType.Spell, nil)
    T.Equals(widget.frameType, ActionWidget.CodeType.Item)
    T.Equals(widget.frameCode, 7)
end)

Case("a widget without a valid entity shows no tooltip and no error", function()
    local h, ActionWidget = Start()

    for _, keyValues in ipairs({ {}, { frameType = "achievement" }, { frameType = "unknown", frameCode = 1 } }) do
        local widget = NewWidget(h, ActionWidget, keyValues)
        widget:OnShow()
        widget:OnEnter()
        T.Equals(#h.env.GameTooltip.calls, 0)
        T.Equals(widget.Icon.Texture, UNKNOWN_ICON)
    end
end)

Case("only items and toys have a cooldown", function()
    local h, ActionWidget, game = Start()
    local types = ActionWidget.CodeType
    local widget = NewWidget(h, ActionWidget)

    for _, frameType in ipairs({ types.Item, types.Toy }) do
        widget:SetFrameInfo(frameType, 7)
        T.True(widget.Cooldown.active, frameType)
    end

    game.cooldowns = {}
    for _, frameType in ipairs({ types.Spell, types.Currency, types.Achievement }) do
        widget.Cooldown.active = true
        widget:SetFrameInfo(frameType, 7)
        T.False(widget.Cooldown.active, frameType .. " clears the previous cooldown")
    end
    T.Equals(#game.cooldowns, 0, "the code isn't looked up as an item")
end)

Case("the label follows displayLabel on refresh", function()
    local h, ActionWidget = Start()
    local widget = NewWidget(h, ActionWidget, { displayLabel = false })
    widget:OnShow()
    T.False(widget.Label.shown)

    widget.displayLabel = true
    widget:OnShow()
    T.True(widget.Label.shown)
end)
--#endregion

--#region Interaction

Case("click and macro buttons exclude each other", function()
    local h, ActionWidget = Start()
    local widget = NewWidget(h, ActionWidget)
    local click, action = widget.ClickCatcher, widget.InsecureAction
    T.False(click.Enabled)
    T.False(action.Enabled)

    local function OnClick() end
    widget:SetOnClick(OnClick)
    T.True(click.Enabled)
    T.False(action.Enabled)
    T.Equals(click.scripts.OnClick, OnClick)
    T.Equals(click.allPoints, widget)

    widget:SetInsecureAction({ type1 = "macro", macrotext = "/use item:7" })
    T.False(click.Enabled)
    T.True(action.Enabled)
    T.Equals(action.attributes.type1, "macro")
    T.Equals(action.attributes.macrotext, "/use item:7")
    T.Equals(action.allPoints, widget)

    widget:DisableInteraction()
    T.False(click.Enabled)
    T.False(action.Enabled)
end)
--#endregion
