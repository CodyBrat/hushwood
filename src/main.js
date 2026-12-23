import * as THREE from 'three';
import { loadAssets } from './assets.js';
import { Config } from './config.js';
import { Game } from './game.js';
import { Lights } from './lights.js';
import { Opening } from './opening.js';
import { Picture } from './picture.js';
import { Input, Player } from './player.js';
import { Solids } from './solids.js';
import { Sound } from './sound.js';
import { Story } from './story.js';
import { Ui } from './ui.js';
import { buildWorld } from './world.js';

const $ = (s) => document.querySelector(s);
const film = Object.values(import.meta.glob('./video/opening.mp4', { eager: true, query: '?url', import: 'default' }))[0]; // optional
const canvas = $('#view'), ui = new Ui(), sound = new Sound(), input = new Input(canvas);

const saved = (() => { try { return JSON.parse(localStorage.getItem('hushwood')) ?? {}; } catch { return {}; } })();
const settings = { volume: 0.9, mouse: 1, bright: 1.25, quality: 'Auto', steady: matchMedia('(prefers-reduced-motion: reduce)').matches, ...saved };

async function boot() {
  const kit = await loadAssets((share) => ui.loading(share));
  const world = buildWorld(kit), camera = new THREE.PerspectiveCamera(70, innerWidth / innerHeight, 0.1, 600);
  const solids = new Solids(kit.map.parts), player = new Player(camera, solids, input), picture = new Picture(canvas, world.scene, camera, settings.quality), lights = new Lights(world);
  const game = new Game({ kit, world, player, sound, ui });
  sound.blocked = (at) => !solids.clear(camera.position, at);

  const bind = (id, key, apply) => {
    const field = $(id), check = field.type === 'checkbox';
    if (check) field.checked = settings[key]; else field.value = settings[key];
    const change = () => {
      settings[key] = check ? field.checked : field.type === 'range' ? Number(field.value) : field.value;
      try { localStorage.setItem('hushwood', JSON.stringify(settings)); } catch { /* private window */ }
      apply(settings[key]);
    };
    field.addEventListener('input', change);
    apply(settings[key]);
  };
  bind('#volume', 'volume', (v) => sound.setLevel(v));
  bind('#mouse', 'mouse', (v) => { input.sensitivity = v; });
  bind('#bright', 'bright', (v) => { picture.renderer.toneMappingExposure = v; });
  bind('#quality', 'quality', (v) => { if (v !== picture.chosen) { picture.chosen = v; picture.setQuality(v); } });
  bind('#steady', 'steady', (v) => { player.calm = v; });

  // menu -> opening -> playing <-> paused; "over" after a win or a loss
  let mode = 'menu', holding = 0, wantsLock = false;
  const play = async () => {
    if (mode === 'playing' || mode === 'opening') return;
    const first = mode === 'menu' && !opening.started, again = mode === 'menu' && opening.started, telling = first || opening.telling;
    input.pressed.length = 0; // the Enter that pressed the button is not a skip
    ui.menu(false);
    ui.hud(!telling);
    canvas.focus();
    mode = telling ? 'opening' : 'playing';
    wantsLock = true;
    sound.start().catch((error) => console.error(error));
    sound.pause(false);
    if (first) opening.start(); else if (telling) opening.resume(); else if (again) intro();
    await input.capture();
  };
  const pause = () => {
    if (mode !== 'playing' && mode !== 'opening') return;
    opening.pause();
    mode = 'paused';
    wantsLock = false;
    input.release();
    sound.pause(true);
    ui.hud(false);
    ui.menu(true, 'Keep going');
    $('#play').focus();
  };
  const intro = () => {
    ui.card(1, 0);
    requestAnimationFrame(() => ui.card(1, 1.5, [Story.Title, Story.Subtitle]));
    ui.card(1, 0, [Story.Title, Story.Subtitle]);
    game.after(3.2, () => ui.card(0, 2.5));
  };
  const opening = new Opening({
    script: Story.Opening, root: $('#opening'), film, sound,
    onReveal: () => {
      mode = 'playing';
      frames = 0; // work out what is in view before the first frame
      game.refresh();
      ui.hud(true);
      canvas.focus();
      game.after(4.5, () => ui.toast(Story.Toasts.Plan));
    },
  });
  $('#skip').addEventListener('click', () => opening.skip());
  $('#play').addEventListener('click', play);
  $('#again').addEventListener('click', () => {
    game.reset();
    mode = 'menu';
    play();
  });
  game.onOver = () => { mode = 'over'; wantsLock = false; input.release(); setTimeout(() => $('#again').focus(), 1500); };
  const leaveScreen = () => {
    if (!ui.reading && !ui.typing) return;
    game.closeScreens();
  };
  game.onScreensClosed = () => { if (mode === 'playing' && !input.active) input.capture(); };
  ui.onLeave = leaveScreen;
  ui.onKey = () => sound.play('Beep');
  document.addEventListener('pointerlockchange', () => { if (!input.locked && wantsLock && (mode === 'opening' || (mode === 'playing' && !ui.typing))) pause(); });
  document.addEventListener('visibilitychange', () => { if (document.hidden) pause(); });
  canvas.addEventListener('click', () => { if (mode === 'playing' && !input.locked && !ui.typing) input.capture(); });

  const keys = (frozen) => {
    for (const e of input.pressed.splice(0)) {
      if (mode === 'opening') { if (e.code === 'Escape') pause(); else if (['Space', 'Enter'].includes(e.code)) opening.skip(); continue; }
      if (mode !== 'playing') continue;
      if (e.code === 'Escape') { if (ui.reading || ui.typing) leaveScreen(); else if (input.free) pause(); continue; }
      if (ui.typing) {
        if (/^(Digit|Numpad)\d$/.test(e.code)) ui.press(e.code.at(-1));
        else if (e.code === 'Backspace') ui.press('Clear');
        continue;
      }
      if (ui.reading) { if (['KeyE', 'KeyF', 'KeyM', 'Enter', 'Space'].includes(e.code)) { leaveScreen(); used = true; } continue; }
      if (frozen) continue;
      if (e.code === 'KeyM') game.readPlan();
      else if (e.code === 'KeyF') {
        if (player.hidden) game.leaveHiding();
        else { sound.play('Click'); player.light = !player.light && player.battery > 0; }
      } else if (e.code === 'KeyC' || e.code === 'ControlLeft') player.crouching = !player.crouching;
    }
  };

  let frames = 0, time = 0, used = false, beam = 1;
  const forward = new THREE.Vector3(), timer = new THREE.Timer();
  const menuView = (t) => {
    camera.position.set(1.5 + Math.sin(t * 0.07) * 1.2, 5.2 + Math.sin(t * 0.31) * 0.1, 88 + Math.cos(t * 0.05) * 2);
    camera.lookAt(-15 + Math.sin(t * 0.23) * 1.2, 11 + Math.sin(t * 0.17) * 0.6, 52);
  };

  picture.renderer.setAnimationLoop(() => {
    timer.update();
    const raw = Math.max(0, timer.getDelta()), dt = Math.min(raw, 0.05), running = mode === 'playing' || mode === 'over';
    time += dt;
    const frozen = mode !== 'playing' || ui.reading || ui.typing || !!game.caught || player.out;
    keys(frozen);
    if (opening.telling) { // the film covers the screen, so the world rests, paused or not
      opening.update(raw);
      input.look.x = input.look.y = 0;
      if (opening.telling) return;
    }
    if (running) {
      player.update(dt, frozen);
      game.update(dt);
      let close = 0;
      if (game.caught) close = game.caughtView(camera, dt); else if (!player.out) player.frame(dt, time);
      const fov = 70 - 14 * close + (game.caught || player.calm ? 0 : player.stance === 'Sprint' ? 3 * player.bob : 0);
      if (Math.abs(camera.fov - fov) > 0.01) { camera.fov += (fov - camera.fov) * Math.min(1, dt * (game.caught ? 40 : 8)); camera.updateProjectionMatrix(); }

      const aim = mode === 'playing' && !frozen ? game.target(camera) : null, pressing = input.down('KeyE');
      if (!pressing) { holding = 0; used = false; }
      if (aim && pressing && !used) {
        holding += dt;
        if (holding >= (aim.hold ?? 0)) { used = true; holding = 0; aim.use(); if (ui.typing) input.release(); }
      }
      ui.prompt(aim && !ui.reading && !ui.typing ? aim.label : null, aim?.hold ? holding / aim.hold : 0);
      ui.hint(!!player.hidden && !game.caught);
      ui.vitals(player.stamina, player.noise, player.battery);
    } else if (mode === 'menu') menuView(time);
    camera.updateMatrixWorld();
    camera.getWorldDirection(forward);

    // Your eyes adjust: the beam eases off when it is right against something.
    let reach = solids.distance(camera.position, forward, 40);
    if (game.hunter) {
      const to = game.hush.face(new THREE.Vector3()).sub(camera.position), gap = to.length(), turn = Math.max(0, forward.x * to.x + forward.z * to.z) / Math.hypot(to.x, to.z);
      if (gap < reach && turn > 0.85) reach = gap * THREE.MathUtils.clamp(gap / 30, 0.38, 0.8);
    }
    const wanted = game.caught ? 0.006 : THREE.MathUtils.clamp((reach / 21) ** 1.3, 0.012, 1.7);
    beam += (wanted - beam) * Math.min(1, dt * (game.caught ? 25 : 6));
    kit.time && (kit.time.value = time);
    world.sky.time.value = world.air.time.value = world.dust.time.value = time;
    world.dust.size.value = picture.renderer.getPixelRatio() * innerHeight / 180;
    if (frames++ % 12 === 0) world.cull(camera.position);
    lights.update(running || mode === 'menu' ? dt : 0, time, camera, {
      power: game.objectives.power, her: game.hunter && !game.over ? game.hush.root.position : null,
      lit: mode === 'menu' || player.lit || !!game.caught, battery: player.battery, candles: game.candles,
    });
    lights.torch.intensity *= beam;
    lights.spill.intensity *= 0.05 + 0.95 * Math.min(1, beam);
    if (running) sound.update(camera.position, forward, new THREE.Vector3(0, 1, 0).applyQuaternion(camera.quaternion), !player.outside);
    picture.render(time, game.dread, Math.max(0, game.beat - (1.15 - game.dread * 0.75) + 0.3) * 0.4 * game.dread, player.calm);
    if (mode === 'playing') picture.watch(raw);
  });
  if (import.meta.env.DEV) window.hush = { game, player, world, picture, lights, camera, input, sound, solids, Config, get mode() { return mode; } };
  ui.ready();
}

boot().catch((error) => {
  console.error(error);
  ui.trouble(/webgl/i.test(error.message) ? 'This browser cannot start 3D graphics (WebGL 2). Try a current Chrome, Edge, Firefox or Safari.' : 'The game could not load. Check the connection and refresh the page.');
});
