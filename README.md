# Hushwood

A first-person horror game for the browser, set in an abandoned asylum in the woods. One player, keyboard and mouse.

The Roblox version lives in its own repo: [hushwood-roblox](https://github.com/CodyBrat/hushwood-roblox).

## Play

```bash
npm install
npm run build
npm run preview
```

Then open http://127.0.0.1:4173/. While editing, use `npm run dev` and http://127.0.0.1:5173/ instead: it reloads as you save.

| Key | Does |
|---|---|
| W A S D | Walk |
| Shift | Run (loud, and you run out of breath) |
| C | Crouch (quiet, and below her line of sight) |
| E | Use, take, read, hide (hold for some) |
| F | Flashlight, or climb out of a hiding place |
| M | Map: where you are, where to go, locked doors |
| Esc | Pause and settings |

## Change things

- `src/config.js`: every number, such as speeds, how far she sees, how close she gets (`KillRange`), candles.
- `src/story.js`: all the text, and the timing of the opening film (`src/video/opening.mp4`).
- `src/sound.js`: which file plays for what, and how loud.
- `src/lights.js`, `src/picture.js`: brightness, flashlight, film look.

To replace a sound, put a file with the same name in `public/audio`. `chase1` and `drone1` there are shortened copies and
`lulaby2` is a louder one; the full originals are in the `audio` folder of hushwood-roblox.

## Check

`npm test` runs the rules, the map (everything reachable, every lock holds) and the monster (never stuck, reaches every hiding place).

## Rebuild the data

Only needed after changing the Roblox map or models. Clone hushwood-roblox beside this folder, then run from here:

```bash
lune run tools/export_map
node tools/pack_models.mjs
node tools/make_textures.mjs
```

## Credits

- Surface textures: [ambientCG](https://ambientcg.com), CC0.
- Chase music: "Horror Chase Chapter 2" by Fesliyan Studios. Free for non-commercial use; check their licence before earning money from the game.
- Opening film: pictures made with Google Gemini; narration by [Kokoro](https://huggingface.co/hexgrad/Kokoro-82M), an AI voice (Apache 2.0).
- 3D engine: [three.js](https://threejs.org), MIT.
