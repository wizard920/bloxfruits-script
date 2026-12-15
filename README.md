# Blox Fruits Starter Script

Blox Fruits (PC executor) ke liye starter hub. PC Roblox me kisi bhi executor (Drawing API + `getgenv` support) me chalao.

## Loadstring

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/wizard920/bloxfruits-script/refs/heads/main/bloxfruits.lua"))()
```

## Features (`bloxfruits.lua`)

- Auto Farm Level — `Quests` + `GuideModule` se level/sea ke hisaab se quest, NPC pe teleport, `CommF_ StartQuest`, mob farm
- Auto Haki — `Buso` remote jab `HasBuso` na ho
- Auto Chests — `ChestModels` / `Chest1-3` pe teleport
- Auto Grab Fruit — workspace me gire fruits pe teleport
- Auto Stats — `AddPoint` se selected stat me points
- Player ESP — Drawing API boxes + names
- Anti AFK — Idled par click
- Unload button / `getgenv().BFStarter.stop()`

## Files

| File | Kaam |
|---|---|
| `bloxfruits.lua` | Main Blox Fruits hub |
| `recon.lua` | Game structure dump (remotes, workspace tree, character) |
| `remote_spy.lua` | `FireServer` / `InvokeServer` calls ko log karta hai |
| `template.lua` | Game-specific script ka skeleton |

## Notes

- Sirf Blox Fruits places pe chalta hai: `2753915549` (Sea 1), `4442272183` (Sea 2), `7449423635` (Sea 3).
- Game update se remote/module names badal sakte hain; `recon.lua` + `remote_spy.lua` usi game me chala ke structure verify karo.
