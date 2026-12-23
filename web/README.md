# Hushwood for the web

The browser version of Hushwood: first person, one player, keyboard and mouse. It is separate from the Roblox
version in the folder above and does not change it.

## Play

```bash
cd web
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
| Esc | Pause and settings |

## Change things

- `src/config.js`: every number, such as speeds, how far she sees, how close she gets (`KillRange`), candles.
- `src/story.js`: all the text.
- `src/sound.js`: which file plays for what, and how loud.
- `src/lights.js`, `src/picture.js`: brightness, flashlight, film look.

To replace a sound, put a file with the same name in `public/audio`. `chase1` and `drone1` there are shortened copies and
`lulaby2` is a louder one; the full originals stay in the project's `audio` folder.

## Check

`npm test` runs the rules, the map (everything reachable, every lock holds) and the monster (never stuck, reaches every hiding place).

## Rebuild the data

Only needed after changing the Roblox map or models. Run from the project folder:

```bash
lune run web/tools/export_map
node web/tools/pack_models.mjs
node web/tools/make_textures.mjs
```

## Credits

- Surface textures: [ambientCG](https://ambientcg.com), CC0.
- Chase music: "Horror Chase Chapter 2" by Fesliyan Studios. Free for non-commercial use; check their licence before earning money from the game.
- 3D engine: [three.js](https://threejs.org), MIT.
