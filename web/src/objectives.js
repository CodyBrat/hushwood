// The chapter's rules as plain data. Every method returns whether the action was legal.
export class Objectives {
  constructor(fusesNeeded, digits) {
    Object.assign(this, { stage: 'Arrive', fuses: 0, fusesNeeded, digits, found: new Set(), power: false });
  }
  get pages() { return this.found.size; }
  lock() {
    if (this.stage !== 'Arrive') return false;
    this.stage = this.fuses >= this.fusesNeeded ? 'Insert' : 'Fuses';
    return true;
  }
  takeFuse() {
    if (this.stage !== 'Arrive' && this.stage !== 'Fuses') return false;
    this.fuses += 1;
    if (this.fuses >= this.fusesNeeded && this.stage === 'Fuses') this.stage = 'Insert';
    return true;
  }
  insertFuses() {
    if (this.stage !== 'Insert') return false;
    this.power = true;
    this.stage = 'Pages';
    return true;
  }
  takePage(index) {
    if (this.found.has(index) || this.digits[index] === undefined || !this.power) return false;
    this.found.add(index);
    if (this.pages >= this.digits.length && this.stage === 'Pages') this.stage = 'Code';
    return true;
  }
  known() { return this.digits.map((d, i) => (this.found.has(i) ? d : '_')).join(' '); }
  tryCode(code) {
    if ((this.stage !== 'Pages' && this.stage !== 'Code') || code !== this.digits.join('')) return false;
    this.stage = 'Key';
    return true;
  }
  takeKey() {
    if (this.stage !== 'Key') return false;
    this.stage = 'Escape';
    this.power = false;
    return true;
  }
  unlockFront() {
    if (this.stage !== 'Escape') return false;
    this.stage = 'Outside';
    return true;
  }
  finish(won) {
    if (this.ended || (won && this.stage !== 'Outside')) return false;
    this.stage = won ? 'Won' : 'Lost';
    return true;
  }
  get ended() { return this.stage === 'Won' || this.stage === 'Lost'; }
}
