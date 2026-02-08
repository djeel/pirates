/**
 * Game Configuration Constants
 * All magic numbers centralized for easy tuning
 */

// ===========================================
// WORLD
// ===========================================
export const WORLD = {
    SIZE: 3000,
    RESOLUTION: 256,
    SEABED_DEPTH: -35,
    ISLAND_COUNT: 8,
    ISLAND_MIN_RADIUS: 70,
    ISLAND_MAX_RADIUS: 220,
    ISLAND_MIN_DISTANCE: 600,
    ISLAND_MAX_DISTANCE: 1200,
} as const;

// ===========================================
// PLAYER PHYSICS
// ===========================================
export const PLAYER = {
    // Movement
    WALK_SPEED: 16,
    SPRINT_MULTIPLIER: 1.0,
    SWIM_SPEED: 16,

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
    EYE_HEIGHT: 1.7, // Reset to realistic value for 2m capsule
    SWIM_EYE_HEIGHT: 1.4,
    MOUSE_SENSITIVITY: 0.002,
    PITCH_LIMIT: Math.PI / 2 - 0.1,

    // Collision
    CAPSULE_HEIGHT: 2.0, // Increased from 1.8
    CAPSULE_RADIUS: 0.35, // Slightly wider for better footing
} as const;

// ===========================================
// BOAT PHYSICS
// ===========================================
export const BOAT = {
    // Dimensions
    LENGTH: 22,
    WIDTH: 14,
    DECK_HEIGHT: 0.3,

    // Movement
    MAX_SPEED: 55,
    ACCELERATION: 22,
    DECELERATION: 2,
    REVERSE_SPEED: 3,
    TURN_SPEED: 16.2,
    RUDDER_RETURN_SPEED: 0.05,

    // Sailing
    SAIL_RAISE_SPEED: 0.02,
    MIN_WATER_DEPTH: 2,

    // Wheel interaction
    WHEEL_INTERACT_DISTANCE: 2,
    WHEEL_LOCAL_POSITION: { x: 0, y: 2.3, z: -4.7 },
} as const;

// ===========================================
// OCEAN
// ===========================================
export const OCEAN = {
    SIZE: 2000, // Large enough to cover wide horizon
    SEGMENTS: 256, // Higher resolution for smooth waves
    WAVE_HEIGHT: 0.8, // Slightly calmer Caribbean waters
    WAVE_SPEED: 0.8,

    // Caribbean tropical colors
    DEEP_COLOR: 0x005b7f,      // Slightly more cyan-tinted deep blue
    SURFACE_COLOR: 0x00ffe1,   // Vibrant Cyan/Turquoise
    SKY_COLOR: 0x70e6ff,       // Cyan sky blue
    FOAM_COLOR: 0xf0ffff,      // Azure white foam

    // Gerstner waves config (calmer for Caribbean)
    WAVES: [
        { steepness: 0.08, wavelength: 60, direction: [1.0, 0.3], speedMult: 1.0 },
        { steepness: 0.06, wavelength: 30, direction: [0.6, 0.8], speedMult: 1.1 },
        { steepness: 0.04, wavelength: 15, direction: [-0.4, 0.9], speedMult: 0.9 },
        { steepness: 0.02, wavelength: 7, direction: [0.8, -0.4], speedMult: 1.2 },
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
    FOV: 90,
    NEAR: 0.1,
    FAR: 1000,

    // Fog
    FOG_NEAR: 60,
    FOG_FAR: 600,
    FOG_COLOR: 0x87ceeb,

    // Shadows
    SHADOW_MAP_SIZE: 1024,
    SHADOW_DISTANCE: 40, // Tighter shadow area for better quality nearby
} as const;

// ===========================================
// TERRAIN COLORS
// ===========================================
export const TERRAIN_COLORS = {
    DEEP_WATER: 0x00416A,     // Deep marine blue
    SHALLOW_WATER: 0x00D9D9,  // Brighter turquoise
    SAND: 0xFFF5E1,           // Richer white sand
    GRASS: 0x22C55E,          // Vibrant tropical green
    ROCK: 0x64748B,           // Slate blue-gray
} as const;

// ===========================================
// PHYSICS COLLISION GROUPS
// ===========================================
// Rapier groups are (membership << 16) | filter
const PLAYER_MEM = 0x0001;
const WORLD_MEM = 0x0002;
const BOAT_MEM = 0x0004;

export const COLLISION_GROUPS = {
    // Player collides with World and Boat
    PLAYER: (PLAYER_MEM << 16) | (WORLD_MEM | BOAT_MEM),

    // World collides with Player and Boat
    WORLD: (WORLD_MEM << 16) | (PLAYER_MEM | BOAT_MEM),

    // Boat collides with Player and World
    BOAT: (BOAT_MEM << 16) | (PLAYER_MEM | WORLD_MEM),

    // Helper to allow raycasts to ignore player
    RAYCAST: (0xFFFF << 16) | (WORLD_MEM | BOAT_MEM),

    // Special group: Player ON BOAT (ignores boat physics to stop freakout)
    PLAYER_ON_BOAT: (PLAYER_MEM << 16) | WORLD_MEM,
} as const;

export const ENVIRONMENT = {
    DAY_CYCLE_DURATION: 220,  // seconds for full cycle (2 minutes)
    SUN_DISTANCE: 400,
} as const;
