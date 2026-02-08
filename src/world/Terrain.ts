/**
 * Terrain Generator - Unified world generation with islands
 * Uses simplex noise for procedural generation
 * Supports multiple islands with future biome extension
 */
import * as THREE from 'three';
import { createNoise2D, NoiseFunction2D } from 'simplex-noise';
import { WORLD, TERRAIN_COLORS } from '../config/constants';

// ===========================================
// TYPES
// ===========================================
// Island shape archetypes for variety
export type IslandShape = 'round' | 'crescent' | 'elongated' | 'archipelago' | 'blob';

export interface IslandDef {
    x: number;
    z: number;
    radius: number;
    seed: number;
    biome?: 'tropical' | 'volcanic' | 'temperate';
    shape: IslandShape;
    rotation: number; // Rotation angle for oriented shapes
    elongation: number; // How stretched the island is (1 = normal, 2 = twice as long)
}

export interface TerrainData {
    mesh: THREE.Mesh;
    vegetation: THREE.Group;
    islands: IslandDef[];
    getHeightAt: (x: number, z: number) => number;
}

// ===========================================
// NOISE UTILITIES
// ===========================================
let noise2D: NoiseFunction2D;

function initNoise(seed: number): void {
    // Simple seeded random for noise initialization
    const seedRandom = () => {
        seed = (seed * 1103515245 + 12345) & 0x7fffffff;
        return seed / 0x7fffffff;
    };
    noise2D = createNoise2D(seedRandom);
}

function fractalNoise(x: number, y: number, octaves: number = 4, persistence: number = 0.5): number {
    let value = 0;
    let amplitude = 1;
    let frequency = 1;
    let maxValue = 0;

    for (let i = 0; i < octaves; i++) {
        value += noise2D(x * frequency, y * frequency) * amplitude;
        maxValue += amplitude;
        amplitude *= persistence;
        frequency *= 2;
    }

    return value / maxValue; // Returns -1 to 1
}

// ===========================================
// ISLAND GENERATION
// ===========================================
let islands: IslandDef[] = [];

function generateIslands(seed: number): void {
    islands = [];

    // Simple seeded random
    let s = seed;
    const rng = () => {
        s = (s * 1103515245 + 12345) & 0x7fffffff;
        return s / 0x7fffffff;
    };

    const biomes: Array<'tropical' | 'volcanic' | 'temperate'> = ['tropical', 'volcanic', 'temperate'];
    const shapes: IslandShape[] = ['round', 'crescent', 'elongated', 'archipelago', 'blob'];

    for (let i = 0; i < WORLD.ISLAND_COUNT; i++) {
        // Distribute islands in a ring around center
        const angle = (i / WORLD.ISLAND_COUNT) * Math.PI * 2 + rng() * 0.5;
        const dist = WORLD.ISLAND_MIN_DISTANCE + rng() * (WORLD.ISLAND_MAX_DISTANCE - WORLD.ISLAND_MIN_DISTANCE);

        // Assign biome based on position and randomness
        const biomeIndex = Math.floor(rng() * 3);

        // Random shape for variety
        const shapeIndex = Math.floor(rng() * shapes.length);

        islands.push({
            x: Math.cos(angle) * dist,
            z: Math.sin(angle) * dist,
            radius: WORLD.ISLAND_MIN_RADIUS + rng() * (WORLD.ISLAND_MAX_RADIUS - WORLD.ISLAND_MIN_RADIUS),
            seed: seed + i * 1000,
            biome: biomes[biomeIndex],
            shape: shapes[shapeIndex],
            rotation: rng() * Math.PI * 2, // Random orientation
            elongation: 1.0 + rng() * 1.5, // 1.0 to 2.5x stretch
        });
    }

    // Add a starting island near origin - always tropical, simple round shape
    islands.push({
        x: 0,
        z: 50,
        radius: 60,
        seed: seed + 999,
        biome: 'tropical',
        shape: 'blob', // Nice organic shape for starting island
        rotation: 0,
        elongation: 1.2,
    });
}

// ===========================================
// HEIGHT CALCULATION
// ===========================================

/**
 * Get "shaped" distance from island center
 * Different island shapes: round, crescent, elongated, archipelago, blob
 */
function getShapedDistance(x: number, z: number, island: IslandDef): number {
    // Transform coordinates relative to island center
    let dx = x - island.x;
    let dz = z - island.z;

    // Apply rotation to align with island orientation
    const cos = Math.cos(-island.rotation);
    const sin = Math.sin(-island.rotation);
    const rx = dx * cos - dz * sin;
    const rz = dx * sin + dz * cos;

    // Apply elongation (stretch along x axis)
    const sx = rx / island.elongation;
    const sz = rz;

    const baseDist = Math.sqrt(sx * sx + sz * sz);
    if (baseDist < 0.01) return 0;

    const angle = Math.atan2(sz, sx);
    const islandNoiseSeed = island.seed * 0.001;

    let shapeFactor = 1.0; // Multiplier for distance based on shape

    switch (island.shape) {
        case 'round': {
            // Classic round with slight noise variation
            const variation = fractalNoise(
                Math.cos(angle * 4) * 2 + islandNoiseSeed,
                Math.sin(angle * 4) * 2 + islandNoiseSeed,
                2, 0.5
            ) * 0.2;
            shapeFactor = 1.0 + variation;
            break;
        }

        case 'crescent': {
            // Crescent/moon shape - offset circle subtraction effect
            // Creates a bite taken out of one side
            const crescentOffset = 0.6; // How much the "moon" is bitten
            const crescentDepth = 0.7; // How deep the crescent goes

            // Distance from offset point (creates the crescent hole)
            const offsetX = sx + island.radius * crescentOffset;
            const innerDist = Math.sqrt(offsetX * offsetX + sz * sz);

            // If we're in the "bitten" area, increase effective distance
            if (innerDist < island.radius * crescentDepth) {
                const innerFactor = 1.0 - (innerDist / (island.radius * crescentDepth));
                shapeFactor = 1.0 + innerFactor * 2.0;
            } else {
                // Add some edge noise
                const noise = fractalNoise(
                    Math.cos(angle * 5) + islandNoiseSeed,
                    Math.sin(angle * 5) + islandNoiseSeed,
                    2, 0.5
                ) * 0.15;
                shapeFactor = 1.0 + noise;
            }
            break;
        }

        case 'elongated': {
            // Already stretched by elongation, just add directional noise
            // Creates a banana or hotdog shape
            const lengthNoise = fractalNoise(
                sx * 0.02 + islandNoiseSeed,
                sz * 0.05 + islandNoiseSeed,
                3, 0.5
            ) * 0.25;

            // Vary width along length - thinner at ends
            const normalizedX = Math.abs(sx) / (island.radius * 0.8);
            const taperFactor = 1.0 + normalizedX * 0.3;

            shapeFactor = taperFactor + lengthNoise;
            break;
        }

        case 'archipelago': {
            // Multiple lobes/connected islands
            const numLobes = 3 + (island.seed % 3); // 3-5 lobes
            let minLobeDist = Infinity;

            for (let i = 0; i < numLobes; i++) {
                const lobeAngle = (i / numLobes) * Math.PI * 2;
                const lobeDistance = island.radius * 0.4;
                const lobeRadius = island.radius * (0.4 + (i % 2) * 0.2);

                const lobeCenterX = Math.cos(lobeAngle) * lobeDistance;
                const lobeCenterZ = Math.sin(lobeAngle) * lobeDistance;

                const distToLobe = Math.sqrt(
                    Math.pow(sx - lobeCenterX, 2) +
                    Math.pow(sz - lobeCenterZ, 2)
                ) / lobeRadius;

                minLobeDist = Math.min(minLobeDist, distToLobe);
            }

            // Also consider center
            const centerDist = baseDist / (island.radius * 0.3);
            minLobeDist = Math.min(minLobeDist, centerDist);

            // Add edge noise
            const noise = fractalNoise(
                angle * 2 + islandNoiseSeed,
                baseDist * 0.02 + islandNoiseSeed,
                2, 0.5
            ) * 0.2;

            return minLobeDist * island.radius * (1.0 + noise);
        }

        case 'blob': {
            // Organic blob with multiple frequency noise layers
            // Creates very irregular, natural shapes

            // Large scale deformation
            const warp1 = fractalNoise(
                Math.cos(angle * 2) * 1.5 + islandNoiseSeed,
                Math.sin(angle * 2) * 1.5 + islandNoiseSeed,
                3, 0.6
            ) * 0.4;

            // Medium bumps
            const warp2 = fractalNoise(
                Math.cos(angle * 5) * 2 + islandNoiseSeed + 50,
                Math.sin(angle * 5) * 2 + islandNoiseSeed + 50,
                2, 0.5
            ) * 0.2;

            // Small detail
            const warp3 = fractalNoise(
                x * 0.03 + islandNoiseSeed + 100,
                z * 0.03 + islandNoiseSeed + 100,
                2, 0.5
            ) * 0.1;

            shapeFactor = 1.0 + warp1 + warp2 + warp3;
            break;
        }
    }

    return baseDist * shapeFactor;
}

export function getHeightAt(x: number, z: number): number {
    // Base seabed with gentle rolling
    const seabedNoise = fractalNoise(x * 0.002, z * 0.002, 3);
    const baseHeight = WORLD.SEABED_DEPTH + seabedNoise * 10;

    // Check all islands for contribution
    let maxIslandHeight = -Infinity;

    for (const island of islands) {
        // Use shaped distance for varied island forms
        const dist = getShapedDistance(x, z, island);

        // Island influence zone (3x radius for wide beaches)
        const outerRadius = island.radius * 3;

        if (dist < outerRadius) {
            // Normalized distance (0 at center, 1 at edge)
            const normDist = dist / outerRadius;

            // Caribbean island profile:
            // - Flat center plateau (0-25%)
            // - Gentle slope to beach (25-50%)
            // - Beach zone at water level (50-70%)
            // - Shallow water slope (70-100%) - GRADUAL underwater descent

            let height: number;
            if (normDist < 0.25) {
                // Plateau - flat grassy center
                const peakHeight = 4 + (island.seed % 3);
                height = peakHeight;
            } else if (normDist < 0.50) {
                // Slope from plateau to beach
                const t = (normDist - 0.25) / 0.25;
                const tSmooth = t * t * (3 - 2 * t); // Smoothstep
                const peakHeight = 4 + (island.seed % 3);
                height = peakHeight - tSmooth * (peakHeight - 0.8);
            } else if (normDist < 0.60) {
                // Beach zone - just above water
                height = 0.8 - (normDist - 0.50) * 4; // 0.8 to 0.4
            } else if (normDist < 0.80) {
                // Shallow water - VERY gradual slope
                const t = (normDist - 0.60) / 0.20;
                height = 0.4 - t * 4.4; // 0.4 to -4.0
            } else {
                // Underwater slope - descent to seabed
                const t = (normDist - 0.80) / 0.20;
                const tSmooth = t * t;
                height = -4.0 - tSmooth * (Math.abs(WORLD.SEABED_DEPTH) - 4.0);
            }

            // Add very subtle detail noise
            const detailNoise = fractalNoise(
                x * 0.1 + island.seed * 0.1,
                z * 0.1 + island.seed * 0.1,
                2
            ) * 0.3;

            const totalHeight = height + detailNoise;

            if (totalHeight > maxIslandHeight) {
                maxIslandHeight = totalHeight;
            }
        }
    }

    return Math.max(baseHeight, maxIslandHeight);
}

// ===========================================
// TERRAIN MESH GENERATION
// ===========================================
function generateTerrainMesh(): THREE.Mesh {
    const geometry = new THREE.PlaneGeometry(
        WORLD.SIZE,
        WORLD.SIZE,
        WORLD.RESOLUTION,
        WORLD.RESOLUTION
    );
    geometry.rotateX(-Math.PI / 2);

    const positions = geometry.attributes.position;
    const colors: number[] = [];

    const cDeep = new THREE.Color(TERRAIN_COLORS.DEEP_WATER);
    const cShallow = new THREE.Color(TERRAIN_COLORS.SHALLOW_WATER);
    const cSand = new THREE.Color(TERRAIN_COLORS.SAND);
    const cGrass = new THREE.Color(TERRAIN_COLORS.GRASS);
    const cRock = new THREE.Color(TERRAIN_COLORS.ROCK);

    for (let i = 0; i < positions.count; i++) {
        const x = positions.getX(i);
        const z = positions.getZ(i);

        const h = getHeightAt(x, z);
        positions.setY(i, h);

        // Determine color based on height - adjusted for Caribbean islands
        let c = new THREE.Color();

        if (h < -15) {
            c.copy(cDeep);
        } else if (h < -2) {
            const t = (h + 15) / 13;
            c.lerpColors(cDeep, cShallow, t);
        } else if (h < 1.0) {
            // Wide beach zone
            c.copy(cSand);
        } else if (h < 3.5) {
            // Transition to grass
            const t = (h - 1.0) / 2.5;
            c.lerpColors(cSand, cGrass, t);
        } else {
            // Grass plateau (no rocks on Caribbean islands)
            c.copy(cGrass);
        }

        // Add slight noise variation
        const noiseVar = fractalNoise(x * 0.1, z * 0.1, 2) * 0.1 + 0.95;
        c.multiplyScalar(noiseVar);

        colors.push(c.r, c.g, c.b);
    }

    geometry.setAttribute('color', new THREE.Float32BufferAttribute(colors, 3));
    geometry.computeVertexNormals();

    const material = new THREE.MeshStandardMaterial({
        vertexColors: true,
        roughness: 1.0,
        flatShading: true,
        side: THREE.DoubleSide,
    });

    const mesh = new THREE.Mesh(geometry, material);
    mesh.receiveShadow = true;
    mesh.castShadow = true;

    return mesh;
}

// ===========================================
// VEGETATION - Optimized with InstancedMesh + Biomes
// ===========================================

// Biome color palettes
const BIOME_COLORS = {
    tropical: {
        trunk: 0x8b4513,
        leaves: 0x228b22,
        bush: 0x32cd32,
        flower: 0xff69b4,
    },
    volcanic: {
        trunk: 0x4a3728,
        leaves: 0x556b2f,
        bush: 0x6b8e23,
        rock: 0x2f2f2f,
        flower: 0x8b0000, // Dark red (rarely used on volcanic)
    },
    temperate: {
        trunk: 0x654321,
        leaves: 0x228b22,
        bush: 0x2e8b57,
        flower: 0xffd700,
    },
};

function generateVegetation(): THREE.Group {
    const group = new THREE.Group();

    // Collect all vegetation positions by type
    const palmPositions: { pos: THREE.Vector3; rot: number; scale: number; biome: string }[] = [];
    const bushPositions: { pos: THREE.Vector3; scale: THREE.Vector3; biome: string }[] = [];
    const rockPositions: { pos: THREE.Vector3; rot: THREE.Euler; scale: number }[] = [];
    const flowerPositions: { pos: THREE.Vector3; biome: string }[] = [];

    // Seeded random for consistent placement
    let vegSeed = 42;
    const vegRng = () => {
        vegSeed = (vegSeed * 1103515245 + 12345) & 0x7fffffff;
        return vegSeed / 0x7fffffff;
    };

    for (const island of islands) {
        vegSeed = island.seed;
        const biome = island.biome || 'tropical';

        // Palm trees - vary by biome, MORE DENSITY
        const treeMultiplier = biome === 'tropical' ? 2.0 : biome === 'volcanic' ? 0.4 : 1.5;
        const treeCount = Math.floor(island.radius * 0.8 * treeMultiplier);

        for (let i = 0; i < treeCount; i++) {
            const angle = vegRng() * Math.PI * 2;
            const dist = island.radius * vegRng() * 0.75; // Slightly wider spread
            const x = island.x + Math.cos(angle) * dist;
            const z = island.z + Math.sin(angle) * dist;
            const h = getHeightAt(x, z);

            if (h > 1.0 && h < 18.0) { // Wider height range for taller trees
                // Variety in palm types
                const palmType = Math.floor(vegRng() * 3); // 0=tall, 1=medium, 2=short
                const scaleVariation = palmType === 0 ? 1.2 : palmType === 1 ? 0.9 : 0.6;

                palmPositions.push({
                    pos: new THREE.Vector3(x, h - 0.1, z),
                    rot: vegRng() * Math.PI * 2,
                    scale: (0.7 + vegRng() * 0.6) * scaleVariation * 3.0, // Multiplied by 3
                    biome,
                });
            }
        }

        // Bushes - MORE DENSITY, vary by biome
        const bushMultiplier = biome === 'tropical' ? 2.5 : biome === 'volcanic' ? 0.6 : 1.8;
        const bushCount = Math.floor(island.radius * 1.5 * bushMultiplier);

        for (let i = 0; i < bushCount; i++) {
            const angle = vegRng() * Math.PI * 2;
            const dist = island.radius * vegRng() * 0.7;
            const x = island.x + Math.cos(angle) * dist;
            const z = island.z + Math.sin(angle) * dist;
            const h = getHeightAt(x, z);

            if (h > 0.8 && h < 10.0) { // Wider height range
                bushPositions.push({
                    pos: new THREE.Vector3(x, h + 0.15, z),
                    scale: new THREE.Vector3(
                        0.6 + vegRng() * 0.8,
                        0.4 + vegRng() * 0.6,
                        0.6 + vegRng() * 0.8
                    ),
                    biome,
                });
            }
        }

        // Rocks - more on volcanic
        const rockMultiplier = biome === 'volcanic' ? 4.0 : 1.0;
        const rockCount = Math.floor(island.radius * 0.5 * rockMultiplier);

        for (let i = 0; i < rockCount; i++) {
            const angle = vegRng() * Math.PI * 2;
            const dist = island.radius * vegRng();
            const x = island.x + Math.cos(angle) * dist;
            const z = island.z + Math.sin(angle) * dist;
            const h = getHeightAt(x, z);

            if (h > 0.3) {
                const size = 0.2 + vegRng() * 1.0;
                rockPositions.push({
                    pos: new THREE.Vector3(x, h - size * 0.2, z),
                    rot: new THREE.Euler(vegRng() * Math.PI, vegRng() * Math.PI, vegRng() * Math.PI),
                    scale: size,
                });
            }
        }

        // Flowers on tropical and temperate - MORE DENSITY
        if (biome !== 'volcanic') {
            const flowerCount = Math.floor(island.radius * 1.5); // 3x more
            for (let i = 0; i < flowerCount; i++) {
                const angle = vegRng() * Math.PI * 2;
                const dist = island.radius * vegRng() * 0.6;
                const x = island.x + Math.cos(angle) * dist;
                const z = island.z + Math.sin(angle) * dist;
                const h = getHeightAt(x, z);

                if (h > 1.0 && h < 8.0) {
                    flowerPositions.push({
                        pos: new THREE.Vector3(x, h + 0.1, z),
                        biome,
                    });
                }
            }
        }
    }

    // Create instanced meshes
    createInstancedTrees(group, palmPositions);
    createInstancedBushes(group, bushPositions);
    createInstancedRocks(group, rockPositions);
    createInstancedFlowers(group, flowerPositions);

    return group;
}

function createInstancedTrees(group: THREE.Group, positions: { pos: THREE.Vector3; rot: number; scale: number; biome: string }[]): void {
    if (positions.length === 0) return;

    const colors = BIOME_COLORS.tropical; // Default

    // Create trunk geometry
    const trunkGeo = new THREE.CylinderGeometry(0.12, 0.2, 4, 6);
    const trunkPosAttr = trunkGeo.attributes.position;
    for (let i = 0; i < trunkPosAttr.count; i++) {
        const y = trunkPosAttr.getY(i);
        const bendAmount = Math.pow(y / 4, 2) * 0.6; // Moderate bend
        trunkPosAttr.setX(i, trunkPosAttr.getX(i) + bendAmount);
    }
    trunkGeo.translate(0, 2, 0);
    trunkGeo.computeVertexNormals();

    // Trunk InstancedMesh
    const trunkMat = new THREE.MeshStandardMaterial({
        color: colors.trunk,
        flatShading: true
    });
    const trunkMesh = new THREE.InstancedMesh(trunkGeo, trunkMat, positions.length);
    trunkMesh.castShadow = true;
    trunkMesh.receiveShadow = true;

    // Create leaf geometry
    const leafGeo = new THREE.PlaneGeometry(0.5, 2.8, 1, 4);
    const leafPosAttr = leafGeo.attributes.position;
    for (let i = 0; i < leafPosAttr.count; i++) {
        const y = leafPosAttr.getY(i);
        leafPosAttr.setZ(i, -Math.pow(Math.abs(y) / 1.4, 1.5) * 0.9);
    }
    leafGeo.translate(0, 1.4, 0);
    leafGeo.computeVertexNormals();

    // Pre-calculate total leaves
    let totalLeaves = 0;
    positions.forEach(data => {
        const baseLeafCount = data.scale > 3.0 ? 10 : data.scale > 2.0 ? 8 : 6; // Adjusted for x3 scale
        totalLeaves += baseLeafCount + 1; // avg variation
    });

    const leafMat = new THREE.MeshStandardMaterial({
        color: colors.leaves,
        flatShading: true,
        side: THREE.DoubleSide
    });
    const leafMesh = new THREE.InstancedMesh(leafGeo, leafMat, totalLeaves * 1.5); // Buffer extra
    leafMesh.castShadow = true;

    const dummy = new THREE.Object3D();
    const trunkColor = new THREE.Color();
    const leafColor = new THREE.Color();
    let leafIdx = 0;

    positions.forEach((data, idx) => {
        const biomeColors = BIOME_COLORS[data.biome as keyof typeof BIOME_COLORS] || BIOME_COLORS.tropical;

        // Trunks
        dummy.position.copy(data.pos);
        dummy.rotation.set(0, data.rot, 0);
        dummy.scale.setScalar(data.scale);
        dummy.updateMatrix();
        trunkMesh.setMatrixAt(idx, dummy.matrix);

        const trunkColVar = 0.9 + (idx % 7) * 0.02;
        trunkMesh.setColorAt(idx, trunkColor.setHex(biomeColors.trunk).multiplyScalar(trunkColVar));

        // Leaves
        const baseLeafCount = data.scale > 3.0 ? 10 : data.scale > 2.0 ? 8 : 6;
        const numLeaves = baseLeafCount + (idx % 3) - 1;
        const droopAngle = 0.3 + (idx % 3) * 0.1;

        for (let i = 0; i < numLeaves; i++) {
            if (leafIdx >= leafMesh.count) break;

            const leafAngle = (i / numLeaves) * Math.PI * 2 + data.rot + (idx % 5) * 0.1;
            const leafScale = data.scale * (0.8 + (i % 4) * 0.1);

            // Offset leaf to top of trunk
            const topPos = data.pos.clone();
            topPos.y += 3.8 * data.scale; // Approx top of trunk
            topPos.x += Math.cos(leafAngle) * 0.3 * data.scale;
            topPos.z += Math.sin(leafAngle) * 0.3 * data.scale;

            dummy.position.copy(topPos);
            dummy.rotation.set(0, leafAngle, Math.PI / 2 + droopAngle);
            dummy.scale.setScalar(leafScale);
            dummy.updateMatrix();
            leafMesh.setMatrixAt(leafIdx, dummy.matrix);

            const leafColVar = 0.85 + (i % 5) * 0.04;
            leafMesh.setColorAt(leafIdx, leafColor.setHex(biomeColors.leaves).multiplyScalar(leafColVar));

            leafIdx++;
        }
    });

    trunkMesh.instanceMatrix.needsUpdate = true;
    if (trunkMesh.instanceColor) trunkMesh.instanceColor.needsUpdate = true;
    leafMesh.count = leafIdx; // Trim to actual used
    leafMesh.instanceMatrix.needsUpdate = true;
    if (leafMesh.instanceColor) leafMesh.instanceColor.needsUpdate = true;

    group.add(trunkMesh);
    group.add(leafMesh);
}

function createInstancedBushes(group: THREE.Group, positions: { pos: THREE.Vector3; scale: THREE.Vector3; biome: string }[]): void {
    if (positions.length === 0) return;

    const geo = new THREE.DodecahedronGeometry(0.35, 0);
    const mat = new THREE.MeshStandardMaterial({ color: 0x32cd32, flatShading: true });
    const mesh = new THREE.InstancedMesh(geo, mat, positions.length);
    mesh.castShadow = true;

    const matrix = new THREE.Matrix4();
    const color = new THREE.Color();

    positions.forEach((data, i) => {
        matrix.makeScale(data.scale.x, data.scale.y, data.scale.z);
        matrix.setPosition(data.pos);
        mesh.setMatrixAt(i, matrix);

        const colors = BIOME_COLORS[data.biome as keyof typeof BIOME_COLORS] || BIOME_COLORS.tropical;
        mesh.setColorAt(i, color.setHex(colors.bush));
    });

    group.add(mesh);
}

function createInstancedRocks(group: THREE.Group, positions: { pos: THREE.Vector3; rot: THREE.Euler; scale: number }[]): void {
    if (positions.length === 0) return;

    const geo = new THREE.DodecahedronGeometry(1, 0);
    const mat = new THREE.MeshStandardMaterial({ color: 0x707070, flatShading: true });
    const mesh = new THREE.InstancedMesh(geo, mat, positions.length);
    mesh.castShadow = true;

    const matrix = new THREE.Matrix4();
    const rotMatrix = new THREE.Matrix4();

    positions.forEach((data, i) => {
        rotMatrix.makeRotationFromEuler(data.rot);
        matrix.makeScale(data.scale, data.scale * 0.7, data.scale);
        matrix.premultiply(rotMatrix);
        matrix.setPosition(data.pos);
        mesh.setMatrixAt(i, matrix);
    });

    group.add(mesh);
}

function createInstancedFlowers(group: THREE.Group, positions: { pos: THREE.Vector3; biome: string }[]): void {
    if (positions.length === 0) return;

    const geo = new THREE.SphereGeometry(0.12, 4, 4);
    const mat = new THREE.MeshStandardMaterial({ color: 0xff69b4, flatShading: true });
    const mesh = new THREE.InstancedMesh(geo, mat, positions.length);

    const matrix = new THREE.Matrix4();
    const color = new THREE.Color();

    positions.forEach((data, i) => {
        matrix.makeTranslation(data.pos.x, data.pos.y, data.pos.z);
        mesh.setMatrixAt(i, matrix);

        const colors = BIOME_COLORS[data.biome as keyof typeof BIOME_COLORS] || BIOME_COLORS.tropical;
        mesh.setColorAt(i, color.setHex(colors.flower || 0xff69b4));
    });

    group.add(mesh);
}

// ===========================================
// MAIN EXPORT
// ===========================================
export function generateTerrain(seed: number = 12345): TerrainData {
    initNoise(seed);
    generateIslands(seed);

    const mesh = generateTerrainMesh();
    const vegetation = generateVegetation();

    return {
        mesh,
        vegetation,
        islands,
        getHeightAt,
    };
}
