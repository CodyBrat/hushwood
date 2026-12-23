// Footstep loudness: used by the monster's ears and shown on the HUD.
export function noiseRadius(rules, speed, stance, surface) {
  if (speed < 1) return 0;
  return (rules.Stance[stance] ?? rules.Stance.Walk) * (rules.Surface[surface] ?? 1);
}
// 0 when out of earshot, rising to 1 on top of the listener.
export function noiseStrength(radius, distance) {
  return radius <= 0 || distance >= radius ? 0 : 1 - distance / radius;
}
