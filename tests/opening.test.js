import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { Opening } from '../src/opening.js';
import { Story } from '../src/story.js';

const element = () => {
  const names = new Set();
  return { style: {}, hidden: false, textContent: '', classList: { toggle: (n, on) => (on ? names.add(n) : names.delete(n)), remove: (n) => names.delete(n), has: (n) => names.has(n) } };
};
const make = ({ film = '', broken = false, loadedAt = 0 } = {}) => {
  const video = Object.assign(element(), { currentTime: 0, ended: false, playing: false, play() { this.playing = true; return broken ? Promise.reject(new Error('no')) : Promise.resolve(); }, pause() { this.playing = false; }, removeAttribute() {}, load() {} });
  const words = element(), log = { reveal: 0, played: [], beds: [], faded: 0 };
  const root = Object.assign(element(), { querySelector: (s) => (s === 'video' ? video : words) });
  const o = new Opening({ script: Story.Opening, root, film, onReveal: () => log.reveal++, sound: { bed: (n) => log.beds.push(n), play: (n) => (o.time < loadedAt ? null : (log.played.push(n), { n })), fade: () => log.faded++ } });
  const run = (seconds) => { for (let i = 0; i < seconds * 20; i++) { if (video.playing && o.running) video.currentTime += 0.05; o.update(0.05); } };
  return { o, video, words, log, run };
};
const count = (text) => text.split(/\s+/).filter(Boolean).length;

test('the opening tells every line in order, then hands over once', () => {
  const { o, words, log, run } = make(), seen = [];
  o.start();
  for (let i = 0; i < 80 * 20; i++) { o.update(0.05); if (words.classList.has('on') && seen.at(-1) !== words.textContent) seen.push(words.textContent); }
  assert.deepEqual(seen, Story.Opening.lines.map((l) => l.text));
  assert.equal(log.reveal, 1);
  const wanted = [...Story.Opening.sounds.filter((s) => s.play).map((s) => s.play), ...Array.from({ length: 9 }, (_, i) => `Voice${i + 1}`)];
  assert.deepEqual([...log.played].sort(), wanted.sort(), 'each sound and each spoken line once');
  assert.equal(log.faded, log.played.length);
  run(5);
  assert.equal(log.reveal, 1);
});

test('skip and pause behave', () => {
  const a = make();
  a.o.start(); a.run(5); a.o.skip(); a.o.skip(); a.run(90);
  assert.equal(a.log.reveal, 1);
  assert(!a.o.telling);
  a.o.resume();
  assert(!a.o.running, 'a finished opening cannot come back');
  const b = make({ film: 'x.mp4' });
  b.o.start(); b.run(10); b.o.pause();
  const at = b.o.time;
  b.run(30);
  assert.equal(b.o.time, at);
  assert(!b.video.playing && b.o.telling);
  b.o.resume(); b.run(Story.Opening.reveal);
  assert.equal(b.log.reveal, 1);
});

test('captions wait for a stuttering film, and outlive a short or broken one', async () => {
  const slow = make({ film: 'x.mp4' });
  slow.o.start(); slow.run(10); slow.video.playing = false; slow.run(5);
  assert(slow.o.time < 10.5);
  slow.video.ended = true; slow.run(Story.Opening.reveal);
  assert.equal(slow.log.reveal, 1, 'a short film still reaches the game');
  const bad = make({ film: 'x.mp4', broken: true });
  bad.o.start(); await Promise.resolve(); await Promise.resolve(); await Promise.resolve();
  assert(bad.video.hidden);
  bad.run(Story.Opening.reveal + 1);
  assert.equal(bad.log.reveal, 1);
});

test('late sounds still play', () => {
  const { o, log, run } = make({ loadedAt: 18 });
  o.start(); run(30);
  assert(log.played.includes('Lullaby') && !log.played.includes('Paper'.repeat(2)));
});

test('the script fits: short lines, no overlaps, notes that can be read in a hurry', () => {
  const { lines, sounds, reveal } = Story.Opening;
  lines.forEach((l, i) => {
    assert(l.title || count(l.text) <= 13, l.text);
    assert(l.to - l.at >= 4.5 && l.to < reveal && (i === 0 || l.at > lines[i - 1].to));
  });
  for (const l of lines) if (l.voice) { // the voice (96 kbit/s, so 12,000 bytes a second) ends before its caption does
    const seconds = fs.statSync(new URL(`../public/audio/voice${l.voice}.mp3`, import.meta.url)).size / 12000;
    assert(l.at + seconds < l.to + 0.3, `voice ${l.voice} runs ${seconds.toFixed(1)} s`);
  }
  const files = fs.readFileSync(new URL('../src/sound.js', import.meta.url), 'utf8');
  for (const s of sounds) assert(files.includes(`  ${s.play ?? s.bed}: [`) || files.includes(` ${s.play ?? s.bed}: [`), `no sound ${s.play ?? s.bed}`);
  const map = JSON.parse(fs.readFileSync(new URL('../public/data/map.json', import.meta.url)));
  for (const p of map.parts) if (p.a?.NoteId) assert(Story.Notes[p.a.NoteId], p.a.NoteId);
  for (const [name, [, body]] of Object.entries({ ...Story.Notes, File: Story.File })) assert(count(body) >= 20 && count(body) <= (name === 'File' ? 85 : 60), `${name}: ${count(body)} words`);
  for (const i of [0, 1, 2]) assert(Story.page(i, 7)[1].endsWith('7'));
});
