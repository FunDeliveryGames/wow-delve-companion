# Change Log

## [2026.12.2] - 26 December 2026
- Update localization.
- Initial preparations for 12.2.
- Fixed a few issues that might appear from time to time.

## [2026.12.1] - 04 December 2026
- **Dundun Automation**: Add a new option to select Dundun rewards automatically. The Abundant reward is always selected with this feature eneabled. The Lesser reward is optional, it can be selected anytime depending on your needs.
    - It's **__disabled__** by default. It can be toggled in the addon options.
- Fixed an issue when some buttons in `InDelveWidget` may not appear.
- Fixed `IsUserOAuthed` error in Options.

## [2026.11.4] - 29 November 2026
- Fixed Logger error.

## [2026.11.3] - 29 November 2026
- **QoL**: Add a toggle to enable Auto Enter Labyrinth Chambers feature. It's displayed in the corresponding prompt window.
- Update localization.

## [2026.11.2] - 15 November 2026
- **The Labyrinth**: Add a new option to auto enter chambers when the corresponding prompt is shown.
    - It's **__disabled__** by default. It can be toggled in the addon options.
- **Widget In Delves**: Add a new button to /target and /ping Dundun.
    - It's shown only in Bountiful Delves.
    - It relies on Dundun name. Presumably, should work fine with any language. Please let me know if you encounter any issues with it.
- Support **ElvUI** and **EllesmereUI**: the addon's windows, tabs, buttons and icons now match the UI AddOn's style.
    - It follows the UI AddOn's own skin toggles (e.g. ElvUI's Encounter Journal skin, EllesmereUI's Third-Party Addons list).
    - It can be turned off in the addon options (**Match UI AddOn Style**). Takes effect after reloading the UI.
    - Note: As there are myriads of possible custom UI skins, issues or inconsistency may appear. The current support is based on the default parameters of these UI AddOns. Any feedback is highly appreciated, so I can tweak and improve support.
    - Also, if you use any other UI AddOn, please share its name, I'll explore whether it can also be supported.
- Update localization.
- Fixed Gilded Stash widget being missed in The Labyrinth encounter window.

## [2026.11.1] - 10 November 2026
- Add The Labyrinth of Kindo'jan to the Delves list.
- Display the Widget in The Labyrinth.
- Fixed minor issues.

## [2026.09.1] - 06 September 2026
- Introduce an option to confirm the Delve Exit prompt automatically.
    - It's **__disabled__** by default. It can be toggled in the addon options.
    - There is an additional toggle in the window displayed entering a Delve. It can be used to quickly toggle the option.
- **Widget In Delves**: Add a new option to change widget size.
- **QoL**: Improve how the Custom position of the **Widget In Delves** is saved (thanks to `AndyMM22` for the contribution).
    - Now, it should be persistent between characters and layouts and should not be reset after restart.
    - The widget is displayed opening the addon options outside of the Delves. So you can tweak its position any time.
    - There is also a button to reset the Custom position if the widget gets lost.
- Update localization.

## [2026.08.1] - 07 August 2026
- Display Delve-O-Bot widget in the Delves list and Delves Encounter window for Midnight expansion.
    - Note: Delves Journey **Level 7** is required to get an upgrade for the toy.
- More 12.1 tweaks and fixes.

## [2026.07.1] - 12 July 2026
- **QoL**: Improve Delves Loot Info window. It now includes Crests and extra tips on related mechanics.
- **QoL**: Gilded Stash widget will display a visual indication if the required Journey level has not been reached.
- Fixed a few errors that may happen switching tabs in the Adventure Guide.
- 12.1 preparations.

## [2026.06.1] - 10 June 2026
- Attemp to fix secret values error caused by the addon.
- Locale tweak for zhCN.

## [2026.05.1] - 12 May 2026
- **QoL**: Display information about available Slash Commands in AddOn Options.
- ToC for 12.0.7.

## [2026.04.3] - 28 April 2026
- Fix Auto Enter feature after 12.0.5 update.
- AddOn now tolerates Color Overrides for item qualities set in Game Options. E.g. Loot Info will display proper colours instead of generic ones.

## [2026.04.2] - 19 April 2026
- Improve Auto Enter checkbox in the window displayed entering a Delve. Now, it will display the Tier selected in AddOn Options to avoid disambiguation.
- Disabled all tooltip modifications as an attempt to fix the annoying `MoneyFrame` taint issue. I do hope that it's the fix...
- Update localization.

## [2026.04.1] - 06 April 2026
- Introduce an option to enter a Delve automatically reaching its entrance.
    - It's **__disabled__** by default. It can be toggled in the addon options.
    - There is an additional toggle in the window displayed entering a Delve. It can be used to quickly toggle the auto entering.
- Highlight whether the active Story Variant has been completed or not (required for Delve Loremaster achievements) in the window displayed entering a Delve.
    - It's **__enabled__** by default. It can be toggled in the addon options.
- **Loot Info**: Add a button to open a window with information about item levels gained from different Delve rewards directly from the window displayed entering a Delve.
- Embed LibStub to prevent related errors.

## [2026.03.3] - 28 March 2026
- Update localization.
- Workaround for errors which may occur while in combat or in the instanced content (Dungeons, Raids, etc.).
- Fix more secret values issues.

## [2026.03.2] - 15 March 2026
- Add a minimap icon for the addon.
    - It's **__disabled__** by default. It can be toggled in the addon options.
    - Clicking the icon opens the current season Delves encounter in the Adventure Guide.
- Add slash commands (`/delvecompanion`, `/delvecomp`, `/delves`).
    - All of them opens the current season Delves encounter in the Adventure Guide (the same behaviour as clicking the minimap icon).
- Fixed an error occurred when interacting with the book next to Valeera in Silvermoon City.
- Update localization.

## [2026.03.1] - 03 March 2026
- **Loot Info**: Add a button to open a window with information about item levels gained from different Delve rewards.
- Behind the scenes changes to support the full release of Midnight and TWW legacy.
- Fixed an issue when Brann's abilities might be shown instead of Valeera's ones in the Journey window.
- Attemp to fix secret values error caused by the addon.

## [2026.02.7] - 27 February 2026
- Fixed an issue with the Widget In Delves appearing outside Delves.
- **QoL**: Delves tab in Adventure Guide is placed before Dungeons.
- **Localization**: Update translations.

## [2026.02.6] - 24 February 2026
- **Localization**: Update translations.

## [2026.02.5] - 18 February 2026
- **Widget In Delves**: Add more options to customise the widget.
    - Change widget position on the screen.
    - Change buttons arrangement (vertical or horizontal).

## [2026.02.4] - 07 February 2026
- Fixed logs spamming.

## [2026.02.3] - 07 February 2026
- Attempt to fix an issue with the widget outside Delves (in dungeons, during other scenarios).
- **Localization**: Update `Simplified Chinese` translation.

## [2026.02.2] - 01 February 2026
- Fixed: Info Widgets on the Delves tab were displayed ignoring the corresponding option toggle.
- **QOL**: Delves tab visual improvements when Info Widgets are hidden.
- **Localization**: Update `Traditional Chinese` and `Russian` translations.

## [2026.02.1] - 01 February 2026
- Introduce a new widget that is displayed inside a Delve. It serves as a remainder and a quick-cast menu for the Bounty Map, Nemesis Lure, and more.
- QoL: Nemesis Delves on the Delves tab now have additional visual elements and info in tooltips.

## [2026.01.3] - 26 January 2026
- Return Gilded Stash progress.

## [2026.01.2] - 22 January 2026
- Tweak Delves Encounter to properly display Consumables depending on the expansion and account progress.

## [2026.01.1] - 19 January 2026
- Prepare addon to Midnight.
- Add expansion selector to the Delves tab to switch between TWW and Midnight Delves.
- Display Companion configuration widget, active Bountiful Delves, and Consumables in a new Delves Encounter window on the Journeys tab.

## [0.9.4] - 30 November 2025
- Fixed broken tabs for the retail 11.2.5.

## [0.9.3] - 29 November 2025
- Add support for the 11.2.7 game update.

## [0.9.2] - 08 October 2025
- Add support for the 11.2.5 game update.

## [0.9.1] - 25 August 2025
- **QoL**: Add tracking of Weekly Caches which contain [Coffer Key Shards](https://www.wowhead.com/item=245653/coffer-key-shard). Their tooltips will display amount of shards that can be obtained that week.
- **Localization**: Add `Spanish` translation (thanks to `Romanv` for contribution).
- Fixed displaying of story variants which are not part of the corresponding achievements as `Not Completed`.

## [0.9] - 04 August 2025
- Add support for the 11.2 game update.
- **QoL**: Track the active Story Variant for each Delve (thanks Blizzard for providing this information eventually).
    - It's displayed in a tooltip hovering over a Delve button (both in **Delves Tab** and **Delves UI**).
    - The tooltip also highlights whether this variant has been completed in the corresponding achievement or not.
- **Delves Tab**:  If the active Story Variant hasn't been completed yet, there is an orange exclamation mark on the corresponding Delve button.
- Updated consumables and Caches for Season 3. Note:
    - In Season 3, only Caches for Weekly Quests and Ka'Resh activities contain [Restored Coffer Keys](https://www.wowhead.com/currency=3028/restored-coffer-key).
    - Caches for activities of old zones (e.g. Theater Troupe) contain [Coffer Key Shards](https://www.wowhead.com/item=245653/coffer-key-shard) instead (the same limit, 4 per week). The AddOn doesn't track such Caches at the moment.
- Removed the `Overcharged` modifier due to it being inactive in Season 3.
- **MapPinEnhanced support**: Introduce support of `MapPinEnhanced` waypoints (by default: disabled). It can be turned on in the AddOn Settings.
    - At the moment, `MapPinEnhanced` API doesn't provide an option to remove created pins from other addons. Please use `MapPinEnhanced` directly to remove the created pins.

## [0.8] - 13 June 2025
- **Delves Tab**: Add displaying of the `Overcharged Delves`: a corresponding image will be shown if a Delve is currently `Overcharged`.
- **Delves UI**: Add a button to access `Overcharged Titan Console` talent tree.

## [0.7.1] - 12 May 2025
- **Localization**: Update addon translations (`Russian`, `German`, and `Simplified Chinese`).

## [0.7] - 10 May 2025
- **Delves UI**: [Coffer Key Shards](https://www.wowhead.com/item=236096/coffer-key-shard) and [Delver's Bounty](https://www.wowhead.com/item=233071/delvers-bounty) can now be used directly from the Overview section by clicking on the corresponding icons.
- **QoL**: Introduce a widget to use [Delve-O-Bot 7001](https://www.wowhead.com/item=230850/delve-o-bot-7001) from Delves list and Delves UI.
- **Localization**: Add `German` translation (thanks to `Dionys` for contribution).
- Sharing made easy: Added copy-to-clipboard buttons for addon platform links, available under `Options → AddOns tab → Delve Companion`.

## [0.6.1] - 05 May 2025
- **Localization**: Update `Traditional Chinese` and `Russian` translations.

## [0.6] - 03 May 2025
- **Delves UI**: Introduce Companion's `Configuration Widget`. It allows to check and adjust Companion's specialization and abilities without opening an extra window.
    - The widget has 2 layouts: `Horizontal` and `Vertical`. Refer to the addon settings to switch between them.
    - The widget can also be hidden at all from the settings.
- **Delves UI**: Add a progress bar to track Companion's current level and progress towards the next one.
- **Delves UI**: Add adaptive visuals for consumables to convey their emphasis or state (_e.g., [Delver's Bounty](https://www.wowhead.com/item=233071/delvers-bounty) icon will be desaturated if it has been looted and used this week_).
- Addon settings have been updated offering modifications without reloading the UI.
- Addon architecture has been completely overhauled. Scripts have been covered with the documentation.

## [0.5.1] - 22 April 2025
- **Delves UI**: Delve's Loot info window is not shown automatically anymore. There is a dedicated button to show it at the bottom right corner.
- **Localization**: Add `zhTW` translation (thanks to `BlueNightSky` for contribution).
- Fixed overlap of the Loot info window with RIO Profile tooltip.

## [0.5] - 18 April 2025
- **TomTom support**: Introduce support of `TomTom` waypoints (by default: disabled). It can be turned on in the AddOn Settings to use TomTom waypoints instead of the Blizzard's Map Pin.
- **Localization**: Add `zhCN` translation (thanks to `XingDvD` for contribution).
- Addressing the unzip issue on Mac when the addon is installed via CurseForge App.

## [0.4.5-alpha] - 01 April 2025
- **Localization**: Add `zhCN` translation (thanks to `XingDvD` for contribution).

## [0.4] - 24 March 2025
- **Delves Tab**: Add a new settings toggle to hide Story and Chest achievements from the list.
- [Delver's Bounty](https://www.wowhead.com/item=233071/delvers-bounty) tooltip: Display whether it has been looted this week.
- Display [Restored Coffer Key](https://www.wowhead.com/currency=3028/restored-coffer-key) weekly limits in tooltips of the corresponding Caches (e.g. [Seasoned Adventurer's Cache](https://www.wowhead.com/item=235639/seasoned-adventurers-cache)).
- **Localization**: Add `ruRU` translation (thanks to `ZamestoTV` for contribution).
- Minor polishing and bug fixing.

## [0.3] - 19 March 2025
- **Delves Tab**: New widgets have been added to track Story and Chest achievements of each delve and number of `Restored Coffer Keys`. Also, `Nemesis Strongbox` affix is shown at the tab.
- **Delves UI**: Fixed `Gilded Stash` section. Now it should properly display the progress.
- Polished different layouts and labels.

## [0.2.1] - 19 March 2025
- Fixed addon zip archive.

## [0.2] - 19 March 2025
- **Delves UI**: A new section has been added to track claimed `Gilded Stashes`, active `Bountiful Delves`, and display Delve-related currencies and items in one place.
- **Delves UI**: The `Great Vault` section has been improved.
- `Restored Coffer Key` tooltip: Fixed incorrect text wrapping.
- Added character level check to prevent loading modules until the max level.
- Addon settings moved to `Options → AddOns tab → DelveCompanion`.

## [0.1.1] - 12 March 2025
- Introduce a simple Settings popup to enable/disable some modules of the addon.

## [0.1.0] - 12 March 2025
- Addon release.