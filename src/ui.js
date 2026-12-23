// Everything drawn over the picture: objective, prompts, notes, keypad and the full-screen cards.
import { Config } from './config.js';
import { drawPlan } from './plan.js';
import { Story } from './story.js';

const $ = (selector) => document.querySelector(selector);

export class Ui {
  constructor() {
    this.entered = '';
    this.onCode = () => {};
    this.onKey = () => {};
    this.onLeave = () => {};
    this.bars = { breath: $('#breath'), noise: $('#noise'), battery: $('#battery') };
    const keys = $('#keypad .keys');
    for (const label of ['1', '2', '3', '4', '5', '6', '7', '8', '9', 'Clear', '0', 'Leave']) {
      const button = document.createElement('button');
      button.textContent = label;
      button.type = 'button';
      button.addEventListener('click', () => this.press(label));
      keys.append(button);
    }
    $('#note').addEventListener('click', () => this.onLeave());
    $('#plan').addEventListener('click', () => this.onLeave());
  }
  objective(o) { $('#objective').textContent = Story.Objectives[o.stage](o); }
  hud(on) { $('#hud').hidden = !on; }
  vitals(breath, noise, battery) {
    for (const [name, value] of Object.entries({ breath, noise: noise / 60, battery })) this.bars[name].style.transform = `scaleX(${Math.min(1, Math.max(0, value)).toFixed(3)})`;
  }
  prompt(text, held = 0) {
    const box = $('#prompt');
    if (box.hidden !== !text) box.hidden = !text;
    if (!text) return;
    if (box.children[1].textContent !== text) box.children[1].textContent = text;
    box.children[2].style.transform = `scaleX(${held.toFixed(2)})`;
  }
  hint(on) { if ($('#hint').hidden === on) $('#hint').hidden = !on; }
  toast(text) {
    const t = $('#toast');
    t.textContent = text;
    t.classList.add('on');
    clearTimeout(this.fading);
    this.fading = setTimeout(() => t.classList.remove('on'), 3400);
  }
  hush() { $('#toast').classList.remove('on'); }
  get reading() { return !$('#note').hidden || !$('#plan').hidden; }
  get typing() { return !$('#keypad').hidden; }
  note([title, body]) {
    $('#note h2').textContent = title;
    $('#note p').textContent = body;
    $('#note').hidden = false;
  }
  plan(layout, state) {
    const { Title, Key, Stages } = Story.Plan, goal = Stages[state.stage];
    $('#plan h2').textContent = Title;
    $('#plan svg').innerHTML = drawPlan(layout, { ...state, goal });
    $('#plan p').textContent = goal?.text ?? '';
    $('#plan footer span').textContent = Key;
    $('#plan').hidden = false;
  }
  keypad() {
    this.entered = '';
    this.show();
    $('#keypad').hidden = false;
  }
  close() {
    $('#note').hidden = true;
    $('#plan').hidden = true;
    $('#keypad').hidden = true;
  }
  show(text) {
    const n = Config.Round.PagesNeeded;
    $('#keypad output').textContent = text ?? this.entered.padEnd(n, '_').split('').join(' ');
  }
  press(key) {
    if (this.stuck) return;
    this.onKey();
    if (key === 'Leave') return this.onLeave();
    if (key === 'Clear') this.entered = '';
    else if (this.entered.length < Config.Round.PagesNeeded) this.entered += key;
    this.show();
    if (this.entered.length === Config.Round.PagesNeeded) this.onCode(this.entered);
  }
  refuse() {
    this.stuck = true;
    this.show('ERR');
    setTimeout(() => { this.stuck = false; this.entered = ''; this.show(); }, 800);
  }
  card(alpha, seconds, text = null, again = false) {
    const card = $('#card');
    if (text) [$('#card h2').textContent, $('#card p').textContent] = text;
    else $('#card h2').textContent = $('#card p').textContent = '';
    $('#again').hidden = !again;
    card.style.transition = `opacity ${seconds}s`;
    card.offsetWidth; // start the fade from the current value
    card.style.opacity = alpha;
  }
  menu(on, label) {
    $('#menu').hidden = !on;
    if (label) $('#play').textContent = label;
  }
  loading(share) { $('#bar i').style.transform = `scaleX(${share})`; }
  ready() {
    $('#play').disabled = false;
    $('#play').textContent = 'Walk in';
    $('#bar').hidden = true;
  }
  trouble(text) {
    $('#trouble').hidden = false;
    $('#trouble').textContent = text;
  }
}
