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
