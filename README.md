# Hushwood

A first-person co-op horror chapter for Roblox. An asylum in the woods, grown over with moss, and a patient called the Hush who hunts by sound.

## Play it

1. Install Roblox Studio from https://create.roblox.com and sign in.
2. Open `Hushwood.rbxl`.
3. Press Play. The detailed models appear a few seconds after the title card.

| Action | Keyboard | Controller |
|---|---|---|
| Run | Shift | L2 |
| Crouch | C or Ctrl | R3 |
| Flashlight / leave a hiding spot | F | X |
| Use | E | on-screen prompt |

Moss hides your footsteps. Broken glass gives you away. Don't hide while she is looking at you.

## Turn the sound on

The game is silent until the files in `audio/` are uploaded to your Roblox account.

1. In Studio, open the Asset Manager and import every file in `audio/`.
2. Copy each asset id into the matching line of `src/shared/Sounds.luau`, as `Id = "rbxassetid://123"`. Recordings such as `chase1.mp3` go on the line whose comment names them.

## Before you publish

Turn on Experience Settings > Security > Allow Mesh / Image APIs. Without it, players see plain stand-in shapes instead of the detailed models.

## Change things

- `src/shared/Config.luau`: speeds, hearing, sight, battery, number of candles
- `src/shared/Story.luau`: notes, objectives, messages
- `tools/layout.luau`: the floor plan; `tools/build_map.luau`: props and lights
- `tools/sculpt/`: the monster, trees, moss and wall damage

Edit scripts here rather than in Studio, then rebuild. The tools are listed in `rokit.toml` (install Rokit, then run `rokit install`).

```
lune run tools/build_map                         # after changing the layout or props
lune run tests/run                               # rules, monster behaviour, map checks
rojo build default.project.json -o Hushwood.rbxl
```
