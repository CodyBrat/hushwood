// The Hush decides what to do here, from plain facts: no rays, no paths, no graphics.
// senses: { sighting, tracked, sound, nearest, arrived }
export class Brain {
  constructor(rules, pickPatrol, pickSearch) {
    Object.assign(this, {
      rules, pickPatrol, pickSearch, state: 'Dormant', timeInState: 0, awareness: 0, quietFor: 0, unseenFor: 0,
      lingering: 0, wakeIn: null, enraged: false, goal: null, hunting: false, lastKnown: null,
    });
  }
  enter(state) {
    this.state = state;
    this.timeInState = 0;
    this.lingering = 0;
    if (state === 'Patrol' || state === 'Rest') {
      this.hunting = false;
      this.goal = this.pickPatrol(state === 'Patrol' && this.quietFor > this.rules.QuietLimit);
    } else if (state === 'Search') this.goal = this.lastKnown;
  }
  wake(delay) { this.wakeIn = delay; }
  enrage(delay) {
    this.enraged = true;
    this.awareness = 0;
    this.enter('Dormant');
    this.wakeIn = delay;
  }
  // After a catch, so the player gets room to breathe.
  sated() {
    this.awareness = 0;
    this.quietFor = 0;
    this.enter('Rest');
  }
  get speed() {
    const r = this.rules;
    switch (this.state) {
      case 'Dormant': return 0;
      case 'Chase': return this.enraged ? r.EnragedSpeed : r.ChaseSpeed;
      case 'Investigate': return this.lingering > 0 ? 0 : r.InvestigateSpeed;
      case 'Search': return r.SearchSpeed;
      default: return r.PatrolSpeed;
    }
  }
  notice(dt, sighting) {
    const r = this.rules;
    if (sighting) {
      const far = Math.min(1, Math.max(0, sighting.distance / sighting.range));
      this.awareness = Math.min(1, this.awareness + dt / (r.NoticeNear + (r.NoticeFar - r.NoticeNear) * far));
    } else this.awareness = Math.max(0, this.awareness - dt / r.ForgetTime);
  }
  startChase(sighting) {
    this.hunting = true;
    this.lastKnown = this.goal = sighting.position;
    this.unseenFor = 0;
    this.awareness = 1;
    this.enter('Chase');
  }
  step(dt, senses) {
    const r = this.rules, state = this.state, { sighting, sound } = senses;
    this.timeInState += dt;

    if (state === 'Dormant') {
      if (this.wakeIn !== null && (this.wakeIn -= dt) <= 0) {
        this.wakeIn = null;
        this.enter('Patrol');
      }
      return this;
    }
    // Finale: she always knows where you are.
    if (this.enraged && state !== 'Rest' && senses.nearest) {
      if (state !== 'Chase') this.startChase(senses.nearest);
      this.lastKnown = this.goal = senses.nearest.position;
      return this;
    }
    if (state === 'Rest') {
      if (senses.arrived) this.goal = this.pickPatrol(false);
      if (this.timeInState >= r.RestTime) this.enter('Patrol');
      return this;
    }

    this.notice(dt, sighting);
    if (sighting || sound) this.quietFor = 0;
    else this.quietFor += dt;

    if (state === 'Chase') {
      if (sighting) {
        this.lastKnown = sighting.position;
        this.unseenFor = 0;
      } else {
        this.unseenFor += dt;
        // Follow round the corner for a moment, then only to the last place she saw you.
        if (this.unseenFor <= r.LinkTime && senses.tracked) this.lastKnown = senses.tracked;
      }
      this.goal = this.lastKnown;
      if (!sighting && this.timeInState >= r.MinStateTime) {
        if ((senses.arrived && this.unseenFor > r.LinkTime) || this.unseenFor >= r.LoseTime) {
          this.awareness = 0.5; // still on edge: quicker to notice during the search
          this.enter('Search');
        }
      }
      return this;
    }
    if (sighting && this.awareness >= 1) {
      this.startChase(sighting);
      return this;
    }
    if (sound && this.timeInState >= r.MinStateTime) {
      this.enter('Investigate');
      this.goal = sound.position;
      return this;
    }
    if (state === 'Patrol') {
      if (senses.arrived) this.goal = this.pickPatrol(this.quietFor > r.QuietLimit);
    } else if (state === 'Investigate') {
      if (senses.arrived || this.lingering > 0) {
        this.lingering += dt;
        if (this.lingering >= r.LingerTime) this.enter('Patrol');
      }
    } else if (state === 'Search') {
      if (this.timeInState >= r.SearchTime) this.enter('Patrol');
      else if (senses.arrived) this.goal = this.pickSearch(this.lastKnown);
    }
    return this;
  }
}
