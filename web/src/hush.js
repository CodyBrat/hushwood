// Odile Marrow, "the Hush": her sculpted body, how it moves, and nothing about what she decides.
import * as THREE from 'three';
import { hushMaterial } from './world.js';

// waist and neck lean, shoulder lift and spread, elbow bend, in radians
const rad = THREE.MathUtils.degToRad;
const POSES = {
  Calm: { waist: rad(-3), nod: rad(-6), tilt: rad(9), lift: 0.06, spread: 0.03, elbow: 0.12 },
  Alert: { waist: rad(-7), nod: rad(4), tilt: rad(27), lift: 0.35, spread: 0.12, elbow: 0.7 },
  Chase: { waist: rad(-15), nod: rad(13), tilt: rad(-7), lift: 1.35, spread: 0.16, elbow: 0.35 },
};
const POSE_FOR = { Investigate: 'Alert', Search: 'Alert', Chase: 'Chase' };
const FACE = new THREE.Vector3(0, 7.05, -0.12);

export class Hush {
  constructor(kit, scene) {
    this.root = new THREE.Group();
    this.root.visible = false;
    scene.add(this.root);
    const joint = (parent, pivot) => {
      const group = new THREE.Group();
      group.userData.pivot = new THREE.Vector3(...pivot);
      group.position.copy(group.userData.pivot).sub(parent.userData.pivot ?? new THREE.Vector3());
      parent.add(group);
      return group;
    };
    const wear = (group, name) => {
      const geometry = kit.meshes[name], info = geometry.userData, mesh = new THREE.Mesh(geometry, hushMaterial(kit, name));
      mesh.position.set(...info.center).sub(group.userData.pivot);
      mesh.scale.set(...info.size);
      mesh.castShadow = mesh.receiveShadow = true;
      group.add(mesh);
    };
    this.waist = joint(this.root, [0, 3.4, 0]);
    wear(this.waist, 'HushShroud');
    this.neck = joint(this.waist, [0, 6.2, 0.02]);
    wear(this.neck, 'HushHead');
    wear(this.neck, 'HushHair');
    this.arms = [['Left', -1], ['Right', 1]].map(([name, side]) => {
      const shoulder = joint(this.waist, [side * 0.92, 5.72, 0]), elbow = joint(shoulder, [side * 1.1, 3.95, -0.05]);
      wear(shoulder, `HushSleeve${name}`);
      wear(elbow, `HushArm${name}`);
      return { side, shoulder, elbow };
    });
    const eye = new THREE.SphereGeometry(0.025, 10, 8), shine = new THREE.MeshBasicMaterial({ color: new THREE.Color(1.5, 1.7, 1.45) });
    for (const side of [-1, 1]) {
      const mesh = new THREE.Mesh(eye, shine);
      mesh.position.set(side * 0.225, 7.106, -0.748).sub(this.neck.userData.pivot);
      this.neck.add(mesh);
    }
    this.pose = { ...POSES.Calm };
    this.twitch = 0;
    this.twitchAt = 0;
  }
  face(target) {
    return this.neck.localToWorld(target.copy(FACE).sub(this.neck.userData.pivot));
  }
  update(dt, time, body) {
    const { state, speed } = body, goal = POSES[POSE_FOR[state] ?? 'Calm'], pose = this.pose, k = 1 - Math.exp(-dt * 6);
    for (const key in pose) pose[key] += (goal[key] - pose[key]) * k;
    if (time > this.twitchAt) { // now and then the head snaps over, then settles
      this.twitchAt = time + Math.random() * (state === 'Chase' ? 1.1 : 4.5) + 0.4;
      this.twitch = (Math.random() - 0.5) * 1.1;
    }
    this.twitch *= Math.exp(-dt * 7);
    const glide = Math.sin(time * (1.3 + speed * 0.14));
    this.root.position.set(body.position.x, body.position.y, body.position.z);
    this.root.rotation.y = body.yaw;
    this.waist.position.y = 3.4 + glide * 0.07;
    this.waist.rotation.set(pose.waist, glide * 0.05, Math.sin(time * 0.9) * 0.025);
    this.neck.rotation.set(pose.nod + Math.sin(time * 1.7) * 0.03, this.twitch * 0.6, pose.tilt + this.twitch);
    for (const { side, shoulder, elbow } of this.arms) {
      const drift = Math.sin(time * 1.6 + side) * 0.07, reach = state === 'Chase' ? Math.sin(time * 7 + side * 1.4) * 0.16 : 0;
      shoulder.rotation.set(pose.lift + drift + reach, 0, side * (pose.spread + 0.02 * glide));
      elbow.rotation.set(pose.elbow + drift * 0.8, 0, 0);
    }
  }
}
