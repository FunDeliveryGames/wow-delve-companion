---@diagnostic disable: undefined-global
local T, Harness = ...

local Case = T.Suite("TooltipExtension")

local UNIQUE = "Unique"
local OTHER_ITEM = 1

--- A value which raises an error when compared with another one, like the real secret values do.
local function SecretValue(h)
    local secret = setmetatable({}, {
        __eq = function()
            error("attempt to compare a secret value")
        end
    })
    h.world.secretValues[secret] = true
    return secret
end

--- Fake tooltip with the passed texts as its left lines. `id = nil` means the tooltip data has been cleared.
local function Tooltip(id, texts)
    local tooltip = { lines = {} }
    for i, text in ipairs(texts) do
        tooltip.lines[i] = {
            text = text,
            GetText = function(self)
                return self.text
            end,
            SetText = function(self, value)
                self.text = value
            end
        }
    end

    function tooltip:NumLines()
        return #self.lines
    end

    function tooltip:GetLeftLine(index)
        return self.lines[index]
    end

    function tooltip:GetPrimaryTooltipData()
        return id ~= nil and { id = id } or nil
    end

    return tooltip
end

--- Load the module.
---@return table h
---@return function postCall The registered Item post call.
---@return number mapID
local function Start()
    local h = Harness.New()
    local env = h.env
    local addon = h:LoadAddon()
    h:LoadSettings()

    local color = {
        WrapTextInColorCode = function(_, text)
            return text
        end
    }
    env.GREEN_FONT_COLOR, env.WHITE_FONT_COLOR, env.NORMAL_FONT_COLOR = color, color, color
    env.GENERIC_FRACTION_STRING = "%d/%d"
    env.CURRENCY_THIS_WEEK = "%s This Week"
    env.ITEM_UNIQUE = UNIQUE
    env.C_QuestLog = {
        IsQuestFlaggedCompleted = function()
            return true
        end
    }

    local postCall
    addon.Lockit = {
        UI_DELVE_STORY_VARIANT_COMPLETED_SEQUENCE = "[done]",
        UI_DELVE_STORY_VARIANT_NOT_COMPLETED_SEQUENCE = "[todo]"
    }
    env.Enum = env.Enum or {}
    env.Enum.TooltipDataType = { Item = 0 }
    env.TooltipDataProcessor = {
        AddTooltipPostCall = function(_, fn)
            postCall = fn
        end
    }

    h:LoadFile("Source/Modules/TooltipExtension/TooltipExtension.lua", "DelveCompanion", h.addonTable)
    addon.TooltipExtension:Init()

    return h, postCall, addon.Config.BOUNTY_MAP
end

Case("the bounty map tooltip shows the weekly progress", function()
    local _, postCall, mapID = Start()
    local tooltip = Tooltip(mapID, { "Map", UNIQUE })

    postCall(tooltip)

    T.Equals(tooltip.lines[1].text, "Map")
    T.Equals(tooltip.lines[2].text, UNIQUE .. "\nThis Week: 1/1")
end)

Case("only the tooltip that fired is changed", function()
    local h, postCall, mapID = Start()
    local main = Tooltip(OTHER_ITEM, { "Other item", UNIQUE })
    h.env.GameTooltip = main
    h.env.GameTooltipTextLeft1, h.env.GameTooltipTextLeft2 = main.lines[1], main.lines[2]
    local link = Tooltip(mapID, { "Map", UNIQUE })

    postCall(link)

    T.Equals(main.lines[2].text, UNIQUE)
    T.Equals(link.lines[2].text, UNIQUE .. "\nThis Week: 1/1")
end)

Case("a repeated post call doesn't add the progress twice", function()
    local _, postCall, mapID = Start()
    local tooltip = Tooltip(mapID, { "Map", UNIQUE })

    postCall(tooltip)
    postCall(tooltip)

    T.Equals(tooltip.lines[2].text, UNIQUE .. "\nThis Week: 1/1")
end)

Case("special characters in the texts are taken literally", function()
    local h, postCall, mapID = Start()
    h.env.ITEM_UNIQUE = "Unique (100%)"
    local tooltip = Tooltip(mapID, { "Map", "Unique (100%)" })

    postCall(tooltip)

    T.Equals(tooltip.lines[2].text, "Unique (100%)\nThis Week: 1/1")
end)

Case("other items are left alone", function()
    local _, postCall = Start()
    local tooltip = Tooltip(OTHER_ITEM, { "Other item", UNIQUE })

    postCall(tooltip)

    T.Equals(tooltip.lines[2].text, UNIQUE)
end)

Case("tooltip data cleared by another addon is ignored", function()
    local _, postCall = Start()
    local tooltip = Tooltip(nil, { "Map", UNIQUE })

    postCall(tooltip)

    T.Equals(tooltip.lines[2].text, UNIQUE)
end)

Case("a secret item ID is never compared", function()
    local h, postCall = Start()
    local secret = SecretValue(h)
    -- Lua calls `__eq` only for two tables, so the config value has to be one, too.
    h.addonTable.DelveCompanion.Config.BOUNTY_MAP = setmetatable({}, getmetatable(secret))
    local tooltip = Tooltip(secret, { "Map", UNIQUE })

    postCall(tooltip)

    T.Equals(tooltip.lines[2].text, UNIQUE)
end)

Case("a secret line stops the search", function()
    local h, postCall, mapID = Start()
    local tooltip = Tooltip(mapID, { SecretValue(h), UNIQUE })

    postCall(tooltip)

    T.Equals(tooltip.lines[2].text, UNIQUE)
end)

--#region Delve tooltips on the World Map

local POI, STORY = 7787, "Story Variant: Loosed Loa"
local LINE_WIDTH, CHAR_WIDTH = 250, 6

local function Noop() end

--- Fake font string. `width = nil` means it's as wide as its text.
local function FontString(text, width)
    return {
        text = text,
        setCount = 0,
        SetPoint = Noop,
        SetJustifyH = Noop,
        SetFontObject = Noop,
        GetFontObject = Noop,
        GetText = function(self)
            return self.text
        end,
        SetText = function(self, value)
            self.text = value
            self.setCount = self.setCount + 1
        end,
        SetTextColor = function(self, color)
            self.color = color
        end,
        GetUnboundedStringWidth = function(self)
            return #self.text * CHAR_WIDTH
        end,
        GetWidth = function(self)
            return width or self:GetUnboundedStringWidth()
        end
    }
end

--- Load the module and prepare the tooltip of a hovered Delve pin.
---@param status string Key of DelveStoryStatus.
---@param story string?
local function StartPoi(status, story)
    local h = Start()
    local env = h.env
    local addon = h.addonTable.DelveCompanion
    local record = { storyVariant = story or STORY, storyStatus = addon.Definitions.DelveStoryStatus[status] }
    addon.DelvesData.GetByPoi = function(_, poiID)
        return poiID == POI and record or nil
    end

    for _, name in ipairs({ "DIM_GREEN_FONT_COLOR", "WARNING_FONT_COLOR" }) do
        env[name] = {
            GetRGB = function()
                return name
            end
        }
    end

    local s = { h = h, record = record, statusFrames = {} }

    env.CreateFrame = function(_, _, parent)
        local frame = { parent = parent, shown = true, points = {}, ClearAllPoints = Noop }
        function frame:CreateFontString()
            return FontString("")
        end
        function frame:SetPoint(point, relativeTo)
            self.points[point] = relativeTo
        end
        function frame:Show()
            self.shown = true
        end
        function frame:Hide()
            self.shown = false
        end
        s.statusFrames[#s.statusFrames + 1] = frame
        return frame
    end

    local pin = {}
    local textWithState = env.Enum.UIWidgetVisualizationType.TextWithState
    s.line = FontString(record.storyVariant, LINE_WIDTH)
    s.tooltip = {
        owner = pin,
        minWidth = LINE_WIDTH,
        showCount = 0,
        hooks = {},
        widgetContainer = {
            widgetFrames = {
                [1] = { widgetType = 1 }, -- Another widget type, without a text.
                [2] = { widgetType = textWithState, Text = FontString("Time Left: 6 Hr", LINE_WIDTH) },
                [3] = { widgetType = textWithState, Text = s.line }
            }
        },
        HookScript = function(self, script, fn)
            self.hooks[script] = fn
        end,
        GetOwner = function(self)
            return self.owner
        end,
        GetMinimumWidth = function(self)
            return self.minWidth
        end,
        SetMinimumWidth = function(self, value)
            self.minWidth = value
        end,
        Show = function(self)
            self.showCount = self.showCount + 1
        end
    }
    env.GameTooltip = s.tooltip

    function s.Hover(poiID, shown)
        env.EventRegistry:TriggerEvent("AreaPOIPin.MouseOver", pin, shown ~= false, poiID or POI, "Twilight Crypts")
    end

    --- The displayed status frame, if any.
    function s.Status()
        local frame = s.statusFrames[1]
        return frame and frame.shown and frame or nil
    end

    return s
end

Case("the status is displayed next to the story line of a Delve pin", function()
    local expected = {
        Completed = { "[done]", "DIM_GREEN_FONT_COLOR" },
        NotTracked = { "[done]", "DIM_GREEN_FONT_COLOR" },
        NotCompleted = { "[todo]", "WARNING_FONT_COLOR" }
    }
    for status, values in pairs(expected) do
        local s = StartPoi(status)

        s.Hover()

        local frame = s.Status()
        T.NotNil(frame, status)
        T.Equals(frame.Text.text, values[1], status)
        T.Equals(frame.Text.color, values[2], status)
        T.Equals(frame.points.TOPLEFT, s.line)
        T.Equals(frame.points.BOTTOMRIGHT, s.tooltip)
        T.Equals(s.line.setCount, 0, "Blizzard's text is never changed")
    end
end)

Case("the tooltip is widened only when the story and its status don't fit", function()
    local short = StartPoi("Completed")
    short.Hover()
    T.Equals(short.tooltip.minWidth, LINE_WIDTH, "150 + 20 + 36 fits")
    T.Equals(short.tooltip.showCount, 0)

    local long = StartPoi("Completed", string.rep("a", 40))
    long.Hover()
    T.Equals(long.tooltip.minWidth, 240 + 20 + 36)
    T.Equals(long.tooltip.showCount, 1)

    local wrapped = StartPoi("Completed", string.rep("a", 60))
    wrapped.Hover()
    T.Equals(wrapped.tooltip.minWidth, LINE_WIDTH + 20 + 36, "a wrapped line is as wide as its widget")
end)

Case("the status is hidden when the tooltip is reused", function()
    for _, script in ipairs({ "OnTooltipCleared", "OnHide" }) do
        local s = StartPoi("Completed")
        s.Hover()
        T.NotNil(s.Status())

        s.tooltip.hooks[script](s.tooltip)
        T.Nil(s.Status(), script)

        s.Hover()
        T.NotNil(s.Status(), "displayed again by the next tooltip update")
        T.Equals(#s.statusFrames, 1, "the frame is reused")

        s.Hover(1)
        T.Nil(s.Status(), "another pin")
    end
end)

Case("no story status when there is nothing to display", function()
    local function NoStatus(message, status, prepare, poiID, shown)
        local s = StartPoi(status)
        if prepare then
            prepare(s)
        end
        s.Hover(poiID, shown)
        T.Nil(s.Status(), message)
    end

    NoStatus("unknown status", "Unknown")
    NoStatus("not a Delve", "Completed", nil, 1)
    NoStatus("tooltip isn't shown", "Completed", nil, POI, false)
    NoStatus("outdated data", "Completed", function(s)
        s.record.storyVariant = "Another story"
    end)
    NoStatus("tooltip of another frame", "Completed", function(s)
        s.tooltip.owner = {}
    end)
    NoStatus("no widgets", "Completed", function(s)
        s.tooltip.widgetContainer = nil
    end)
    NoStatus("secret text", "Completed", function(s)
        s.h.world.secretValues[STORY] = true
    end)
    NoStatus("secret size", "Completed", function(s)
        s.h.world.secretValues[LINE_WIDTH] = true
    end)
    NoStatus("disabled in the options", "Completed", function(s)
        s.h.addonTable.DelveCompanion.AddonSettings:Set("keysCapTooltipEnabled", false)
    end)
end)
--#endregion
