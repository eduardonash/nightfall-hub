# Nightfall Hub

[Quick loader and complete Nightfall Hub script](NightfallHub.md)

## 1.7.41 - Drag the stats strip

Drag anywhere on the strip with a mouse. Use the wheel over the strip to scroll extra materials. On touch screens, drag anywhere when the materials fit. When they overflow, swipe the materials horizontally to scroll, or drag the timer to move in any direction.

## 1.7.40 - One-line Session Stats

The floating strip shows session gains and hourly rates beside each material icon. Drag the timer to move it and scroll horizontally over the materials for more than two. The timer switches from MM:SS to HH:MM:SS at one hour. Balance tracking, the black screen overlay and webhook reports are unchanged.

## 1.7.39 - Compact Session Stats

The floating panel measures 248 by 97 pixels with Gems and Gold selected. Each card shows the balance above the orange session gain and hourly rate. Drag the header to move it. Choose materials under Webhook > Session Stats.

## 1.7.38 - Overworld return

Initialize target selections before scanning loaded enemies on arrival. This lets the queued settings restore when a boss run returns directly to a populated world.

Live verification with Roblox MCP confirmed two consecutive Ant King victories on 1.7.38. The Hub returned to the Ant world and entered a new run automatically with Auto World Boss, Repeat Cleared Boss, and Ant King still selected. Auto Farm and Auto Vote stayed off.

## 1.7.37 - World Boss gate arrival

The Hub checks the selected world's loaded boss gate and its enabled interaction range before challenging. If already in range, it skips the warp. After travel, the Hub checks the gate directly even if the warp completion callback never fires.

## 1.7.36 · World Boss repeats and teleport settings

Under **Farm → World Bosses**, choose **Boss To Repeat**, then enable **Repeat Cleared Boss** and **Auto World Boss**. The Hub checks the repair and team requirements, warps to the boss gate, and challenges the selected boss. At results it votes Retry independently of Auto Vote. If retry is disabled or stalls, it votes to return to the lobby and can start another attempt. With repeat off, Auto World Boss only challenges an uncleared boss in the current world.

Leave **Settings → Startup → Auto Execute** on to carry current Hub settings, activity priorities, zone markers and summon spend across in-game teleports. Active spending toggles also resume. The queued launch does not save a profile or store the Discord webhook address. A fresh manual launch starts a new session. Manually saved preferences remain separate.

The Hub no longer has Saved Teams or raid, chest and summon slot selectors. It leaves old team files alone. Auto Equip Best and quest-specific equip permissions remain available. Raid Runner is unchanged.

## 1.7.35 · Holiday Auto Summon

Under **Summon → Auto Summon**, select **Holiday Banner**, choose **Candy Canes** or **Gems** in **Holiday Currency**, then enable **Auto Summon**. With no currency selected, the Hub waits. Insufficient funds never trigger a switch. Other banners use their own default currency.

The Hub checks the active event and uses the selected price with your VIP discount and pull count. The session budget still counts attempted costs across currencies. Live client checks used a mock purchase endpoint.

## 1.7.34 · Auto Reconnect

Auto Reconnect defaults on for connection timeout (266) and connection loss (277). It waits 10 seconds before rejoining the Anime Champions X overworld and allows up to five attempts per disconnected client. An in-progress teleport gets up to 45 seconds before another attempt. Kicks, duplicate logins, and ordinary teleport failures do not start a reconnect cycle.

Recovery depends on the client and executor continuing to run, exposing the disconnect code or the standard English error prompt, and accepting a queued teleport. It cannot restart a closed or crashed client. Rejoining may put you in a different server. The interrupted instance is not restored.

Use **Settings → Startup → Auto Reconnect** with **Auto Execute** enabled. Set the delay to 1–120 seconds and the attempt limit to 1–10. Rejoining uses the same session handoff as ordinary teleports and shows a notification. The webhook address is excluded.

## 1.7.33

Auto Defense waits at least 0.15 seconds after teleporting more than 40 studs to a new group, then checks the live target again. The one-second minimum between attack orders still applies. Other modes are unchanged.

In a solo run, the Hub voted to retry two seconds after wave 25 defeat. Wave 1 started at 20/20 lives about 12 seconds after defeat and combat resumed automatically. In separate live samples, focus registered within half a second on 11 of 19 long moves versus 0 of 10 before. This measures client focus, not damage or guaranteed hit rates.

## 1.7.32

Enable **Gamemodes > Defense > Auto Defense** in a run or the overworld. In the overworld it requests solo Defense when unlocked or readies your existing Defense lobby. It leaves other parties alone. Enable Settings > Auto Execute for teleport continuation. The current session settings carry into the next Defense instance.

Auto Defense runs without Auto Farm. It prioritizes enemies nearest the crystal, keeps the current fight within a 24-stud margin and attacks Gem Chests after threats. It ignores overworld filters and pauses regular retreat and quest actions in Defense. The status shows wave and crystal lives. The game keeps control of guard placements and reserves.

- **Auto Pick Upgrades** takes your Preferred Upgrade when offered. Fallback order is Might, Frenzy, Finisher, Quickcast, Fortitude, Reinforcements.
- **Start Next Wave** requests the next wave after unlock when no targetable packs or pending drafts remain. The game can still advance independently.
- **Retry Defense** votes to retry after results. Co-op outcomes depend on party votes. Turn it off for manual voting.

Local tests cover targeting, upgrade selection, wave gating, retry decisions and teleport settings. Live checks covered combat, wave advancement and upgrade selection.

## 1.7.31

Under Quests > Quest Permissions, Do Quest Tasks defaults to collecting nearby quest items only. You can turn off collection or separately allow team changes.

For a feeding or leveling objective, choose one exact Quest Champion, equip that copy, select Allowed Quest Fruits and enable Allow One Quest Feed. An empty selection blocks feeding. The Hub spends at most one approved fruit per activation and switches permission off before sending the request, even if the response is lost. Disabling Do Quest Tasks cancels a pending permission. Loading a profile leaves quest feeding and team changes off.

Quest tasks never buy fruit. Auto Feed Team, Buy Fruit For Feeding and Auto Quest Items have separate controls. Disable Auto Feed Team if you only want one-shot quest feeding.

## 1.7.30

Auto Farm considers every live group in the current area, including groups over 1,000 studs away. Enemy selections match living members of mixed packs. When no eligible group is visible in Desert Race, the Hub checks loaded spawn markers at most once every 1.6 seconds. It respects type selections, level limits and Bigger Groups First, and skips recently visited spots for 20 seconds. The Hub confirms live enemies before attacking. Zone Queue, gift travel and boss-only farming bypass this search.

The game now collects overworld drops directly. The Hub only runs its drop magnet in instances. Tower combat also uses instance targeting.

Live verification covered Desert Race travel and resumed combat in Eastern Bend and Red Wash. A separate selection check used markers beyond 1,000 studs. Run tests/desert.luau for distance, cooldown, selection and level filters.

## 1.7.29

The item shop and auto-buy skip mount offers such as the Candy Cane Merchant snowboard. This prevents a missing item ID from stopping startup.

## 1.7.28

Hub startup skips missing banner definitions and keeps banners visible when their world is unavailable. The label uses the world ID when available.

## 1.7.27 · December 17, 2026

The farming overlay and tracker reuse inventory and display buffers. The tracker recalculates layout when the resource count or screen size changes. Webhook duplicate tracking keeps the latest 128 IDs. Display refresh frequency and independent report snapshots are unchanged. Local simulations cover 86,400 samples. Long-session Roblox memory use still needs live measurement.

## 1.7.26 · December 15, 2026

Mobile Safe Mode has been removed. Boost FPS applies the same visual changes on touch devices and desktop, including materials, mesh detail and graphics quality where supported. Touch devices process smaller batches per frame. Existing profiles ignore the retired setting.

## 1.7.25 · December 15, 2026

Farm → Performance → Boost FPS now processes visual changes in small batches each frame. It reduces shadows, textures, water, fog and effects while protecting player characters and tagged chests. The optional FPS limit remains independent. Turning Boost FPS off or unloading restores properties that still have the values applied by the Hub.

## 1.7.24 · December 15, 2026

Bigger Groups First now picks the largest eligible overworld group in every targeting mode. The Hub reuses the enemy scan and selects the next target in one pass. Teleporting and the one-second attack interval are unchanged.

## 1.7.23 · December 13, 2026

Attack orders now have a one-second minimum interval, down from two seconds. Teleport distances, target selection and checks for an already engaged group are unchanged.

## 1.7.22 · December 12, 2026

**Settings → Startup → Auto Execute** defaults on each time the Hub opens with teleport queue support. It runs the existing GitHub loader after a teleport within Anime Champions X, including raid transitions. It skips other games and active Runner sessions. Turning it off or unloading the Hub before departure stops the next automatic launch.

Fresh Roblox launches still require the initial loader. Auto Execute does not install anything in the executor startup folder. Saved profiles cannot override this switch. Farming and spending remain off on a fresh launch.

## 1.7.21 · December 12, 2026

Enable **Auto Christmas Gifts** to travel to an unlocked world with an unclaimed gift. This works with Auto Farm off. The hub prefers a gift in your current world, then checks the remaining worlds in travel menu order. While a gift is available, gift travel takes precedence over Zone Queue and newest-world travel. Normal targeting resumes when there are no eligible gifts. The hub stays out of active raids and missions.

The hub reads the game's live gift list and matches each world's gift character. Travel from Champion City to Land of Ninjas and detection of the active gift were verified in-game. Reward collection was not tested.

## 1.7.20 · December 12, 2026


Session Summon Budget counts attempted batch costs across banners and currencies until a fresh manual launch. Zero means unlimited. Set it before enabling Auto Summon. At 2,000 per batch, a 5,000 limit allows two batches. This was tested with simulated responses only.

The initial gift toggle covered only local packs. Version 1.7.21 adds travel and world-specific gift detection. Lobby decorations, the calendar and the Gift Picker are excluded.

## 1.7.19 · December 12, 2026

Auto Retreat now treats missing health data as unknown. Party readiness is rechecked before toggling. Raid and defense targeting favors Evil Santa and enemies marked as ranged. Live enemy classifications still need confirmation.

Anime Champions X · Overworld, Missions and Raids

Auto Farm can travel to selected enemies in unlocked worlds. If multiple worlds match, it stays in the current one when possible. Leave the enemy list empty to stay local. Zone Queue and newest-world travel take precedence.


```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/eduardonash/nightfall-hub/refs/heads/main/AnimeChampionsX.luau", true))()
```

Right Ctrl

On mobile, tap the floating menu button. The window fits the usable screen and switches to one column when space is tight. Use Settings → UI scale to adjust text and control size.

In Farm → Auto Farm, enable Bigger Groups First to rank eligible groups by living, targetable enemies. The Hub finishes the current group, then checks the latest counts so large respawns can take priority. Quest, priority and shiny preferences break size ties before your chosen targeting mode. Nearest picks the closest remaining tie. Enabled Christmas gifts still take priority. With the toggle off, normal targeting applies. Wait For Team lets living champions catch up after teleporting to a target, with a six-second limit. Raids have their own Wait For Team toggle under Gamemodes → Challenge.

Farm → Zone Queue: add markers in placement order, then enable Use Zone Queue and Auto Farm. Zones have a 25-stud radius and are kept per world for the current hub session.

Farm → Performance covers Boost FPS, the optional FPS limit and Black Screen Mode. On mobile and desktop, Black Screen Mode attempts to disable 3D rendering and the optional FPS limit uses available executor support.

Webhook → Discord Connection is where you enter your URL and test delivery. Session Stats contains Tracked Materials for the overlay, floating panel and Discord reports. Gems and Gold are selected by default. Stats Reports contains the report schedule and Send Stats Now. Event Alerts contains run and summon notifications.
