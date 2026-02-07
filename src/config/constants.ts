/**
 * Game Configuration Constants
 * All magic numbers centralized for easy tuning
 */

// ===========================================
// WORLD
// ===========================================
export const WORLD = {
    SIZE: 2000,
    RESOLUTION: 256,
    SEABED_DEPTH: -35,
    ISLAND_COUNT: 8,
    ISLAND_MIN_RADIUS: 40,
    ISLAND_MAX_RADIUS: 90,
    ISLAND_MIN_DISTANCE: 300,
    ISLAND_MAX_DISTANCE: 800,
} as const;

// ===========================================
// PLAYER PHYSICS
// ===========================================
export const PLAYER = {
    // Movement
    WALK_SPEED: 8,
    SPRINT_MULTIPLIER: 1.0,
    SWIM_SPEED: 4,

    // Jumping
    JUMP_FORCE: 10,
    GRAVITY: -25,

    // Air control
    AIR_CONTROL: 0.3,
    AIR_FRICTION: 0.98,

    // Ground
    GROUND_FRICTION: 0.9,
    GROUND_SNAP_DISTANCE: 0.3,

    // Camera
    EYE_HEIGHT: 1.4,
    SWIM_EYE_HEIGHT: 0.3,
    MOUSE_SENSITIVITY: 0.002,
    PITCH_LIMIT: Math.PI / 2 - 0.1,

    // Collision
    CAPSULE_HEIGHT: 1.8,
    CAPSULE_RADIUS: 0.3,
} as const;

// ===========================================
// BOAT PHYSICS
// ===========================================
export const BOAT = {
    // Dimensions
    LENGTH: 18,
    WIDTH: 10,
    DECK_HEIGHT: 0.5,

    // Movement
    MAX_SPEED: 12,
    ACCELERATION: 2,
    DECELERATION: 1,
    REVERSE_SPEED: 3,
    TURN_SPEED: 0.8,
    RUDDER_RETURN_SPEED: 0.02,

    // Sailing
    SAIL_RAISE_SPEED: 0.02,
    MIN_WATER_DEPTH: 2,

    // Wheel interaction
    WHEEL_INTERACT_DISTANCE: 2,
    WHEEL_LOCAL_POSITION: { x: 0, y: 0.8, z: -3.5 },
} as const;

// ===========================================
// OCEAN
// ===========================================
export const OCEAN = {
    SIZE: 500,
    SEGMENTS: 128,
    WAVE_HEIGHT: 0.8, // Slightly calmer Caribbean waters
    WAVE_SPEED: 0.8,

    // Caribbean tropical colors
    DEEP_COLOR: 0x006994,      // Deep tropical blue
    SURFACE_COLOR: 0x40E0D0,   // Turquoise
    SKY_COLOR: 0x87CEEB,       // Light sky blue
    FOAM_COLOR: 0xf0ffff,      // Azure white foam

    // Gerstner waves config (calmer for Caribbean)
    WAVES: [
        { steepness: 0.06, wavelength: 60, direction: [1.0, 0.3], speedMult: 1.0 },
        { steepness: 0.04, wavelength: 35, direction: [0.6, 0.8], speedMult: 1.1 },
        { steepness: 0.03, wavelength: 18, direction: [-0.4, 0.9], speedMult: 0.9 },
        { steepness: 0.015, wavelength: 8, direction: [0.8, -0.4], speedMult: 1.2 },
    ],
} as const;

// ===========================================
// RENDERING
// ===========================================
export const RENDER = {
    // Timestep
    FIXED_TIMESTEP: 1 / 60,  // 60Hz physics
    MAX_DELTA: 0.1,          // 100ms cap
    MAX_SUBSTEPS: 5,         // Max physics steps per frame

    // Camera
    FOV: 75,
    NEAR: 0.1,
    FAR: 1000,

    // Fog
    FOG_NEAR: 50,
    FOG_FAR: 300,
    FOG_COLOR: 0x87ceeb,

    // Shadows
    SHADOW_MAP_SIZE: 2048,
    SHADOW_DISTANCE: 100,
} as const;

// ===========================================
// TERRAIN COLORS
// ===========================================
export const TERRAIN_COLORS = {
    DEEP_WATER: 0x006994,     // Tropical deep blue
    SHALLOW_WATER: 0x48D1CC,  // Medium turquoise
    SAND: 0xFAEBD7,           // Antique white/cream sand
    GRASS: 0x3CB371,          // Medium sea green (tropical)
    ROCK: 0x708090,           // Slate gray
} as const;

// ===========================================
// ENVIRONMENT
// ===========================================
export const ENVIRONMENT = {
    DAY_CYCLE_DURATION: 300,  // seconds for full cycle
    SUN_DISTANCE: 400,
} as const;
