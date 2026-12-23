// Every tuning number in one place, matching the Roblox version. Distances are studs (1 stud = 0.28 m), times are seconds.
export const Config = {
  Round: { Candles: 5, FusesNeeded: 3, PagesNeeded: 3, BatteriesPlaced: 5, RespawnDelay: 2.6, EscapeZ: 184 },
  Player: {
    WalkSpeed: 13, SprintSpeed: 21, CrouchSpeed: 6.5,
    StaminaDrain: 1 / 7, StaminaRegen: 1 / 9, StaminaToSprint: 0.25,
    BatteryDrain: 1 / 240, BatteryPickup: 0.5,
    Radius: 1, EyeHeight: 5, CrouchEyeHeight: 2.9,
  },
  // How far a footstep carries: base radius for the stance x the surface underfoot.
  Noise: {
    Stance: { Crouch: 6, Walk: 22, Sprint: 48 },
    Surface: { Moss: 0.25, Floor: 1, Water: 1.4, Glass: 2.2 },
    DoorRadius: 26, WrongCodeRadius: 90,
  },
  Hunter: {
    PatrolSpeed: 9, InvestigateSpeed: 13, ChaseSpeed: 19, SearchSpeed: 12, EnragedSpeed: 17.5,
    SightRange: 60, SightRangeDark: 34, SightHalfAngle: 60, TouchRange: 7,
    NoticeNear: 0.35, NoticeFar: 1.1, ForgetTime: 3,
    LoseTime: 3.5, LinkTime: 1.2, SearchTime: 14, LingerTime: 2.5, RestTime: 12, WakeTime: 6, MinStateTime: 0.4, RageDelay: 3,
    KillRange: 9, // about 2.5 m: closer than this in a chase and she has you
    DragRange: 7, QuietLimit: 15,
  },
};
export const STUDS_PER_METRE = 1 / 0.28;
