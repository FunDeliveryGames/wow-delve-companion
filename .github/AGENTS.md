# Delve Companion — agent context summary

## Purpose

Delve Companion is a World of Warcraft addon focused on Delves. It enhances the built-in Delves experience by adding a dedicated Delves tab to the Adventure Guide/Encounter Journal, extending the Delve Encounter UI, improving the Delves gossip flow, and tracking progress while a Delve is active.

The addon is intentionally lightweight and built directly on WoW APIs and Blizzard frame XML. It uses a small set of common community libraries only where necessary (LibStub, CallbackHandler, LibDataBroker, LibDBIcon).

---

## High-level architecture

The addon is organized around a central master table, `AddonTbl.DelveCompanion`, which exposes the main subsystems:

- `Logger` – lightweight logging helper.
- `Config` – static config, game IDs, Delve definitions, and saved-data defaults.
- `Variables` – runtime flags such as optional dependency availability.
- `Definitions` – enums, event names, and shared constants.
- `DelvesData` – service that owns all Delves runtime data (see "Data model notes").
- `ProgressTracker` – service that tracks the Delve the player is in.
- `AddonSettings` – the only access to saved variables (`Get`/`Set`/`ResetToDefault`), and the addon's Options pages.
- `EJExtension` – integration with the Encounter Journal / Adventure Guide UI.
- `InDelveWidget` – temporary frame shown during Delves.
- `WeeklyStats` – records completed Delves of every character and lists them in a window.
- `GossipExtension` – auto-enter, auto-exit and Delves gossip enhancements.
- `Launcher` – actions shared by the addon compartment, the minimap icon and the slash command.
- `LootInfo` – the Loot Info window (`Toggle`, `Hide`, `IsShown`).
- `MinimapIcon` – optional minimap access point.
- `UISkin` – restyles addon frames to match a supported UI suite (ElvUI, EllesmereUI).

Bootstrapping happens in two phases via `Source/Bootstrap.lua`:

1. `ADDON_LOADED` – initialize saved variables, optional dependencies, `UISkin`, and preload UI frames.
2. `PLAYER_LOGIN` – initialize settings and minimap icon, then services (`DelvesData`, then `ProgressTracker`, which looks for the current map in it), then modules. `EJExtension` initializes once `Blizzard_EncounterJournal` is loaded (deferred at the end of this phase).

Layering rule: `Libs` → `Data` → `Services` → `Utility`/`Settings` → `Modules`. Services never reference utilities, settings, modules or UI frames.

### Communication between components

- **Modules never use each other.** They use services, utilities and settings. If two modules need the same state, it belongs to a service.
- **Events announce changes.** They are listed in `Definitions.Events` and triggered through `EventRegistry` by the owner of the state only.
- **Methods answer questions about the current state** (`ProgressTracker:IsInDelve()`). Never read or write fields of another component.
- **A feature lives in one module**, including its hooks and controls. For example, `GossipExtension` owns auto-exit: the checkbox and the popup hook.
- **Globals are only for the game**: functions named in the TOC, mixins and templates used in XML. Addon code never calls the TOC functions.
- `Bootstrap.lua` and `SlashCmd.lua` are entry points, so they may use modules.

`Tests/spec/Boundaries_spec.lua` checks the references between components in every file the TOC loads.

---

## Repository navigation

### Root
- [README.md](README.md) – short project description.
- [DelveCompanion_Mainline.toc](DelveCompanion_Mainline.toc) – addon manifest and load order.
- [.github/AGENTS.md](.github/AGENTS.md) – this file, agent-oriented repository summary.

### Data and configuration
- [Data/Config.lua](Data/Config.lua) – game IDs, currency IDs, Delve definitions, saved-data schema, and expansion-specific content.
- [Data/Definitions.lua](Data/Definitions.lua) – shared enums, dependency addon names, event identifiers, and layout constants.
- [Data/Variables.lua](Data/Variables.lua) – runtime state and feature flags.

### Core bootstrap and shared infrastructure
- [Source/Bootstrap.lua](Source/Bootstrap.lua) – addon startup, dependency detection, and initialization sequence.
- [Source/Core/Core.lua](Source/Core/Core.lua) – the `DelveCompanion` master table and small shared helpers (continent lookup, max tier).
- [Source/Core/Logger.lua](Source/Core/Logger.lua) – logging utility.

### Services
- [Source/Services/DelvesData](Source/Services/DelvesData) – owner of all Delves runtime data: records, indexes, providers, refresh scheduling, `UPDATED` event.
- [Source/Services/ProgressTracker](Source/Services/ProgressTracker) – lifecycle tracking for active Delves: scenario state, completion, respawn and exit.
- [Libs/LibResetTracker-1.0](Libs/LibResetTracker-1.0) – first-party, addon-independent library that fires daily/weekly reset callbacks (see its README).

### Tests
- [Tests](Tests) – offline Lua tests with WoW API stubs. Run `lua Tests/run.lua` (Lua 5.2+, or the VS Code "Run Tests" task). Not packaged.

### UI modules
- [Source/Modules/EJExtension](Source/Modules/EJExtension) – Encounter Journal integration.
  - Adds a custom Delves tab to the Adventure Guide / Encounter Journal.
  - Injects a dedicated Delves list frame and its expansion dropdown logic.
- [Source/Modules/EJExtension/DelveEncounter](Source/Modules/EJExtension/DelveEncounter) – enhancements for the built-in Delve Encounter window.
  - Exp bar, companion config panel, bountiful/consumables/gilded stash frame hooks, and loot-info controls.
- [Source/Modules/GossipExtension](Source/Modules/GossipExtension) – Delves gossip integration.
  - Detects Delves difficulty picker / tiered entrance UI, displays story status, and offers auto-enter and auto-exit automation.
- [Source/Modules/InDelveWidget](Source/Modules/InDelveWidget) – the widget shown during Delves, driven by the Progress Tracker events.
- [Source/Modules/WeeklyStats](Source/Modules/WeeklyStats) – history of completed Delves, built on the Progress Tracker events, and its window ([UI](Source/Modules/WeeklyStats/UI)).
- [Source/Modules/TooltipExtension](Source/Modules/TooltipExtension) – tooltip post-processing for game items and currencies.

### Utility components
- [Source/Utility/CustomActionWidget.lua](Source/Utility/CustomActionWidget.lua) – Delve Companion's template and mixin of the shared `ActionWidget`: icons of items, currencies, spells, achievements and toys, with optional click behavior.
- [Source/Utility/WaypointTracker.lua](Source/Utility/WaypointTracker.lua) – waypoints to the Delves on top of the shared `WaypointTracker`, and the Delve tooltip.
- [Source/Utility/AddonCompartment.lua](Source/Utility/AddonCompartment.lua) – `Launcher`, and the global functions required by the TOC.
- [Source/Utility/MinimapIcon.lua](Source/Utility/MinimapIcon.lua) – optional minimap entry point.
- [Source/Utility/SlashCmd.lua](Source/Utility/SlashCmd.lua) – slash command handling.
- [Source/Utility/LootInfo](Source/Utility/LootInfo) – the Loot Info window shown from multiple UI surfaces. `LootInfo.lua` creates and opens it, `LootInfoFrame.lua` is its content.
- [Source/Utility/DelveOBotWidget.lua](Source/Utility/DelveOBotWidget.lua) – separate helper/widget component.

### Settings and localization
- [Libs/wow-utility](Libs/wow-utility) – git submodule with components shared between the author's addons. `SettingsCore` handles saves, change events and Blizzard Options pages (see its [README](Libs/wow-utility/Source/SettingsCore/README.md)). `UISkin` matches addon frames to a UI suite (see [UISkin](#uiskin)). `Timing` provides restartable, cancellable timers and countdowns (see its [README](Libs/wow-utility/Source/Timing/README.md)). `ActionWidget` is the game entity icon widget (see [CustomActionWidget](#customactionwidget)). `WaypointTracker` sets waypoints through SuperTrack, TomTom or MapPinEnhanced (see [WaypointTracker](#waypointtracker)). `ScrollHelper` connects a ScrollFrame to a horizontal scroll bar (see its [README](Libs/wow-utility/Source/ScrollHelper/README.md)). `Images/Flags` holds the language flags. Clone with `--recurse-submodules`, or run `git submodule update --init`.
- [CustomAnnotations.lua](../Source/.annotations/CustomAnnotations.lua) – annotations only Delve Companion needs. Both are editor-only: never add them to the TOC. The packager and `update_addon.ps1` skip them because their folders start with a dot.
- [Source/Settings](Source/Settings) – Delve Companion's settings on top of `SettingsCore`.
  - `SettingsMain.lua` – `AddonSettings`: saves setup, migration, `Get`/`Set`.
  - `OptionsPage.lua` – all setting rows. `RootPage.lua` – content of the main page (slash commands, translators, links).
  - `SettingsControlTemplates.xml` – private row templates required by `SettingsCore` (they prevent taint).
- [Locale](Locale) – localization files and XML registration.
- [Release Notes](../ReleaseNotes.md) – release notes and packaging helpers.

---

## Module breakdown

### 1) Delves List
Location: [Source/Modules/EJExtension/DelvesList](Source/Modules/EJExtension/DelvesList)

This is the addon’s core feature. It injects a custom Delves tab into the Encounter Journal / Adventure Guide and builds a dedicated Delves list UI. The module is responsible for:

- creating the custom tab button inside the Encounter Journal, with an icon in its title while any Delve has an incomplete Story Variant;
- populating the Delves list by expansion and map;
- wiring the expansion dropdown so the Delves list behaves like a first-class tab;
- preparing list elements for individual Delves.

Note: the info-frame implementation under [Source/Modules/EJExtension/DelvesList/InfoFrame](Source/Modules/EJExtension/DelvesList/InfoFrame) is currently unfinished and should be ignored for now.

Agent note: this is the primary integration point for Adventure Guide UI changes.

### 2) Delve Encounter
Location: [Source/Modules/EJExtension/DelveEncounter](Source/Modules/EJExtension/DelveEncounter)

This module hooks into the existing Delve Encounter window that Blizzard already provides and enriches it with addon-driven panels. It includes:

- an experience bar for the companion progression flow;
- a companion configuration panel for Delve companion-related details;
- UI panels for Bountiful reward info, consumables, and Gilded Stash data;
- a loot info button that opens a dedicated loot information frame.

Gilded Stash progress is saved per character (the `gildedStash` key) and only rendered by its frame. It is read once per week, and updated on `DELVE_EXITED`, after the weekly reset (LibResetTracker) and on login. These triggers are registered at file scope in `GildedStashFrame.lua`, because the frame itself exists only after the Encounter Journal loads. Reading works only in zones of the current expansion.

Agent note: this is the place to look for UI extensions tied to the built-in Delve encounter view.

### 3) Gossip extension
Location: [Source/Modules/GossipExtension/GossipExtension.lua](Source/Modules/GossipExtension/GossipExtension.lua)

This module watches Delves-related gossip UI (`PLAYER_INTERACTION_MANAGER_FRAME_SHOW`) and enhances the Delves difficulty picker window. Its responsibilities include:

- identifying whether the current interaction is a Delve entrance;
- showing story status in the gossip flow when enabled;
- adding a loot-info button and auto-enter controls to the Delves UI;
- allowing the player to enable/disable delayed auto-enter and cancel it while the countdown runs;
- leaving a completed Delve automatically when the game offers it (a `StaticPopup_Show` hook).

Agent note: this module is tightly coupled with Blizzard’s Delves difficulty picker frame.

### 4) Progress Tracker
Location: [Source/Services/ProgressTracker/ProgressTracker.lua](Source/Services/ProgressTracker/ProgressTracker.lua)

This service tracks the lifecycle of a Delve session by reacting to scenario and zone events. It determines when:

- a Delve starts;
- the Delve is completed;
- a Delve is exited;
- a respawn is activated.

The tracked state is broadcast through `Definitions.Events.PROGRESS_TRACKER` so other components can react. Events are processed with a delay, so `DELVE_IN_PROGRESS` and `DELVE_COMPLETED` carry the server time of the original event. `DELVE_COMPLETED` fires once per Delve, always before `DELVE_EXITED`. Read the current state with `IsInDelve()`, `IsCompleted()`, `GetStartedAt()` and `GetCompletedAt()`: the fields are private.

Some Labyrinth chambers don't have the Delve scenario type in the game data. They are recognized by ID (`UNTYPED_LABYRINTH_SCENARIOS`) or by the Labyrinth map. The log says `not a Delve, scenario …` for anything not recognized.

Agent note: if you need to add or change behavior tied to “in Delve” state, start here.

### 5) In-Delve Widget
Location: [Source/Modules/InDelveWidget](Source/Modules/InDelveWidget)

The In-Delve Widget is a separate UI frame shown while the player is inside a Delve. It is driven by the Progress Tracker and can be configured to appear on the left, right, or in a custom position. Its purpose is to present extra information or quick actions during the Delve session.

Agent note: this is mostly a presentation/UX module and depends strongly on the Progress Tracker state.

### 6) Weekly Stats
Location: [Source/Modules/WeeklyStats](Source/Modules/WeeklyStats)

Records every completed Delve of every character, and lists them in a window.

- `WeeklyStats.lua` – the run in progress: start, pause, resume, discard, complete. It is kept in the character save (`activeDelveRun`), so it survives a reload and a short logout. Leaving the Delve discards it. After a login it is resumed only if the player is still in the same Delve (map, instance ID, scenario stage; a Labyrinth is a chain of scenarios, so stages are compared only within the same one). The location is checked twice before discarding, because scenario data can arrive late.
- `RunSnapshot.lua` – reads the current Delve from the game (tier, players inside, spec, companion and its curios). Returns `nil` for missing or secret data. Companions are party members for the game, so they are excluded with `UnitInPartyIsAI`.
- `RunHistory.lua` – the only code that uses the `delveRuns` account save. The UI reads runs with `GetRuns(filter)`, `GetRunsByDate(filter)` (grouped by local calendar day, newest first), `GetSummary(filter)`, `GetCharacters()` (saved ones) and `GetCurrentCharacter()` (available without runs), and updates on `Definitions.Events.WEEKLY_STATS.RUN_ADDED`.
- `UI/WeeklyStatsFrame` – the window, opened with `/delvecomp history`. Created on demand by `WeeklyStats:ToggleWindow()`. It lists runs of the selected character by the expansion of the Delve, as a tree: date → run → details. As in the Encounter Journal, "Current Season" means the current expansion. It never loads the journal or changes its selected tier. Its content is 90% of the size of the expansion backgrounds: keep the ratio when resizing.
  - The expanded state is kept in the nodes of Blizzard's `TreeDataProvider`, never in the rows, which are reused. So the list is built only on the first show (today's date is expanded) and when the character or expansion is switched (everything is collapsed). A new run is inserted into the existing tree, even while the window is hidden.
  - `LEVELS` in `WeeklyStatsFrame.lua` maps the depth of a node to its template and height.
- `UI/WeeklyStatsExpandableRow` – the base of dates and runs: a panel with `+`/`-` that looks like the abilities in the Encounter Journal. Its art is declared here, because the journal's own templates don't exist until the journal is loaded.
- `UI/WeeklyStatsDateRow`, `UI/WeeklyStatsRunRow`, `UI/WeeklyStatsRunDetails` – the three levels of the list. Details differ only in one line, by the kind of the Delve.

The window is work in progress: its texts are not in the Lockit yet, and it has no `UISkin` recipe.

In the Labyrinth, a run also has `labyrinth`: the number of cleared chambers and whether the final boss is killed. Leaving early through Kinduru completes the run too, so these tell a full run apart. Every chamber is a scenario of its own, and `numStages` becomes 0 when it's cleared. Scenarios that are not chambers (choosing the path, the final boss, Treasure Room) are listed in `RunSnapshot.lua`.

Runs are never removed: a week is a filter. The save must stay below 262,143 distinct constants (Lua 5.1 limit per file), otherwise WoW can't load it and all account data is lost. A run adds about two (its timestamps). Increase `delveRuns.version` when the layout changes.

### 7) Utility components

#### CustomActionWidget
Location: [Libs/wow-utility/Source/ActionWidget](Libs/wow-utility/Source/ActionWidget) (shared core), [Source/Utility/CustomActionWidget.lua](Source/Utility/CustomActionWidget.lua) (Delve Companion's template and mixin)

A reusable UI widget that can display an icon for items, spells, currencies, achievements, or toys. It can optionally behave like a clickable button and can show a label, cooldown overlay, or border. The circle mask (`useMask`) doesn't work at the moment.

- The shared core, part of the `wow-utility` submodule, holds the logic and creates the layout from Lua (see its [README](Libs/wow-utility/Source/ActionWidget/README.md) for the KeyValues and methods).
- The addon declares the thin template `DelveCompanionCustomActionWidgetTemplate`, because template and mixin names are global. Its mixin applies the `ActionWidget` skin recipe.
- `Icon`, `Label` etc. are created by the base `OnLoad`: overriding mixins must call it first, and XML can't anchor to them.

#### WaypointTracker
Location: [Libs/wow-utility/Source/WaypointTracker](Libs/wow-utility/Source/WaypointTracker) (shared core), [Source/Utility/WaypointTracker.lua](Source/Utility/WaypointTracker.lua) (Delve Companion's part)

Sets waypoints to the Delves with the provider selected in the options (`trackingType`): Blizzard SuperTrack, TomTom or MapPinEnhanced (4.0 or newer).

- The shared core, part of the `wow-utility` submodule, is a facade with one file per provider, all implementing `Set`, `Clear`, `IsActive` (see its [README](Libs/wow-utility/Source/WaypointTracker/README.md)). A waypoint targets either a POI or coordinates. The core never replaces one with the other.
- `DelveCompanion.WaypointTracker` builds the waypoint from a `DelveRecord` and decides on the target: the POI, or the Config coordinates when the POI is not on the map (Nemesis Delves of past seasons). It also shows the Delve tooltip.
- The state is never cached: ask `IsActive(record)`, and refresh on `Definitions.Events.WAYPOINT_CHANGED`.

#### UISkin
Location: [Libs/wow-utility/Source/UISkin](Libs/wow-utility/Source/UISkin) (shared core), [Source/Utility/UISkin](Source/Utility/UISkin) (Delve Companion's recipes)

Makes addon frames match a supported UI suite. It does nothing when none is loaded, or when `uiSkinEnabled` is off (applied on reload).

- The shared core, part of the `wow-utility` submodule and loaded by the TOC (see its [README](Libs/wow-utility/Source/UISkin/README.md)). It never references Delve Companion: it exports itself as `AddonTbl.UISkin` and its state is file-private.
  - `UISkin.lua` – the public interface. `Init(options)` is called on `ADDON_LOADED` with the injected settings (Delve Companion passes `defaultEnabled` and `log`). It selects the first available adapter and waits for it to report ready, queueing requests meanwhile. It gives up 5 s after `PLAYER_LOGIN` (its own timer), e.g. when EllesmereUI skinning is off for this addon.
  - `Ops.lua` – suite-agnostic helpers for recipes (`HideRegions`, `CreateHolder`, `FlatHighlight`).
  - `Adapters/ElvUI.lua`, `Adapters/EllesmereUI.lua` – one per suite, identified by `UISkin.Suite`. They implement the same primitives (`Window`, `Panel`, `StripPanel`, `Inset`, `Button`, `Tab`, `CloseButton`, `Checkbox`, `ScrollBar`, `Icon`, `IconQualityBorder`, `StatusBar`, `Font`, `TextColor`, ...) on top of the suite's public skinning API. Each follows the suite's own toggle for the Blizzard window our frames live in (the recipe's `host`).
- [Recipes.lua](Source/Utility/UISkin/Recipes.lua) – Delve Companion's recipes, one per kind of addon frame, written against the primitives only. It also exposes the core as `DelveCompanion.UISkin`. A recipe is one function for all suites. Where suites genuinely differ, register per-suite variants instead (`{ default = fn, [Suite.ElvUI] = fn }`, shared steps in a local helper). This is the only mechanism: adapters carry no style flags.

`Bootstrap` calls `UISkin:Init` with the value of the `uiSkinEnabled` setting. Modules call `DelveCompanion.UISkin:Apply("<Recipe>", frame)` where they create a frame. Each recipe runs once per frame, so it is safe for pooled frames. Recipes run in `xpcall`: a failure is logged and never breaks a feature.

The Encounter Journal tab chain uses `UISkin:GetTabLayout(Host.journal, tab)`. It returns `nil` unless the suite keeps its own chain (ElvUI), and `EJExtension` then uses the stock layout. EllesmereUI keeps none: Blizzard re-anchors the stock tabs on every show.

Suite pitfalls:
- EllesmereUI's `Panel` fades every texture of the frame it gets, so never pass it a frame whose own textures are content (a StatusBar's fill, icons): put the backdrop on `Ops.CreateHolder` instead.
- EllesmereUI squares icons, so Blizzard's round `IconBorder` ring no longer fits: the adapter fades it and draws EllesmereUI's square quality border, which follows the ring's color and shown state.
- ElvUI's `HandleIconBorder` copies a hidden ring's color too (white when never colored): the adapter resets it to the default border.

#### TooltipExtension
Location: [Source/Modules/TooltipExtension/TooltipExtension.lua](Source/Modules/TooltipExtension/TooltipExtension.lua)

A lightweight tooltip enhancement module. At the moment it mainly appends extra information to item tooltips (for example, Bounty Map-related data) via tooltip post-calls.

It also shows the completion status next to the Story Variant line in the tooltips of Delves on the World Map. These tooltips have no `Enum.TooltipDataType`, so post-calls never run for them: the module listens to `AreaPOIPin.MouseOver` (`EventRegistry`) instead. The line is a `TextWithState` UI widget, not a tooltip line, so it can't be a real double line: the status is the addon's own font string on the right side of the tooltip, hidden when the tooltip is cleared. The handler runs on every tooltip update, so it must stay cheap and repeatable.

---

## Data model notes

All Delves runtime data is owned by the `DelvesData` service ([Source/Services/DelvesData](Source/Services/DelvesData)). It is the single source of truth for the Delves list, the Bountiful panel, gossip decisions, and waypoints.

**Records.** One `DelveRecord` per Delve in `Config.DELVES_CONFIG`, keyed by uiMapID, built once at `PLAYER_LOGIN` and never replaced. Records are **read-only** for consumers.
- Static fields: `id`, `expansion`, `kind` (`Definitions.DelveKind`: Regular / Nemesis / Labyrinth), `config`, `delveName`, `parentMapID`, `parentMapName`, `levelRequired` (Nemesis only).
- Provider fields: `poiID`, `isBountiful` (PoiProvider); `storyVariant`, `storyStatus` (StoryProvider, `Definitions.DelveStoryStatus`: Unknown / NotCompleted / Completed / NotTracked).

**Reading.** Use the accessors, never index internals: `Get(mapID)`, `GetByPoi`, `GetByStoryAchievement`, `FindByEntranceName(text)` (plain text, no Lua patterns), `GetExpansions`, `GetDelves(exp)`, `GetZones(exp)`, `GetBountiful(exp)`, `IterateAll`. Returned lists are read-only.

**Freshness.** Providers refresh on game events (`AREA_POIS_UPDATED`, `PLAYER_ENTERING_WORLD`, `CRITERIA_EARNED`/`ACHIEVEMENT_EARNED` for story achievements) and on daily resets (LibResetTracker, +5 s and +60 s after the reset). Requests are merged within 0.5 s and wait until combat ends. Views that open rarely call `EnsureFresh(maxAgeSec)`; the gossip window calls `RefreshNow` for the entrance Delve.

**Change notifications.** `Definitions.Events.DELVES_DATA.UPDATED` (EventRegistry) fires only when a field changed. Payload: `{ reason, delves = {[uiMapID]=true}, fields = {[name]=true} }`. Views subscribe while shown.

**Adding data.** Register a provider with `DelvesData:RegisterProvider({ name, fields, events?, resets?, InitRecord?, FilterEvent?, Refresh })`. Each field has exactly one owning provider; providers write only through `ctx:Set(record, field, value)`, which tracks changes. Providers run in registration order and may read fields of earlier providers.

**Debugging.** `/delvecomp data` prints all records; `/delvecomp data reset` simulates a daily reset. `/delvecomp runs` prints this week's completed Delves and what the game reports about the current one; `/delvecomp runs all` prints all characters.

---

## Important implementation conventions for agents

- The addon is frame-based and XML-driven. Many UI components are created dynamically from XML templates and mixins.
- The central object is `DelveCompanion`, not a classic OOP hierarchy. Modules attach themselves to this table and use methods like `:Init()`, `:Refresh()`, and `:ProcessEvent()`.
- A lot of behavior is tied to events from Blizzard’s Delves UI rather than to custom event buses. Expect hooks around `EncounterJournal`, `DelvesDifficultyPickerFrame`, `JourneysFrame`, and scenario events.
- Never use `DelveCompanionAccountData` / `DelveCompanionCharacterData` directly, and don't keep references to them. Use `DelveCompanion.AddonSettings:Get(key)` / `:Set(key, value)`: every change triggers `SETTING_CHANGE` (`key, value, scope`).
- Always pass save keys to `Get`/`Set` as local constants (`local ENABLED_SAVE_KEY = "minimapIconEnabled"`), never as strings, even for a single use. The only exception is `Source/Settings/OptionsPage.lua`, where the keys are introduced (a test enforces it).
- To add a setting: add its default and annotation in `Data/Config.lua`, then a row in `Source/Settings/OptionsPage.lua`. Unknown keys raise an error.
- `Libs/wow-utility` is a submodule: commit and push changes in that repository first, then update the pointer here ("Update wow-utility" VS Code task). It must never reference Delve Companion.
- Use `AddonTbl.Timing` for any delay that can become stale (the frame hides, the event repeats, the player cancels), and cancel it in `OnHide`. Plain `C_Timer.After` is only for independent re-reads that check the current state when they run.
- Optional dependency support is explicit: TomTom, MapPinEnhanced, ElvUI and EllesmereUI are detected at startup and used conditionally.
- New frames that use Blizzard art or templates should get a `UISkin` recipe. Add it to `Recipes.lua` and call `UISkin:Apply` where the frame is created.
- Delves data comes from `DelvesData` only. Don't cache Delve state in modules or write fields on `DelveRecord`s; add a provider instead.
- `Libs/LibResetTracker-1.0` must stay independent from the addon (no `DelveCompanion` references), so it can be reused in other addons.
- A test enforces that the shared `UISkin` stays independent from the addon. Inject addon-specific values through `UISkin:Init`; put addon frames' styling in `Recipes.lua`.
- Run `lua Tests/run.lua` after adding or moving files, or changing services, settings, the libraries, the shared `wow-utility` components, `ProgressTracker`, `WeeklyStats`, `GossipExtension` or `TooltipExtension`.

---

## Suggested starting points

If you are trying to understand or change behavior, the best entry points are:

1. [Source/Bootstrap.lua](Source/Bootstrap.lua) – startup and initialization order.
2. [Source/Modules/EJExtension/EJExtension.lua](Source/Modules/EJExtension/EJExtension.lua) – how the addon integrates with the Encounter Journal.
3. [Source/Modules/GossipExtension/GossipExtension.lua](Source/Modules/GossipExtension/GossipExtension.lua) – Delves gossip and auto-entry behavior.
4. [Source/Services/ProgressTracker/ProgressTracker.lua](Source/Services/ProgressTracker/ProgressTracker.lua) – state changes during a Delve run.
5. [Data/Config.lua](Data/Config.lua) – canonical Delve definitions and feature flags.
