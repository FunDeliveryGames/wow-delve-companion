local _, AddonTbl = ...

---@type DelveCompanion
local DelveCompanion = AddonTbl.DelveCompanion

--- The only instance of the window, created when it's opened for the first time.
---@type LootInfoFrame?
local frame = nil

---@return LootInfoFrame
local function GetFrame()
    if not frame then
        ---@type LootInfoFrame
        frame = CreateFrame("Frame",
            "$parent.LootInfoFrame", UIParent,
            "DelveCompanionLootInfoFrameTemplate")
        DelveCompanion.UISkin:Apply("LootInfoFrame", frame)
    end

    return frame
end

--- The Loot Info window. It's shared by all places it can be opened from.
---@class (exact) LootInfo
local LootInfo = {}
DelveCompanion.LootInfo = LootInfo

--- Open the window next to another frame, or close it if it's open.
---@param self LootInfo
---@param point string
---@param relativeTo Frame Frame the window is opened from.
---@param relativePoint string
---@param x number
---@param y number
---@param shrinkToFit boolean? Reduce the width if the window would cover `relativeTo`, because there is not enough space on the screen.
function LootInfo:Toggle(point, relativeTo, relativePoint, x, y, shrinkToFit)
    local lootFrame = GetFrame()

    if not lootFrame:IsShown() then
        lootFrame:ClearAllPoints()
        lootFrame:SetPoint(point, relativeTo, relativePoint, x, y)
        lootFrame.frameOverlap = shrinkToFit and relativeTo:GetRight() - lootFrame:GetLeft() or 0
    end

    ToggleFrame(lootFrame)
end

---@param self LootInfo
function LootInfo:Hide()
    if frame then
        frame:Hide()
    end
end

---@param self LootInfo
---@return boolean
function LootInfo:IsShown()
    return frame ~= nil and frame:IsShown()
end
