# Nightfall Hub

## 1.7.19 · December 12, 2026

Auto Retreat now treats missing health data as unknown. Party readiness is rechecked before toggling. Raid and defense targeting favors Evil Santa and enemies marked as ranged. Live enemy classifications still need confirmation.

Anime Champions X · Overworld, Missions and Raids

Auto Farm can travel to selected enemies in unlocked worlds. If multiple worlds match, it stays in the current one when possible. Leave the enemy list empty to stay local. Zone Queue and newest-world travel take precedence.

Saved Teams on the farm tab has five slots per player on this device. Saving overwrites that slot. Equipping checks champion ownership, capacity and lineup rules before requesting the change. These buttons are manual and require local file support.

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/eduardonash/nightfall-hub/refs/heads/main/AnimeChampionsX.luau", true))()
```

Right Ctrl

On mobile, tap the floating menu button. The window fits the usable screen and switches to one column when space is tight. Use Settings → UI scale to adjust text and control size.

Farm → Auto Farm: Nearest chooses the closest eligible group after quest, priority and shiny preferences. In Nearest mode, Bigger Groups First only breaks distance ties. In the HP and level modes, Bigger Groups First ranks packs by the number of enemies still alive before comparing HP or level. Wait For Team lets living champions catch up after teleporting to a target, with a six-second limit. Raids have their own Wait For Team toggle under Gamemodes → Challenge.

Farm → Zone Queue: add markers in placement order, then enable Use Zone Queue and Auto Farm. Zones have a 25-stud radius and are kept per world for the current hub session.

Farm → Performance covers Boost FPS, the optional FPS limit and Black Screen Mode. On touch devices, Settings → Mobile Compatibility includes Mobile Safe Mode. It defaults to on and keeps 3D rendering enabled while skipping mesh edits and particle clearing.

Webhook → Discord Connection is where you enter your URL and test delivery. Session Stats contains Tracked Materials for the overlay, floating panel and Discord reports. Gems and Gold are selected by default. Stats Reports contains the report schedule and Send Stats Now. Event Alerts contains run and summon notifications.
