--- A panel of the list that shows or hides the elements nested in it. The base of dates and runs.
--- The state is kept in the node, because rows are reused for different elements.
---@class WeeklyStatsExpandableRow : WeeklyStatsExpandableRowXml
---@field node TreeNodeMixin
DelveCompanion_WeeklyStatsExpandableRowMixin = {}

---@param self WeeklyStatsExpandableRow
---@param node TreeNodeMixin
function DelveCompanion_WeeklyStatsExpandableRowMixin:InitNode(node)
    self.node = node
    self:SetExpanded(not node:IsCollapsed())
end

--- Update the visuals only.
---@param self WeeklyStatsExpandableRow
---@param isExpanded boolean
function DelveCompanion_WeeklyStatsExpandableRowMixin:SetExpanded(isExpanded)
    for _, texture in ipairs(self.CollapsedTextures) do
        texture:SetShown(not isExpanded)
    end
    for _, texture in ipairs(self.ExpandedTextures) do
        texture:SetShown(isExpanded)
    end

    local color = isExpanded and _G["PAPER_FRAME_EXPANDED_COLOR"] or _G["PAPER_FRAME_COLLAPSED_COLOR"]
    self.Sign:SetText(isExpanded and "-" or "+")
    self.Sign:SetTextColor(color:GetRGB())
    self.Title:SetTextColor(color:GetRGB())
end

---@param self WeeklyStatsExpandableRow
function DelveCompanion_WeeklyStatsExpandableRowMixin:OnClick()
    local node = self.node

    -- The visuals go first: the list is updated immediately, and this row may be reused for another element.
    self:SetExpanded(node:IsCollapsed())
    node:ToggleCollapsed()
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON) -- The same as in the Encounter Journal.
end

--#region XML Annotations

--- `DelveCompanionWeeklyStatsExpandableRowTemplate`
---@class WeeklyStatsExpandableRowXml : Button
---@field CollapsedTextures Texture[]
---@field ExpandedTextures Texture[]
---@field Sign FontString
---@field Title FontString Created by the inheriting templates.
--#endregion
