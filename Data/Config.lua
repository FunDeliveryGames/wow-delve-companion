local addonName, AddonTbl = ...

---@type DelveCompanion
local DelveCompanion = AddonTbl.DelveCompanion

--- Table containing external parameters used by the addon, such as game entity IDs, Delves parameters, limits, etc.
---@class Config
local Config = {}
DelveCompanion.Config = Config

---Check whether a number is in range [min;max)
---@param value number
---@param min number inclusive
---@param max number exclusive
---@return boolean
local function IsInRange(value, min, max)
    return value >= min and value < max
end

--#region Save Data

--- Progress in the Labyrinth.
---@class (exact) DelveRunLabyrinth
---@field chambers number Cleared chambers. The final boss is not one of them. Their number depends on the chosen path: the boss can be reached after 4 or 9.
---@field isBossKilled boolean? Whether the final boss is killed. `true` or `nil`. The boss is available only on Tier 8 and higher.

--- A completed Delve. Optional fields are `nil` when the game doesn't provide the data.
--- Weekday and local time are not saved: get them with `date("*t", startedAt)`.
---@class (exact) DelveRun
---@field mapID number ID of the [DelveRecord](lua://DelveRecord).
---@field tier number?
---@field tierText string? Displayed tier, only if it's not a number (e.g. `??` in Nemesis Delves).
---@field story string? Name of the Story Variant, in the language of the client.
---@field bountiful boolean? `true` or `nil`.
---@field startedAt number Server time.
---@field finishedAt number Server time at which the Treasure Room was opened.
---@field duration number Seconds spent inside until then. Offline time is not included.
---@field joinedLate boolean? `true` if the Delve was already in progress when the tracking started, so `duration` is incomplete.
---@field labyrinth DelveRunLabyrinth? Only in the Labyrinth. `nil` for runs saved before it was tracked.
---@field week number? Server time at which the week of the completion started.
---@field deaths number Deaths of the player's character.
---@field players number The most players inside at once, including this one. Companions are not counted.
---@field playersAtEnd number Players inside at the completion.
---@field spec number? Specialization ID of the player.
---@field role string? Role of the player: `TANK`, `HEALER` or `DAMAGER`.
---@field companion number? [PlayerCompanionInfo](https://wago.tools/db2/PlayerCompanionInfo) ID: the companion in a particular season. Not accepted by `C_DelvesUI` functions.
---@field companionRole number? `Enum.CompanionRoleType`.
---@field combatCurio number? Spell ID.
---@field utilityCurio number? Spell ID.

--- The run in progress. Every field is `nil` when there is none.
---@class (exact) ActiveDelveRun
---@field mapID number?
---@field tier number?
---@field tierText string?
---@field story string?
---@field bountiful boolean?
---@field startedAt number?
---@field joinedLate boolean?
---@field deaths number?
---@field isDead boolean? Whether the last death is still not over, so it's not counted again after a reload.
---@field players number?
---@field duration number? Seconds spent inside before the last pause.
---@field pausedAt number? Server time of the last pause (reload, logout).
---@field stage number? Last seen scenario stage.
---@field scenarioID number? Scenario of that stage. A Labyrinth has several.
---@field labyrinth DelveRunLabyrinth?
---@field openChamber number? Scenario ID of the Labyrinth chamber that is not cleared yet.
---@field serverID number? ID of the instance, if the game provides it.

---@class (exact) DelveRunsCharacter
---@field name string
---@field realm string
---@field class string Locale-independent class name, e.g. `MAGE`.
---@field runs DelveRun[] From the oldest to the newest.

---@class (exact) DelveRunsSave
---@field version number Layout of the data. Increase it when the layout changes.
---@field characters table<string, DelveRunsCharacter> Keyed by the GUID of the character.

--- Account Save Data scheme
---@class (exact) DelveCompanionAccountData
---@field logsEnabled boolean Whether logs are enabled.
---@field delvesListInfoWidgetsEnabled boolean Delves tab: achievement widgets under buttons.
---@field trackingType WaypointTrackingType Type of tracking used to set waypoints to the Delves.
---@field inDelveWidgetEnabled boolean Whether [InDelveWidget](lua://InDelveWidget) is displayed.
---@field inDelveWidgetDisplayRule InDelveWidgetDisplayRule Where [InDelveWidget](lua://InDelveWidget) is displayed.
---@field inDelveWidgetLayout InDelveWidgetLayout How [InDelveWidget](lua://InDelveWidget) buttons are arranged.
---@field inDelveWidgetPoint InDelveWidgetPoint Anchor of [InDelveWidget](lua://InDelveWidget) in custom mode.
---@field inDelveWidgetScale number Scale of [InDelveWidget](lua://InDelveWidget), 1 being the default.
---@field minimapIconEnabled boolean Whether a minimap icon is enabled.
---@field displayStoryStatusInGossip boolean Whether to display Story Variant status in Delves' Gossip.
---@field delveAutoEnterEnabled boolean Whether to enter Delves automatically once Gossip is shown.
---@field delveAutoEnterTier number Delve Tier to enter.
---@field delveAutoEnterDelaySec number A delay in seconds before entering the Delve.
---@field delveAutoExitEnabled boolean Whether to exit Delves automatically once prompt popup is shown.
---@field dundunAutoSelectAbundant boolean Whether to automatically select Abundant option interacting with Dundun.
---@field dundunLesserRewardOption number The lesser option to select interacting with Dundun. 0 means no option is selected automatically.
---@field labyrinthAutoEnterChambers boolean Whether to enter a chamber in a Labyrinth automatically once the prompt popup is shown.
---@field uiSkinEnabled boolean Whether addon frames match a supported UI suite (ElvUI, EllesmereUI). Applied on reload.
---@field delveRuns DelveRunsSave Completed Delves of all characters. Use only through [RunHistory](lua://WeeklyStatsRunHistory).
Config.DEFAULT_ACCOUNT_DATA = {
    logsEnabled = false,
    delvesListInfoWidgetsEnabled = true,
    trackingType = DelveCompanion.Definitions.WaypointTrackingType.SuperTrack,
    inDelveWidgetEnabled = true,
    inDelveWidgetDisplayRule = DelveCompanion.Definitions.InDelveWidgetDisplayRule.left,
    inDelveWidgetLayout = DelveCompanion.Definitions.InDelveWidgetLayout.vertical,
    inDelveWidgetPoint = {},
    inDelveWidgetScale = 1,
    minimapIconEnabled = false,
    displayStoryStatusInGossip = true,
    delveAutoEnterEnabled = false,
    delveAutoEnterTier = 1,
    delveAutoEnterDelaySec = 3,
    delveAutoExitEnabled = false,
    dundunAutoSelectAbundant = false,
    dundunLesserRewardOption = 0,
    labyrinthAutoEnterChambers = false,
    uiSkinEnabled = false,
    delveRuns = {
        version = 1,
        characters = {}
    }
}

--- Saved weekly progress of [Gilded Stash](https://www.wowhead.com/spell=1216211/gilded-stash). Empty until retrieved.
---@class (exact) GildedStashSave
---@field updatedAt number? Server time of the last successful read.
---@field collected number? Number of stashes looted this week.
---@field max number? Weekly cap of stashes.
---@field tooltip string? Localized description displayed in the tooltip.

--- Character Save Data
---@class (exact) DelveCompanionCharacterData
---@field keysCapTooltipEnabled boolean Whether to display extra info in tooltips. Bad naming, affects all tooltips, not only Restored Coffer Key.
---@field ldbIconData {hide : boolean} Used by LDBIcon to keep parameters of the minimap icon.
---@field gildedStash GildedStashSave Weekly progress of Gilded Stash.
---@field activeDelveRun ActiveDelveRun The Delve in progress. Empty if there is none.
Config.DEFAULT_CHARACTER_DATA = {
    keysCapTooltipEnabled = true,
    ldbIconData = {
        hide = true
    },
    gildedStash = {},
    activeDelveRun = {}
}
--#endregion

---@type number Delves have been introduced in TWW. It's used in different frames to display relevant content depending on the selected expansion.
Config.DELVES_MIN_EXPANSION = LE_EXPANSION_WAR_WITHIN

--#region Delve-O-Bot

---@type number Item ID of [Delve-O-Bot 7001](https://www.wowhead.com/item=230850/delve-o-bot-7001).
Config.DELVE_O_BOT_ITEM_CODE = 230850

--- List of LE_EXPANSIONs Delve-O-Bot works with. Used to display the widget in the Delves tab.
---@type number[]
Config.DELVE_O_BOT_EXPANSIONS = {
    LE_EXPANSION_WAR_WITHIN,
    LE_EXPANSION_MIDNIGHT
}
--#endregion

--#region TWW legacy

---@type number Item ID of [Radiant Echo](https://www.wowhead.com/item=246771/radiant-echo).
Config.ECHO_ITEM_CODE = 246771
--#endregion

--#region Restored Coffer Key

---@type number Currency ID of [Restored Coffer Key](https://www.wowhead.com/currency=3028/restored-coffer-key).
Config.BOUNTIFUL_KEY_CURRENCY_CODE = 3028
---@type number Currency ID of [Coffer Key Shards](https://www.wowhead.com/currency=3310/coffer-key-shards).
Config.KEY_SHARDS_CURRENCY_CODE = 3310

---@type number Amount of [Coffer Key Shards](https://www.wowhead.com/item=236096/coffer-key-shard) required to assemble [Restored Coffer Key](https://www.wowhead.com/currency=3028/restored-coffer-key).
Config.SHARDS_FOR_KEY = 100

---@type number Item ID of [Bountiful Coffer](https://www.wowhead.com/item=254250/bountiful-coffer).
Config.BOUNTIFUL_COFFER_ITEM_CODE = 254250
--#endregion

---@type number Currency ID of [Voidlight Marl](https://www.wowhead.com/currency=3316/voidlight-marl).
Config.VOIDLIGHT_MARL_CURRENCY_CODE = 3316
---@type number Currency ID of [Undercoin](https://www.wowhead.com/currency=2803/undercoin).
Config.UNDERCOIN_CURRENCY_CODE = 2803
---@type number Currency ID of [Untainted Mana-Crystals](https://www.wowhead.com/currency=3356/untainted-mana-crystals).
Config.MANA_CRYSTALS_CURRENCY_CODE = 3356

---@type number Item ID of [L00T RAID-R Mini](https://www.wowhead.com/item=244193/l00t-raid-r-mini).
Config.LOOT_RADAR_ITEM_CODE = 244193
-- Config.LOOT_RADAR_ACTIVATED_SPELL = 1236623 -- USELESS at the moment. There is no buff or aura when the radar is active.

---@type number Item ID of a Nemesis lure. #SEASONAL
Config.NEMESIS_LURE = (not DelveCompanion.Variables.isPTR) and 275910 or 286630 -- Scalebound Herald's Flute

--#region Bounty Map.

---@type number Item ID of Bounty Map. #SEASONAL
Config.BOUNTY_MAP = (not DelveCompanion.Variables.isPTR) and 274374 or 286013 -- Trovehunter's Bounty

---@type number Spell ID of the active Bounty Map.
Config.BOUNTY_ACTIVATED_SPELL = 1254631 -- Trovehunter's Bounty

---@type number Weekly cap of maps (per character).
Config.BOUNTY_MAP_MAX_PER_WEEK = 1
---@type number Quest ID used to track whether player has looted Bounty Map during the week.
Config.BOUNTY_MAP_QUEST = 86371
--#endregion

--#region Gilded Stash

---@type number[] UIWidget IDs of [Gilded Stash](https://wago.tools/db2/UiWidget). Different Delves use different widgets which are available depending on zone. But all of them display the same information. #SEASONAL
Config.GILDED_STASH_UI_WIDGET_IDS = {
    7591,
    8227,
    8387
}

---@type number Spell ID of [Gilded Stash](https://www.wowhead.com/spell=1216211/gilded-stash).
Config.GILDED_STASH_SPELL_CODE = 1216211

---@type number Level required to unlock Gilded Stash reward.
Config.GILDED_STASH_JOURNEY_LEVEL_REQUIRED = 4

---@type number Number of Crests acquired from Gilded Stash.
Config.GILDED_STASH_MYTH_CRESTS = 5
--#endregion

--#region #SEASONAL modifiers

---@type number Spell ID of [Nemesis Strongbox](https://www.wowhead.com/spell=1270179/nemesis-strongbox).
Config.AFFIX_NEMESIS_SPELL_CODE = 1270179

---@type number Spell ID of [Dundun](https://www.wowhead.com/spell=1299672/dundun).
Config.AFFIX_DUNDUN_SPELL_CODE = 1299672

---@class (exact) DundunLesserOptionId
---@field abundant number Increase rewards in the Delve's Treasure Room.
---@field none number Do not select Lesser options.
---@field undercoin number [Undercoin](https://www.wowhead.com/currency=2803/undercoin).
---@field voidlightMarl number [Voidlight Marl](https://www.wowhead.com/currency=3316/voidlight-marl).
---@field valeeraExp number Valeera's Experience
---@field decor number Housing Decor
Config.AFFIX_DUNDUN_OPTION_IDS = {
    abundant = 140123,
    none = 0,
    undercoin = 140126,
    voidlightMarl = 140496,
    valeeraExp = 140495,
    decor = 140513
}
--#endregion

---@type table<number, number> Quest ID required to unlock a Companion.
--- Grouped by LE_EXPANSION enum.
Config.COMPANION_UNLOCK_QUEST = {
    [LE_EXPANSION_WAR_WITHIN] = 78464,
    [LE_EXPANSION_MIDNIGHT] = 86636
}

--#region Delves data

---@type table<number, number> [uiMapID](https://warcraft.wiki.gg/wiki/UiMapID) of continents with delves.
--- Grouped by LE_EXPANSION enum.
Config.DELVE_CONTINENTS = {
    [LE_EXPANSION_WAR_WITHIN] = 2274, -- Khaz Algar
    [LE_EXPANSION_MIDNIGHT] = 2537    -- Quel'Thalas
}

---@type table<number, number[]> List of [uiMapIDs](https://warcraft.wiki.gg/wiki/UiMapID) which contain Delves.
--- Grouped by LE_EXPANSION enum. Controls display order of zones in the list.
Config.DELVE_MAPS = {
    [LE_EXPANSION_WAR_WITHIN] = {
        2371, -- K`aresh
        2346, -- Undermine
        2248, -- Isle of Dorn
        2214, -- The Ringing Deeps
        2215, -- Hallowfall
        2255, -- Azj-Kahet
    },
    [LE_EXPANSION_MIDNIGHT] = {
        -- 2587, -- The Mantle Vault
        -- 2393, -- Silvermoon City
        2512, -- The Coiled Isle
        2395, -- Eversong Woods
        2405, -- Voidstorm
        2413, -- Harandar
        2437, -- Zul'Aman
        2424, -- Isle of Quel'Danas
    }
}

-- TODO: Remove after 12.2 release.
if DelveCompanion.Variables.isPTR then
    table.insert(Config.DELVE_MAPS[LE_EXPANSION_MIDNIGHT], 1, 2587)
end
table.insert(Config.DELVE_MAPS[LE_EXPANSION_MIDNIGHT], DelveCompanion.Variables.isPTR and 2 or 7, 2393)

---@class (exact) DelveConfigAchievements
---@field story number?
---@field chest number?
---@field bossSolo number?

---@class (exact) DelveConfigNemesisInfo
---@field isCurrentSeason boolean
---@field delveTooltipLine string

---@class (exact) DelveConfigLabyrinthInfo
---@field isAvailable boolean

--- Table with Delve parameters.
---@class (exact) DelveConfig
---@field uiMapID number Delve [uiMapID](https://warcraft.wiki.gg/wiki/UiMapID).
---@field poiIDs {regular: number, bountiful: number?, continent: number?} Delve [areaPoiIDs](https://wago.tools/db2/areapoi). `continent`: a separate POI displaying the Bountiful Delve on the continent map (since Midnight).
---@field atlasBgID string [AtlasID](https://warcraft.wiki.gg/wiki/AtlasID) used to get Delve's background texture. These are grouped into separate atlases for major patches.
---@field achievements DelveConfigAchievements Achievement IDs related to the Delve.
---@field coordinates MapCoord? Delve entrance coordinates. Used primarly for Boss Delves and non-Blizzard waypoints (e.g. TomTom).
---@field nemesisInfo DelveConfigNemesisInfo?
---@field labyrinthInfo DelveConfigLabyrinthInfo?

---@type table<number, DelveConfig[]> Table of all Delves in the game and their parameters.
--- Grouped by LE_EXPANSION enum.
Config.DELVES_CONFIG = {
    [LE_EXPANSION_WAR_WITHIN] = {
        -- Earthcrawl Mines
        {
            uiMapID = 2269,
            poiIDs = {
                regular = 7863,
                bountiful = 7787
            },
            atlasBgID = "delve-entrance-background-earthcrawl-mines",
            achievements = {
                chest = 40806,
                story = 40527
            }
        },
        -- Fungal Folly
        {
            uiMapID = 2249,
            poiIDs = {
                regular = 7864,
                bountiful = 7779
            },
            atlasBgID = "delve-entrance-background-fungal-folly",
            achievements = {
                chest = 40803,
                story = 40525
            }
        },
        -- Kriegval's Rest
        {
            uiMapID = 2250,
            poiIDs = {
                regular = 7865,
                bountiful = 7781
            },
            atlasBgID = "delve-entrance-background-kriegvals-rest",
            achievements = {
                chest = 40807,
                story = 40526
            }
        },
        -- The Waterworks
        {
            uiMapID = 2251,
            poiIDs = {
                regular = 7866,
                bountiful = 7782
            },
            atlasBgID = "delve-entrance-background-the-waterworks",
            achievements = {
                chest = 40816,
                story = 40528
            }
        },
        -- The Dread Pit
        {
            uiMapID = 2302,
            poiIDs = {
                regular = 7867,
                bountiful = 7788
            },
            atlasBgID = "delve-entrance-background-the-dread-pit",
            achievements = {
                chest = 40812,
                story = 40529
            }
        },
        -- Excavation Site 9
        {
            uiMapID = 2396,
            poiIDs = {
                regular = 8143,
                bountiful = 8181
            },
            atlasBgID = "delve-entrance-background-the-undermine",
            achievements = {
                chest = 41100,
                story = 41098
            }
        },
        -- The Sinkhole
        {
            uiMapID = 2300,
            poiIDs = {
                regular = 7870,
                bountiful = 7783
            },
            atlasBgID = "delve-entrance-background-the-sinkhole",
            achievements = {
                chest = 40813,
                story = 40532
            }
        },
        -- Nightfall Sanctum
        {
            uiMapID = 2277,
            poiIDs = {
                regular = 7868,
                bountiful = 7785
            },
            atlasBgID = "delve-entrance-background-nightfall-sanctum",
            achievements = {
                chest = 40809,
                story = 40530
            }
        },
        -- Mycomancer Cavern
        {
            uiMapID = 2312,
            poiIDs = {
                regular = 7869,
                bountiful = 7780
            },
            atlasBgID = "delve-entrance-background-mycomancer-cavern",
            achievements = {
                chest = 40808,
                story = 40531
            }
        },
        -- Skittering Breach
        {
            uiMapID = 2310,
            poiIDs = {
                regular = 7871,
                bountiful = 7789
            },
            atlasBgID = "delve-entrance-background-skittering-breach",
            achievements = {
                chest = 40810,
                story = 40533
            }
        },
        -- The Spiral Weave
        {
            uiMapID = 2313,
            poiIDs = {
                regular = 7874,
                bountiful = 7790
            },
            atlasBgID = "delve-entrance-background-the-spiral-weave",
            achievements = {
                chest = 40814,
                story = 40536
            }
        },
        -- The Underkeep
        {
            uiMapID = 2299,
            poiIDs = {
                regular = 7872,
                bountiful = 7786
            },
            atlasBgID = "delve-entrance-background-the-underkeep",
            achievements = {
                chest = 40815,
                story = 40534
            }
        },
        -- Tak-Rethan Abyss
        {
            uiMapID = 2259,
            poiIDs = {
                regular = 7873,
                bountiful = 7784
            },
            atlasBgID = "delve-entrance-background-tak-rethan-abyss",
            achievements = {
                chest = 40811,
                story = 40535
            }
        },
        -- Sidestreet Sluice
        {
            uiMapID = 2420,
            poiIDs = {
                regular = 8140,
                bountiful = 8246
            },
            atlasBgID = "delves-entrance-background-sewers",
            achievements = {
                chest = 41101,
                story = 41099
            }
        },
        -- Archival Assault
        {
            uiMapID = 2452,
            poiIDs = {
                regular = 8274,
                bountiful = 8273
            },
            atlasBgID = "delve-entrance-background-Archival-Assault",
            achievements = {
                chest = 42679,
                story = 42771
            }
        },
        -- Zekvir's Lair
        {
            uiMapID = 2348,
            poiIDs = {
                regular = 7875
            },
            coordinates = {
                x = 32.74,
                y = 76.87
            },
            atlasBgID = "delve-entrance-background-zekvirs-lair",
            achievements = {
                bossSolo = 40433
            },
            nemesisInfo = {
                isCurrentSeason = IsInRange((select(4, GetBuildInfo())), 110002, 110100),
                delveTooltipLine = DelveCompanion.Lockit.UI_DELVE_INSTANCE_BUTTON_TOOLTIP_NEMESIS_TWW_S1
            }
        },
        -- Demolition Dome
        {
            uiMapID = 2425,
            poiIDs = {
                regular = 8142
            },
            coordinates = {
                x = 50.43,
                y = 11.82
            },
            atlasBgID = "delve-entrance-background-goblin-boss",
            achievements = {
                bossSolo = 41210
            },
            nemesisInfo = {
                isCurrentSeason = IsInRange((select(4, GetBuildInfo())), 11010, 110200),
                delveTooltipLine = DelveCompanion.Lockit.UI_DELVE_INSTANCE_BUTTON_TOOLTIP_NEMESIS_TWW_S2
            }
        },
        -- Voidrazor Sanctuary
        {
            uiMapID = 2484,
            poiIDs = {
                regular = 8323
            },
            coordinates = {
                x = 64.34,
                y = 78.62
            },
            atlasBgID = "delve-entrance-background-Voidrazor-Sanctuary",
            achievements = {
                bossSolo = 42190
            },
            nemesisInfo = {
                isCurrentSeason = IsInRange((select(4, GetBuildInfo())), 110200, 120000),
                delveTooltipLine = DelveCompanion.Lockit.UI_DELVE_INSTANCE_BUTTON_TOOLTIP_NEMESIS_TWW_S3
            }
        }
    },
    [LE_EXPANSION_MIDNIGHT] = {
        -- Gulf of Memory
        {
            uiMapID = 2505,
            poiIDs = {
                regular = 8435,
                bountiful = 8436,
                continent = 8668
            },
            atlasBgID = "delve-entrance-background-gulf-of-memory",
            achievements = {
                chest = 61898,
                story = 61731
            }
        },
        -- Parhelion Plaza
        {
            uiMapID = 2545,
            poiIDs = {
                regular = 8427,
                bountiful = 8428,
                continent = 8665
            },
            atlasBgID = "delve-entrance-background-parhelion-plaza",
            achievements = {
                chest = 61893,
                story = 61725
            }
        },
        -- Atal'Aman
        {
            uiMapID = 2535,
            poiIDs = {
                regular = 8443,
                bountiful = 8444,
                continent = 8677
            },
            atlasBgID = "delve-entrance-background-atal-aman",
            achievements = {
                chest = 61863,
                story = 61729
            }
        },
        -- Collegiate Calamity
        {
            uiMapID = 2577,
            poiIDs = {
                regular = 8425,
                bountiful = 8426,
                continent = 8670
            },
            atlasBgID = "delve-entrance-background-collegiate-calamity",
            achievements = {
                chest = 61894,
                story = 61726
            }
        },
        -- Shadowguard Point
        {
            uiMapID = 2506,
            poiIDs = {
                regular = 8431,
                bountiful = 8432,
                continent = 8666
            },
            atlasBgID = "delve-entrance-background-shadowguard-point",
            achievements = {
                chest = 61900,
                story = 61733
            }
        },
        -- The Grudge Pit
        {
            uiMapID = 2510,
            poiIDs = {
                regular = 8433,
                bountiful = 8434,
                continent = 8669
            },
            atlasBgID = "delve-entrance-background-the-grudge-pit",
            achievements = {
                chest = 61897,
                story = 61724
            }
        },
        -- Twilight Crypts
        {
            uiMapID = 2503,
            poiIDs = {
                regular = 8441,
                bountiful = 8442,
                continent = 8678
            },
            atlasBgID = "delve-entrance-background-twilight-crypts",
            achievements = {
                chest = 61896,
                story = 61730
            }
        },
        -- Shadow Enclave
        {
            uiMapID = 2502,
            poiIDs = {
                regular = 8437,
                bountiful = 8438,
                continent = 8673
            },
            atlasBgID = "delve-entrance-background-the-shadow-enclave",
            achievements = {
                chest = 61892,
                story = 61727
            }
        },
        -- The Darkway
        {
            uiMapID = 2525,
            poiIDs = {
                regular = 8439,
                bountiful = 8440,
                continent = 8674
            },
            atlasBgID = "delve-entrance-background-the-darkway",
            achievements = {
                chest = 61895,
                story = 61728
            }
        },
        -- Sunkiller Sanctum
        {
            uiMapID = 2528,
            poiIDs = {
                regular = 8429,
                bountiful = 8430,
                continent = 8667
            },
            atlasBgID = "delve-entrance-background-sunkiller-sanctum",
            achievements = {
                chest = 61899,
                story = 61732
            }
        },
        -- Torment's Rise
        {
            uiMapID = 2507,
            poiIDs = {
                regular = 8445
            },
            coordinates = {
                x = 61.17,
                y = 71.6
            },
            atlasBgID = "delve-entrance-background-torments-rise",
            achievements = {
                bossSolo = 61799
            },
            nemesisInfo = {
                isCurrentSeason = IsInRange((select(4, GetBuildInfo())), 120000, 120100),
                delveTooltipLine = DelveCompanion.Lockit.UI_DELVE_INSTANCE_BUTTON_TOOLTIP_NEMESIS_MIDNIGHT_S1
            }
        },
        -- Gnarldor Isle
        {
            uiMapID = 2635,
            poiIDs = {
                regular = 8761,
                bountiful = 8760,
                continent = 8759
            },
            atlasBgID = "delve-entrance-background-ulatek02",
            achievements = {
                chest = 63170,
                story = 63437
            }
        },
        -- The Ring of Glory
        {
            uiMapID = 2633,
            poiIDs = {
                regular = 8764,
                bountiful = 8763,
                continent = 8762
            },
            atlasBgID = "delve-entrance-background-ulatek01",
            achievements = {
                chest = 63171,
                story = 63436
            }
        },
        -- Venomfall Deeps
        {
            uiMapID = 2634,
            poiIDs = {
                regular = 8779
            },
            coordinates = {
                x = 51.2,
                y = 32
            },
            atlasBgID = "delve-entrance-background-nemesis",
            achievements = {
                bossSolo = 63333
            },
            nemesisInfo = {
                isCurrentSeason = IsInRange((select(4, GetBuildInfo())), 120100, 120200),
                delveTooltipLine = DelveCompanion.Lockit.UI_DELVE_INSTANCE_BUTTON_TOOLTIP_NEMESIS_MIDNIGHT_S2
            }
        },
        -- The Labyrinth of Kindo'jan
        {
            uiMapID = 2647,
            poiIDs = {
                regular = 9036,
                bountiful = 9035,
                continent = 9037
            },
            coordinates = {
                x = 62.5,
                y = 72.4
            },
            atlasBgID = "delve-entrance-background-labyrinth",
            achievements = {
                chest = 63717,
                bossSolo = 63715
            },
            labyrinthInfo = {
                isAvailable = true
            }
        },
    }
}

if DelveCompanion.Variables.isPTR then
    local list = Config.DELVES_CONFIG[LE_EXPANSION_MIDNIGHT]
    table.insert(list, #list + 1,
        -- Coreway Descent
        {
            uiMapID = 2728,
            poiIDs = {
                regular = 8817,
                bountiful = 9018,
                continent = 9019
            },
            atlasBgID = "delve-entrance-background-coreway-descent",
            achievements = {
                chest = 64379,
                story = 64452
            }
        }
    )
    table.insert(list, #list + 1,
        -- The Letting Chamber
        {
            uiMapID = 2727,
            poiIDs = {
                regular = 9041
            },
            coordinates = {
                x = 58.7,
                y = 61.6
            },
            atlasBgID = "delve-entrance-background-letting-chamber",
            achievements = {
                bossSolo = 64457
            },
            nemesisInfo = {
                isCurrentSeason = IsInRange((select(4, GetBuildInfo())), 120200, 130000),
                delveTooltipLine = DelveCompanion.Lockit.UI_DELVE_INSTANCE_BUTTON_TOOLTIP_NEMESIS_MIDNIGHT_S3
            }
        }
    )
end

--#endregion

---@type table<UpgradeTrackType, number> #SEASONAL
Config.UPGRADE_CRESTS = {
    [DelveCompanion.Definitions.UpgradeTrackType.adventurer] = 3596,
    [DelveCompanion.Definitions.UpgradeTrackType.veteran] = 3604,
    [DelveCompanion.Definitions.UpgradeTrackType.champion] = 3598,
    [DelveCompanion.Definitions.UpgradeTrackType.hero] = 3600,
    [DelveCompanion.Definitions.UpgradeTrackType.myth] = 3602
}

if not DelveCompanion.Variables.isPTR then
    Config.UPGRADE_CRESTS = {
        [DelveCompanion.Definitions.UpgradeTrackType.adventurer] = 3437,
        [DelveCompanion.Definitions.UpgradeTrackType.veteran] = 3443,
        [DelveCompanion.Definitions.UpgradeTrackType.champion] = 3444,
        [DelveCompanion.Definitions.UpgradeTrackType.hero] = 3445,
        [DelveCompanion.Definitions.UpgradeTrackType.myth] = 3441
    }
end

--#region Delves Loot

--- Table to assign a color depending on ilvl.
---@class (exact) LootRarity
---@field from number Left value of the range, inclusive.
---@field to number Right value of the range, inclusive.
---@field quality Enum.ItemQuality Quality required to get its color (to tolerate Color Overrides).

---@type LootRarity[] #SEASONAL
Config.LOOT_RARITY = {
    [1] = {
        from = 266,
        to = 279,
        quality = Enum.ItemQuality.Rare
    },
    [2] = {
        from = 279,
        to = 289,
        quality = Enum.ItemQuality.Epic
    },
    [3] = {
        from = 289,
        to = 305,
        quality = Enum.ItemQuality.Legendary
    },
    [4] = {
        from = 305,
        to = 999,
        quality = Enum.ItemQuality.Artifact
    }
}

---@class (exact) DelveLootCrestsData
---@field track UpgradeTrackType
---@field count number

---@class (exact) DelveLootData
---@field itemLevel number?
---@field crests DelveLootCrestsData[]?

--- Table with Delve Loot information
---@class (exact) DelveLootInfo
---@field bountiful DelveLootData? Loot player gets opening [Bountiful Coffer](https://www.wowhead.com/item=228942/bountiful-coffer) completing the corresponding Delve Tier.
---@field gildedStash DelveLootData? Loot player gets opening Gilded Stash. Can be nil because appears on Tier 11 only.
---@field nemesis DelveLootData? Loot player gets from the [Nemesis Strongbox](https://www.wowhead.com/spell=1270179/nemesis-strongbox). Can be nil because provides only crests info at the moment. And they are not granted on some tiers.
---@field map DelveLootData? Loot player gets from the Bounty Map chest completing the corresponding Delve Tier. Can be nil because Bounty Map reward is unavailable for some tiers.
---@field vault DelveLootData? Loot player gets from the Great Vault completing the corresponding Delve Tier.

--- Indexed table of Delves Loot information (index = Tier). #SEASONAL
---@type DelveLootInfo[]
Config.DELVES_LOOT_INFO_DATA = {
    [1] = {
        vault = {
            itemLevel = 269
        }
    },
    [2] = {
        vault = {
            itemLevel = 272
        }
    },
    [3] = {
        vault = {
            itemLevel = 276
        }
    },
    [4] = {
        bountiful = {
            itemLevel = 276,
            crests = {
                {
                    track = DelveCompanion.Definitions.UpgradeTrackType.adventurer,
                    count = 5
                }
            }
        },
        map = {
            itemLevel = 282,
            crests = {
                {
                    track = DelveCompanion.Definitions.UpgradeTrackType.veteran,
                    count = 8
                }
            }
        },
        vault = {
            itemLevel = 279
        }
    },
    [5] = {
        bountiful = {
            itemLevel = 279,
            crests = {
                {
                    track = DelveCompanion.Definitions.UpgradeTrackType.veteran,
                    count = 5
                }
            }
        },
        map = {
            itemLevel = 289,
            crests = {
                {
                    track = DelveCompanion.Definitions.UpgradeTrackType.veteran,
                    count = 16
                }
            }
        },
        vault = {
            itemLevel = 282
        }
    },
    [6] = {
        bountiful = {
            itemLevel = 282,
            crests = {
                {
                    track = DelveCompanion.Definitions.UpgradeTrackType.veteran,
                    count = 10
                }
            }
        },
        map = {
            itemLevel = 292,
            crests = {
                {
                    track = DelveCompanion.Definitions.UpgradeTrackType.champion,
                    count = 8
                }
            }
        },
        vault = {
            itemLevel = 285
        }
    },
    [7] = {
        bountiful = {
            itemLevel = 292,
            crests = {
                {
                    track = DelveCompanion.Definitions.UpgradeTrackType.champion,
                    count = 4
                }
            }
        },
        map = {
            itemLevel = 295,
            crests = {
                {
                    track = DelveCompanion.Definitions.UpgradeTrackType.champion,
                    count = 16
                }
            }
        },
        vault = {
            itemLevel = 289
        }
    },
    [8] = {
        bountiful = {
            itemLevel = 295,
            crests = {
                {
                    track = DelveCompanion.Definitions.UpgradeTrackType.champion,
                    count = 6
                }
            }
        },
        nemesis = {
            crests = {
                {
                    track = DelveCompanion.Definitions.UpgradeTrackType.champion,
                    count = 5
                }
            }
        },
        map = {
            itemLevel = 305,
            crests = {
                {
                    track = DelveCompanion.Definitions.UpgradeTrackType.hero,
                    count = 14
                }
            }
        },
        vault = {
            itemLevel = 305
        }
    },
    [9] = {
        bountiful = {
            itemLevel = 295,
            crests = {
                {
                    track = DelveCompanion.Definitions.UpgradeTrackType.champion,
                    count = 8
                }
            }
        },
        nemesis = {
            crests = {
                {
                    track = DelveCompanion.Definitions.UpgradeTrackType.champion,
                    count = 5
                }
            }
        },
        map = {
            itemLevel = 305,
            crests = {
                {
                    track = DelveCompanion.Definitions.UpgradeTrackType.hero,
                    count = 16
                }
            }
        },
        vault = {
            itemLevel = 305
        }
    },
    [10] = {
        bountiful = {
            itemLevel = 295,
            crests = {
                {
                    track = DelveCompanion.Definitions.UpgradeTrackType.champion,
                    count = 10
                }
            }
        },
        nemesis = {
            crests = {
                {
                    track = DelveCompanion.Definitions.UpgradeTrackType.hero,
                    count = 5
                }
            }
        },
        map = {
            itemLevel = 305,
            crests = {
                {
                    track = DelveCompanion.Definitions.UpgradeTrackType.hero,
                    count = 18
                }
            }
        },
        vault = {
            itemLevel = 305
        }
    },
    [11] = {
        bountiful = {
            itemLevel = 295,
            crests = {
                {
                    track = DelveCompanion.Definitions.UpgradeTrackType.hero,
                    count = 5
                }
            }
        },
        nemesis = {
            crests = {
                {
                    track = DelveCompanion.Definitions.UpgradeTrackType.hero,
                    count = 5
                }
            }
        },
        gildedStash = {
            crests = {
                {
                    track = DelveCompanion.Definitions.UpgradeTrackType.hero,
                    count = 10
                },

                {
                    track = DelveCompanion.Definitions.UpgradeTrackType.myth,
                    count = 5
                }
            }
        },
        map = {
            itemLevel = 305,
            crests = {
                {
                    track = DelveCompanion.Definitions.UpgradeTrackType.hero,
                    count = 20
                }
            }
        },
        vault = {
            itemLevel = 305
        }
    }
}

--#endregion
