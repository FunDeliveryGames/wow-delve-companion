---@meta _

--#region Blizzard tables annotations

--- Format of elements in [EJ_TIER_DATA](https://www.townlong-yak.com/framexml/beta/Blizzard_EncounterJournal/Blizzard_EncounterJournal.lua#105) table
---@class (exact) EJTierData : table
---@field expansionLevel number Mapping to LE_EXPANSION as they don't match EJ Tiers.
---@field backgroundAtlas string Atlas ID of the background used for EJ frames for this expansion.
--#endregion

--#region FrameXML annotations

--- `DelvesDashboardButtonPanelFrame` ([Blizzard template](https://www.townlong-yak.com/framexml/live/Blizzard_DelvesDashboardUI/Blizzard_DelvesDashboardUI.xml#18)).
---@class DelvesDashboardButtonPanelFrame : Frame
---@field isCompanionButtonPanelFrame boolean If true, this button panel frame will use a highlighted background
---@field ButtonPanelBackground Texture
---@field PanelTitle FontString
---@field PanelDescription FontString

--- `CompanionConfigSlotTemplate` ([Blizzard template](https://www.townlong-yak.com/framexml/live/Blizzard_DelvesCompanionConfiguration/Blizzard_DelvesCompanionConfiguration.xml#4)).
---@class (exact) CompanionConfigSlotXml : Button
---@field type string
---@field Label FontString
---@field Value FontString
---@field Texture Texture
---@field OptionsList CompanionConfigListXml
--#endregion
