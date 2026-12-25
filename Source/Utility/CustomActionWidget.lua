local _, AddonTbl = ...

---@type DelveCompanion
local DelveCompanion = AddonTbl.DelveCompanion

---@type ActionWidget
local ActionWidget = AddonTbl.ActionWidget

--- Delve Companion's version of the shared widget. See `Libs/wow-utility/Source/ActionWidget/README.md`.
---@type CustomActionWidget
DelveCompanion_CustomActionWidgetMixin = CreateFromMixins(ActionWidget.Mixin)

---@param self CustomActionWidget
function DelveCompanion_CustomActionWidgetMixin:OnLoad()
    ActionWidget.Mixin.OnLoad(self)

    DelveCompanion.UISkin:Apply("ActionWidget", self)
end
