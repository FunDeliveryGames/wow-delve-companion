--- The first level of the list: a day with completed Delves.
---@class WeeklyStatsDateRow : WeeklyStatsExpandableRow
DelveCompanion_WeeklyStatsDateRowMixin = {}

---@param self WeeklyStatsDateRow
---@param node TreeNodeMixin Its data is [DelveRunsDate](lua://DelveRunsDate).
function DelveCompanion_WeeklyStatsDateRowMixin:Init(node)
    self:InitNode(node)

    -- Short date in the format of the client's locale.
    local info = date("*t", node:GetData().time)
    self.Title:SetText(FormatShortDate(info.day, info.month, info.year % 100))
end
