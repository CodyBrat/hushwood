// All sound. Files are the user's own recordings plus a few generated ones; footsteps are made on the spot.
const FILES = {
  Forest: ['Forest', { volume: 0.45, loop: true }],
  Drone: ['drone1', { volume: 0.4, loop: true }],
  Chase: ['chase1', { volume: 0.55, loop: true, start: 0.5, from: 0.5, to: 55.5 }], // cut from where it gets intense
  Heartbeat: ['Heartbeat', { volume: 0.8 }],
  Lullaby: ['lulaby2', { volume: 1, loop: true, range: 110 }],
  Jumpscare: ['jumpscare', { volume: 1, start: 0.18 }],
  Spotted: ['spotted1', { volume: 0.8, start: 0.12 }],
  DoorCreak: ['doorcreak1', { volume: 0.7, range: 70 }],
  DoorSlam: ['doorslam1', { volume: 1, range: 200 }],
  Glass: ['glass1', { volume: 0.8 }],
  Generator: ['Generator', { volume: 0.9, range: 160 }],
  Pickup: ['Pickup', { volume: 0.5 }], Paper: ['Paper', { volume: 0.5 }], Beep: ['Beep', { volume: 0.4 }],
  Alarm: ['Alarm', { volume: 0.9, range: 200 }], Click: ['Click', { volume: 0.5 }],
  ...Object.fromEntries(Array.from({ length: 9 }, (_, i) => [`Voice${i + 1}`, [`voice${i + 1}`, { volume: 1 }]])), // the narrator in the opening
};

export class Sound {
  constructor() {
    this.buffers = {};
    this.beds = {};
    this.placed = new Set();
    this.level = 0.9;
    this.ear = { x: 0, y: 5, z: 0 };
  }
  async start() {
    if (this.context) return this.context.resume();
    const c = (this.context = new AudioContext());
    this.master = c.createGain();
    this.master.gain.value = this.level;
    const guard = c.createDynamicsCompressor();
    guard.threshold.value = -8; guard.ratio.value = 8; guard.attack.value = 0.003;
    this.master.connect(guard).connect(c.destination);
    this.room = c.createConvolver();
    this.room.buffer = hall(c);
    this.echo = c.createGain();
    this.echo.gain.value = 0.05;
    this.room.connect(this.echo).connect(this.master);
    this.hiss = c.createBuffer(1, c.sampleRate, c.sampleRate);
    const d = this.hiss.getChannelData(0);
    for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
    await c.resume();
    await Promise.all(Object.entries(FILES).map(async ([name, [file]]) => {
      const data = await (await fetch(`${import.meta.env.BASE_URL}audio/${file}.mp3`)).arrayBuffer();
      this.buffers[name] = await c.decodeAudioData(data);
    })).catch((error) => console.error('Some sounds could not be loaded:', error));
    for (const [name, wish] of Object.entries(this.beds)) if (!wish.source) this.bed(name, wish.on, 2);
  }
  setLevel(level) {
    this.level = level;
    if (this.context) this.master.gain.setTargetAtTime(level, this.context.currentTime, 0.05);
  }
  source(name, pitch = 1) {
    const [, o] = FILES[name], s = this.context.createBufferSource();
    s.buffer = this.buffers[name];
    s.playbackRate.value = pitch;
    if (o.loop) Object.assign(s, { loop: true, loopStart: o.from ?? 0.05, loopEnd: o.to ?? s.buffer.duration - 0.03 });
    return s;
  }
  // at: a live {x, y, z}; leave it out for sounds inside your own head
  play(name, { at = null, pitch = 1, volume = 1 } = {}) {
    if (!this.buffers[name]) return null;
    const c = this.context, [, o] = FILES[name], s = this.source(name, pitch), gain = c.createGain();
    gain.gain.value = o.volume * volume;
    s.connect(gain);
    const voice = { source: s, gain, at, volume: o.volume * volume, stop: () => { try { s.stop(); } catch { /* already over */ } this.placed.delete(voice); } };
    if (at) {
      voice.pan = c.createPanner();
      Object.assign(voice.pan, { panningModel: 'HRTF', distanceModel: 'linear', rolloffFactor: 0 }); // loudness is worked out in update()
      voice.dull = c.createBiquadFilter();
      voice.dull.frequency.value = 18000;
      voice.range = o.range ?? 80;
      gain.connect(voice.dull).connect(voice.pan).connect(this.master);
      voice.pan.connect(this.room);
      this.place(voice, 0);
      this.placed.add(voice);
      s.onended = () => this.placed.delete(voice);
    } else {
      gain.connect(this.master);
      if (name !== 'Heartbeat') gain.connect(this.room);
    }
    s.start(0, o.start ?? 0);
    return voice;
  }
  fade(voice, seconds) {
    const now = this.context.currentTime, g = voice.gain.gain;
    g.setValueAtTime(g.value, now);
    g.linearRampToValueAtTime(0, now + seconds);
    try { voice.source.stop(now + seconds + 0.1); } catch { /* already over */ }
  }
  bed(name, on, seconds) {
    const bed = (this.beds[name] ??= { on: false });
    bed.on = on;
    if (!this.buffers[name]) return;
    const c = this.context, now = c.currentTime, [, o] = FILES[name];
    if (on && !(bed.gain?.gain.value > 0.02)) { // every chase opens on the same hit
      bed.source?.stop();
      bed.source = this.source(name);
      bed.gain = c.createGain();
      bed.gain.gain.value = 0;
      bed.source.connect(bed.gain).connect(this.master);
      bed.source.start(0, o.start ?? 0);
    }
    if (!bed.gain) return;
    bed.gain.gain.cancelScheduledValues(now);
    bed.gain.gain.setValueAtTime(bed.gain.gain.value, now);
    bed.gain.gain.linearRampToValueAtTime(on ? o.volume : 0, now + seconds);
  }
  place(voice, ease) {
    const now = this.context.currentTime, { at, range, pan } = voice, gap = Math.hypot(at.x - this.ear.x, at.y - this.ear.y, at.z - this.ear.z);
    const loud = (Math.min(1, 8 / Math.max(gap, 0.1)) ** 0.8) * Math.max(0, 1 - gap / range), walled = this.blocked?.(at) ?? false;
    const set = (p, v) => (ease ? p.setTargetAtTime(v, now, ease) : p.setValueAtTime(v, now));
    set(voice.gain.gain, voice.volume * loud * (walled ? 0.75 : 1));
    set(voice.dull.frequency, walled ? 1100 : 17000); // walls take the edge off
    set(pan.positionX, at.x); set(pan.positionY, at.y); set(pan.positionZ, at.z);
  }
  update(eye, forward, up, indoors) {
    if (!this.context) return;
    this.ear = { x: eye.x, y: eye.y, z: eye.z };
    const l = this.context.listener, now = this.context.currentTime;
    if (l.positionX) {
      for (const [k, v] of [['positionX', eye.x], ['positionY', eye.y], ['positionZ', eye.z], ['forwardX', forward.x], ['forwardY', forward.y], ['forwardZ', forward.z], ['upX', up.x], ['upY', up.y], ['upZ', up.z]]) l[k].setTargetAtTime(v, now, 0.02);
    } else { // Firefox
      l.setPosition(eye.x, eye.y, eye.z);
      l.setOrientation(forward.x, forward.y, forward.z, up.x, up.y, up.z);
    }
    this.echo.gain.setTargetAtTime(indoors ? 0.5 : 0.04, now, 0.4);
    for (const voice of this.placed) this.place(voice, 0.06);
  }
  // A step: a dull thud plus a scuff that depends on the floor.
  step(surface, stance) {
    if (!this.context) return;
    const c = this.context, now = c.currentTime, loud = { Crouch: 0.18, Walk: 0.5, Sprint: 0.9 }[stance];
    const [scuff, tone, length, thud] = { Moss: [0.16, 900, 0.16, 0.25], Water: [0.55, 2600, 0.2, 0.3], Glass: [0.3, 3200, 0.07, 0.6], Leaves: [0.5, 2300, 0.2, 0.3] }[surface] ?? [0.2, 1500, 0.06, 0.75];
    const noise = c.createBufferSource(), shape = c.createBiquadFilter(), a = c.createGain();
    noise.buffer = this.hiss;
    shape.type = 'bandpass'; shape.Q.value = 0.7; shape.frequency.value = tone * (0.85 + Math.random() * 0.3);
    a.gain.setValueAtTime(0, now);
    a.gain.linearRampToValueAtTime(scuff * loud, now + 0.008);
    a.gain.exponentialRampToValueAtTime(0.0005, now + length * (0.8 + Math.random() * 0.5));
    noise.connect(shape).connect(a).connect(this.master);
    a.connect(this.room);
    noise.start(now, Math.random() * 0.6, 0.4);
    const knock = c.createOscillator(), b = c.createGain();
    knock.frequency.setValueAtTime(105 + Math.random() * 20, now);
    knock.frequency.exponentialRampToValueAtTime(48, now + 0.09);
    b.gain.setValueAtTime(thud * loud * 0.6, now);
    b.gain.exponentialRampToValueAtTime(0.0005, now + 0.11);
    knock.connect(b).connect(this.master);
    b.connect(this.room);
    knock.start(now); knock.stop(now + 0.13);
  }
  silence() { for (const voice of [...this.placed]) voice.stop(); }
  pause(on) { if (this.context) on ? this.context.suspend() : this.context.resume(); }
}

// The echo of long tiled corridors.
function hall(c) {
  const n = Math.floor(c.sampleRate * 2.4), b = c.createBuffer(2, n, c.sampleRate);
  for (let ch = 0; ch < 2; ch++) {
    const d = b.getChannelData(ch);
    let low = 0;
    for (let i = 0; i < n; i++) {
      const t = i / n;
      low += (Math.random() * 2 - 1 - low) * (0.55 - 0.45 * t);
      d[i] = low * (1 - t) ** 3.2 * (i < 700 ? i / 700 : 1);
    }
  }
  return b;
}
