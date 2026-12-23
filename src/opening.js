// The story before the game: a short film with captions. The 3D world is not drawn while it plays, so it costs
// very little. Near the end the world starts up behind it and the film dissolves into the forest path.
export class Opening {
  // script: Story.Opening. film: the video address, or nothing to show the words on black.
  constructor({ script, root, film, sound, onReveal, onEnd }) {
    Object.assign(this, { script, root, sound, onReveal, onEnd });
    this.video = root.querySelector('video');
    this.words = root.querySelector('p');
    this.video.hidden = !film;
    if (film) this.video.src = film;
    this.film = !!film;
    this.cues = [...script.sounds, ...script.lines.filter((l) => l.voice).map((l) => ({ at: l.at, play: `Voice${l.voice}` }))];
    this.running = false;
    this.started = false;
    this.voices = [];
  }
  get telling() { return this.started && !this.revealed; }
  start() {
    Object.assign(this, { time: 0, running: true, started: true, revealed: false, done: new Set(), line: null });
    this.root.hidden = false;
    this.root.style.transition = 'opacity 0.9s';
    this.root.offsetWidth; // start the fade from the current value
    this.root.style.opacity = 1;
    if (this.film) {
      this.video.currentTime = 0;
      this.roll();
    }
  }
  roll() { this.video.play().catch(() => { this.film = false; this.video.hidden = true; }); } // the words still tell the story
  pause() {
    if (!this.running) return;
    this.running = false;
    if (this.film) this.video.pause();
  }
  resume() {
    if (!this.telling) return;
    this.running = true;
    if (this.film) this.roll();
  }
  skip() { if (this.running) this.reveal(0.8); }

  update(dt) {
    if (!this.running) return;
    this.time += dt;
    // Captions follow the picture if it stutters. Once the film is over, the clock carries on alone.
    if (this.film && !this.video.ended && Math.abs(this.video.currentTime - this.time) > 0.3) this.time = this.video.currentTime;
    const { lines, reveal, fade } = this.script, t = this.time;
    const line = lines.find((l) => t >= l.at && t < l.to) ?? null;
    if (line !== this.line) {
      this.line = line;
      this.words.classList.toggle('on', !!line);
      if (line) {
        this.words.textContent = line.text;
        this.words.classList.toggle('title', !!line.title);
      }
    }
    this.cues.forEach((s, i) => {
      if (t < s.at || this.done.has(i)) return;
      if (s.bed) this.sound.bed(s.bed, true, 4);
      else {
        const voice = this.sound.play(s.play, { volume: s.volume ?? 1 });
        if (!voice && t < s.at + 6) return; // still loading: try again next frame
        if (voice) this.voices.push(voice);
      }
      this.done.add(i);
    });
    if (t >= reveal) this.reveal(fade);
  }
  reveal(seconds) {
    if (this.revealed) return;
    this.revealed = true;
    this.running = false;
    this.words.classList.remove('on');
    for (const voice of this.voices.splice(0)) this.sound.fade(voice, seconds);
    this.onReveal();
    this.root.style.transition = `opacity ${seconds}s ease-in 0.25s`; // a moment for the first frames to draw
    this.root.offsetWidth;
    this.root.style.opacity = 0;
    this.root.style.pointerEvents = 'none';
    setTimeout(() => {
      this.root.hidden = true;
      this.video.pause();
      this.video.removeAttribute('src'); // give the memory back
      this.video.load();
      this.onEnd?.();
    }, (seconds + 0.4) * 1000);
  }
}
