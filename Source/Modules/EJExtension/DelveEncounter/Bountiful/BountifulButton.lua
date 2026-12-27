local _, AddonTbl = ...

---@type DelveCompanion
local DelveCompanion = AddonTbl.DelveCompanion

---@type Logger
local Logger = DelveCompanion.Logger

--#region Constants

---@type number
local SIZE_DEFAULT = 30
---@type number
local SIZE_SHRINK = 25

---@type string
local DEFAULT_ICON_ATLAS = "overworld-active-64x64"
--#endregion

---@class (exact) DelveEncounterBountifulButton : DelveEncounterBountifulButtonXml
---@field data DelveRecord
DelveCompanion_DelveEncounterBountifulButtonMixin = {}

---@param self DelveEncounterBountifulButton
function DelveCompanion_DelveEncounterBountifulButtonMixin:OnLoad()
    -- Logger:Log("DelveEncounterBountifulButton OnLoad start")
    -- NOTE: BountifulButton is acquired from a FramePool so OnLoad is called only once per button lifetime.
    -- Only one-time initializations here.
end

---@param self DelveEncounterBountifulButton
---@param data DelveRecord
---@param index number
---@param useSmallSize boolean
function DelveCompanion_DelveEncounterBountifulButtonMixin:Init(data, index, useSmallSize)
    ---@diagnostic disable-next-line: inject-field
    self.layoutIndex = index
    self.data        = data

    local size       = useSmallSize and SIZE_SHRINK or SIZE_DEFAULT
    self:SetSize(size, size)
end

---@param self DelveEncounterBountifulButton
function DelveCompanion_DelveEncounterBountifulButtonMixin:Update()
    -- Logger:Log("[DelveEncounterBountifulButton] Update")

    self.WaypointIcon:SetShown(DelveCompanion.WaypointTracker:IsActive(self.data))

    if self.data.config.achievements.story ~= nil then
        ---@type number
        local achIcon = select(10, GetAchievementInfo(self.data.config.achievements.story))
        self.ArtBg:SetTexture(achIcon)
    else
        self.ArtBg:SetAtlas(DEFAULT_ICON_ATLAS)
    end
end

---@param self DelveEncounterBountifulButton
function DelveCompanion_DelveEncounterBountifulButtonMixin:OnShow()
    -- Logger:Log("[DelveEncounterBountifulButton] OnShow start")

    EventRegistry:RegisterCallback(DelveCompanion.Definitions.Events.WAYPOINT_CHANGED, self.Update, self)
    self:Update()
end

---@param self DelveEncounterBountifulButton
function DelveCompanion_DelveEncounterBountifulButtonMixin:OnHide()
    EventRegistry:UnregisterCallback(DelveCompanion.Definitions.Events.WAYPOINT_CHANGED, self)
end

---@param self DelveEncounterBountifulButton
function DelveCompanion_DelveEncounterBountifulButtonMixin:OnEnter()
    DelveCompanion.WaypointTracker:DisplayTooltip(self, "ANCHOR_TOP", self.data)
end

---@param self DelveEncounterBountifulButton
function DelveCompanion_DelveEncounterBountifulButtonMixin:OnLeave()
    securecall(GameTooltip.Hide, GameTooltip)
end

---@param self DelveEncounterBountifulButton
function DelveCompanion_DelveEncounterBountifulButtonMixin:OnClick()
    if DelveCompanion.WaypointTracker:IsToggleInput() then
        DelveCompanion.WaypointTracker:Toggle(self.data) -- Triggers an update with WAYPOINT_CHANGED.
        DelveCompanion.WaypointTracker:DisplayTooltip(self, "ANCHOR_TOP", self.data)
    end
end

--#region XML Annotations

--- `DelveCompanionDelveEncounterBountifulButtonTemplate`
---@class (exact) DelveEncounterBountifulButtonXml : Button, LayoutChild
---@field Background Texture
---@field ArtBg Texture
---@field WaypointIcon Texture

--#endregion
