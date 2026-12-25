local _, AddonTbl = ...

---@type DelveCompanion
local DelveCompanion = AddonTbl.DelveCompanion

---@type Config
local Config = DelveCompanion.Config
---@type Lockit
local Lockit = DelveCompanion.Lockit
---@type Logger
local Logger = DelveCompanion.Logger

local LRT = LibStub("LibResetTracker-1.0")

--#region Constants

---@type string
local STASH_SAVE_KEY = "gildedStash"

---@type number[] Delays after the weekly reset before reading the progress. Server data updates a little after the reset itself.
local RESET_RETRIEVE_DELAYS_SEC = { 5, 60 }

---@type number Delay after a loading screen before reading the progress, so that map and widget data are available.
local ENTERING_WORLD_DELAY_SEC = 2
--#endregion

--- The only instance of the frame. `nil` until the Encounter Journal is loaded.
---@type DelveEncounterGildedStashFrame?
local stashFrame = nil

--#region Data
-- The progress is read once per week and kept in the character save. It's updated upon leaving a Delve.
-- This part works without the frame, because the Encounter Journal may not be loaded yet.

--- The widget has data only while the player is in a zone of the current expansion's continent.
---@return boolean
local function CanRetrieveStash()
    local currentMap = C_Map.GetBestMapForUnit("player")
    if not (currentMap and MapUtil.IsMapTypeZone(currentMap)) then
        return false
    end

    local continent = DelveCompanion:GetContinentMapIDForMap(currentMap)
    return continent ~= nil and continent == Config.DELVE_CONTINENTS[LE_EXPANSION_LEVEL_CURRENT]
end

--- Read the progress from a single widget.
---@param widgetID number
---@return GildedStashSave? # `nil` if the widget has no usable data.
local function ReadStashWidget(widgetID)
    local info = C_UIWidgetManager.GetSpellDisplayVisualizationInfo(widgetID)
    local tooltip = info and info.spellInfo and info.spellInfo.tooltip
    if (issecretvalue and issecretvalue(tooltip)) or type(tooltip) ~= "string" then
        -- Logger:Log("[GildedStash] Widget %d: no tooltip", widgetID)
        return nil
    end

    -- Color codes contain digits, so they are removed before looking for the "collected/max" fraction.
    local plainText = tooltip:gsub("|c%x%x%x%x%x%x%x%x", "")
    local collected, max = plainText:match("(%d+)%s*/%s*(%d+)")
    if not collected then
        -- Logger:Log("[GildedStash] Widget %d: no progress in the tooltip", widgetID)
        return nil
    end

    return {
        updatedAt = GetServerTime(),
        collected = tonumber(collected),
        max = tonumber(max),
        tooltip = tooltip
    }
end

--- Read the current progress from the game and save it. The first widget with usable data is taken.
--- The save is not changed if none of the widgets has it.
---@return boolean success
local function RetrieveStash()
    if not CanRetrieveStash() then
        -- Logger:Log("[GildedStash] Not in a zone of the current expansion")
        return false
    end

    for _, widgetID in ipairs(Config.GILDED_STASH_UI_WIDGET_IDS) do
        local stash = ReadStashWidget(widgetID)
        if stash then
            -- Logger:Log("[GildedStash] Widget %d: can save stash info", widgetID)
            DelveCompanion.AddonSettings:Set(STASH_SAVE_KEY, stash)
            return true
        end
    end

    return false
end

local function ClearStash()
    DelveCompanion.AddonSettings:Set(STASH_SAVE_KEY, {})
end

--- Saved progress of the current week.
---@return GildedStashSave? # `nil` if it hasn't been retrieved this week.
local function GetStash()
    local stash = DelveCompanion.AddonSettings:Get(STASH_SAVE_KEY)
    if not stash.updatedAt or LRT:HasResetSince(LRT.Period.Weekly, stash.updatedAt) then
        return nil
    end

    return stash
end
--#endregion

--#region View

---@return number? # `nil` if the faction data is unavailable.
local function GetJourneyLevel()
    local data = C_MajorFactions.GetMajorFactionData(C_DelvesUI.GetDelvesFactionForSeason())
    return data and data.renownLevel
end

---@param frame DelveEncounterGildedStashFrame
local function Render(frame)
    local stash = GetStash()
    local journeyLevel = GetJourneyLevel()
    local hasData = stash ~= nil and journeyLevel ~= nil

    frame.ErrorLabel:SetShown(not hasData)
    frame.Widget:SetShown(hasData)
    if not (stash and journeyLevel) then
        return
    end

    local isLocked = journeyLevel < Config.GILDED_STASH_JOURNEY_LEVEL_REQUIRED
    local isCompleted = stash.collected >= stash.max

    local widget = frame.Widget
    widget.Icon:SetDesaturated(isLocked)
    widget.Lock:SetShown(isLocked)
    widget.FadeBg:SetShown(isLocked or not isCompleted)
    widget.CheckMark:SetShown(not isLocked and isCompleted)
    widget.RedX:SetShown(not isLocked and not isCompleted)
end

local function RenderIfVisible()
    if stashFrame and stashFrame:IsVisible() then
        Render(stashFrame)
    end
end

---@param widget DelveEncounterGildedStashWidgetXml
local function ShowTooltip(widget)
    local stash = GetStash()
    local journeyLevel = GetJourneyLevel()
    if not (stash and journeyLevel) then
        return
    end

    local tooltip = GameTooltip
    tooltip:SetOwner(widget, "ANCHOR_TOP")

    GameTooltip_AddNormalLine(tooltip, stash.tooltip, true)
    GameTooltip_AddBlankLineToTooltip(tooltip)
    GameTooltip_AddHighlightLine(tooltip,
        string.format(Lockit.UI_GILDED_STASH_CRESTS_NOTE, Config.GILDED_STASH_MYTH_CRESTS,
            stash.max * Config.GILDED_STASH_MYTH_CRESTS),
        true)
    if journeyLevel < Config.GILDED_STASH_JOURNEY_LEVEL_REQUIRED then
        GameTooltip_AddColoredLine(tooltip,
            string.format(Lockit.UI_JOURNEY_LEVEL_REQUIRED, Config.GILDED_STASH_JOURNEY_LEVEL_REQUIRED),
            _G["WARNING_FONT_COLOR"],
            true)
    else
        GameTooltip_AddHighlightLine(tooltip, Lockit.UI_GILDED_STASH_BOUNTIFUL_NOTE, true)
    end
    tooltip:Show()
end
--#endregion

--#region Update triggers

local function OnDelveExited()
    -- A stash might have been looted in the Delve, so the saved progress can't be trusted if the new one is unavailable.
    if not RetrieveStash() then
        ClearStash()
    end
    RenderIfVisible()
end

local function OnWeeklyReset()
    ClearStash()
    RenderIfVisible()

    for _, delay in ipairs(RESET_RETRIEVE_DELAYS_SEC) do
        C_Timer.After(delay, function()
            RetrieveStash()
            RenderIfVisible()
        end)
    end
end

---@param _ any Callback owner.
---@param isInitialLogin boolean
local function OnEnteringWorld(_, isInitialLogin)
    C_Timer.After(ENTERING_WORLD_DELAY_SEC, function()
        -- Always read on login: the save is outdated if the player logged out inside a Delve or played on another PC.
        if isInitialLogin or not GetStash() then
            RetrieveStash()
            RenderIfVisible()
        end
    end)
end

EventRegistry:RegisterCallback(DelveCompanion.Definitions.Events.PROGRESS_TRACKER.DELVE_EXITED, OnDelveExited)
EventRegistry:RegisterFrameEventAndCallback("PLAYER_ENTERING_WORLD", OnEnteringWorld)
LRT.RegisterCallback("DelveCompanion.GildedStash", LRT.Event.WeeklyReset, OnWeeklyReset)
--#endregion

---@class (exact) DelveEncounterGildedStashFrame : DelveEncounterGildedStashFrameXml
DelveCompanion_DelveEncounterGildedStashFrameMixin = {}

---@param self DelveEncounterGildedStashFrame
function DelveCompanion_DelveEncounterGildedStashFrameMixin:OnLoad()
    stashFrame = self

    self.ErrorLabel:SetText(Lockit.UI_GILDED_STASH_CANNOT_RETRIEVE_DATA_MIDNIGHT)

    local stashSpell = Spell:CreateFromSpellID(Config.GILDED_STASH_SPELL_CODE)
    stashSpell:ContinueOnSpellLoad(function()
        ---@type string|number
        ---@diagnostic disable-next-line: undefined-field
        local spellTexture = stashSpell:GetSpellTexture()
        self.Widget.Icon:SetTexture(spellTexture)
    end)

    self.Widget:HookScript("OnEnter", ShowTooltip)
    self.Widget:HookScript("OnLeave", function()
        securecall(GameTooltip.Hide, GameTooltip)
    end)
end

---@param self DelveEncounterGildedStashFrame
function DelveCompanion_DelveEncounterGildedStashFrameMixin:OnShow()
    if not GetStash() then
        RetrieveStash()
    end
    Render(self)
end

--#region XML Annotations

---@class (exact) DelveEncounterGildedStashWidgetXml : Frame
---@field Icon Texture
---@field FadeBg Texture
---@field CheckMark Texture
---@field RedX Texture
---@field Lock Texture

--- `DelveCompanionDelveEncounterGildedStashFrameTemplate`
---@class (exact) DelveEncounterGildedStashFrameXml : Frame
---@field ErrorLabel FontString
---@field Widget DelveEncounterGildedStashWidgetXml

--#endregion
