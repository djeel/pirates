/**
 * Main entry point - Game initialization and orchestration
 */
import { Engine } from './core/Engine';
import { initPhysics } from './physics/PhysicsWorld';
import { generateTerrain } from './world/Terrain';
import { createOceanMesh, updateOceanMaterial } from './world/Ocean';
import { createEnvironment } from './world/Environment';
import { Player } from './entities/Player';
import { Boat } from './entities/Boat';
import * as THREE from 'three';
import { HUD } from './core/HUD';
import { WORLD, COLLISION_GROUPS } from './config/constants';
import './style.css';

async function main(): Promise<void> {
    // Get container
    const container = document.getElementById('app');
    if (!container) {
        console.error('Container not found!');
        return;
    }

    // Create engine
    const engine = new Engine(container);
    const scene = engine.getScene();
    const camera = engine.getCamera();
    const input = engine.getInputManager();

    // Initialize HUD
    const hud = new HUD(container);

    // Initialize physics
    console.log('⚓ Initializing Rapier physics...');
    const physics = await initPhysics();
    console.log('✅ Physics initialized');

    // Generate terrain
    console.log('🏝️ Generating terrain...');
    const terrain = generateTerrain(12345);
    scene.add(terrain.mesh);
    scene.add(terrain.vegetation);
    console.log(`✅ Generated ${terrain.islands.length} islands`);

    // Add terrain physics
    console.log('🏞️ Adding terrain physics...');
    const positions = terrain.mesh.geometry.attributes.position;
    const size = Math.sqrt(positions.count); // e.g., 257
    const heights = new Float32Array(positions.count);

    // Verify alignment:
    // Three.js PlaneGeometry (rotated -90 X) iterates:
    // Row 0: Y=+1 -> Z=-1 (North)
    // Row N: Y=-1 -> Z=+1 (South)
    // Rapier Heightfield (positioned at Z=-size/2) iterates:
    // Row 0: Z=0 local -> Z=-size/2 world (North)
    // Row N: Z=scale local -> Z=+size/2 world (South)
    // THEY MATCH. No reversal needed.
    for (let i = 0; i < positions.count; i++) {
        heights[i] = positions.getY(i);
    }

    // CRITICAL FIX: Rapier expects 'scale' to be the TOTAL size of the heightfield (x/z dims),
    // NOT the cell size. The height values inside are processed relative to this total size.
    physics.addHeightfieldCollider(
        heights,
        size,
        size,
        new THREE.Vector3(WORLD.SIZE, 1, WORLD.SIZE), // Use TOTAL size
        new THREE.Vector3(-WORLD.SIZE / 2, 0, -WORLD.SIZE / 2),
        0.5,
        0.0,
        COLLISION_GROUPS.WORLD
    );
    const cellScale = WORLD.SIZE / (size - 1);
    console.log(`✅ Terrain collider aligned and centered (Cell: ${cellScale.toFixed(2)})`);

    // Create ocean
    console.log('🌊 Creating ocean...');
    const ocean = createOceanMesh();
    scene.add(ocean);

    // Create environment (sky, sun, lighting)
    console.log('☀️ Creating environment...');
    const environment = createEnvironment(scene);

    // Create boat first - spawn in OPEN OCEAN (negative Z, away from islands)
    console.log('⛵ Creating boat...');
    const boatSpawnPos = new THREE.Vector3(-100, 0.5, -100); // Open ocean, away from islands
    const boat = new Boat();
    await boat.initPhysics(physics, boatSpawnPos);
    scene.add(boat.mesh);

    // Spawn player ON the boat deck
    console.log('🏃 Creating player...');
    const boatPos = boat.mesh.position.clone();
    const playerSpawnPos = new THREE.Vector3(boatPos.x, boatPos.y + 2.0, boatPos.z);
    const player = new Player(camera, playerSpawnPos);
    await player.initPhysics(physics);
    scene.add(player.mesh);

    // Physics loop
    engine.onFixedUpdate((fixedDelta) => {
        // We need the latest elapsed time for wave offsets
        const elapsed = performance.now() / 1000;
        boat.physicsUpdate(fixedDelta, elapsed);
    });

    // --- State ---
    let isControllingBoat = false;
    let isMenuVisible = true;
    let wasPointerLocked = false;

    // Update loop (variable timestep - visuals)
    engine.onUpdate((delta, elapsed) => {
        const isLocked = input.isLocked();

        // Handle Escape or loss of pointer lock to show menu
        // Trigger if:
        // 1. ESC is pressed
        // 2. We WERE locked but now we are NOT (means ESC or browser released lock)
        const lostLock = wasPointerLocked && !isLocked;

        if ((input.wasJustPressed('escape') || lostLock) && !isMenuVisible) {
            isMenuVisible = true;
            createStartOverlay(container, engine.getRenderer().domElement, () => {
                isMenuVisible = false;
                // Wait a frame before tracking lock again to avoid immediate re-trigger
                wasPointerLocked = false;
            });
            // Exit boat control if we were in it
            if (isControllingBoat) {
                isControllingBoat = false;
                player.exitWheel();
                // Sync position before dismount
                player.localPosition.z -= 1.0;
                player.position.copy(player.localPosition).applyMatrix4(boat.mesh.matrixWorld);
                player.dismountBoat();
            }
            if (document.pointerLockElement) {
                document.exitPointerLock();
            }
        }

        wasPointerLocked = isLocked;

        if (isMenuVisible) return;

        // Update ocean shader
        const oceanMat = ocean.material as THREE.ShaderMaterial;
        updateOceanMaterial(oceanMat, elapsed, camera);

        // Make ocean follow camera continuously to avoid snapping/blinking
        ocean.position.x = camera.position.x;
        ocean.position.z = camera.position.z;

        // Update environment
        environment.update(elapsed, camera);

        // Update player
        player.update(delta, elapsed, input);

        // Update boat visuals
        boat.update(delta, elapsed, isControllingBoat);
        boat.mesh.updateMatrixWorld(); // Ensure matrix is current for deck check

        // --- AUTOMATIC DECK PARENTING ---
        // If not already controlling the wheel, check if we're standing on the boat
        if (!isControllingBoat) {
            const onDeck = boat.isOnDeck(player.position);

            if (onDeck && !player.parent) {
                // Stepped onto boat: parent to it
                const invMatrix = new THREE.Matrix4().copy(boat.mesh.matrixWorld).invert();
                const localPos = player.position.clone().applyMatrix4(invMatrix);
                player.boardBoat(boat.mesh, localPos);
            } else if (!onDeck && player.parent) {
                // Left the boat: unparent
                player.dismountBoat();
            }
        }

        // Check for boat interaction
        const wheelPos = boat.getWheelWorldPosition();
        const playerPos = player.position;
        const dist = wheelPos.distanceTo(playerPos);
        const canBoard = dist < 3 && !isControllingBoat;

        if (input.wasJustPressed('interact')) {
            if (canBoard) {
                // Board boat
                isControllingBoat = true;
                player.enterWheel();

                // Attach player to boat mesh at wheel position
                const wheelWorldPos = boat.getWheelWorldPosition();
                const invMatrix = new THREE.Matrix4().copy(boat.mesh.matrixWorld).invert();
                const localPos = wheelWorldPos.clone().applyMatrix4(invMatrix);
                player.boardBoat(boat.mesh, localPos);

                console.log('🎮 Took control of boat');
            } else if (isControllingBoat) {
                // Exit boat
                isControllingBoat = false;
                player.exitWheel();

                // Slight offset back from the wheel
                player.localPosition.z -= 1.0;
                // Re-calculate world position before dismounting so physics syncs correctly
                player.position.copy(player.localPosition).applyMatrix4(boat.mesh.matrixWorld);
                player.dismountBoat();

                console.log('🚶 Left boat controls');
            }
        }

        // Boat controls when at wheel
        let boatSpeed = 0;
        if (isControllingBoat) {
            const keys = input.getKeys();

            if (keys.forward) boat.raiseSail(delta);
            if (keys.backward) boat.lowerSail(delta);

            let steer = 0;
            if (keys.left) steer -= 1;
            if (keys.right) steer += 1;
            boat.steer(steer);

            // Camera follows boat when controlling
            camera.position.copy(boat.getWheelWorldPosition());
            camera.position.y += 1.5;

            // Get velocity for HUD
            const vel = boat.getLinearVelocity();
            boatSpeed = Math.sqrt(vel.x * vel.x + vel.z * vel.z);
        }

        // Update HUD (Pass canInteract only when not already controlling)
        hud.updateBoatStatusVisibility(isControllingBoat);
        hud.update(
            camera,
            boatSpeed,
            boat.sailAmount,
            canBoard || isControllingBoat, // Shows prompt if near wheel OR already at it
            player.position
        );
    });

    // Fixed update (physics)
    engine.onFixedUpdate(() => {
        physics.step();
        physics.syncAllToThree();
    });

    // Start game
    console.log('🎮 Starting game loop...');
    engine.start();

    // Create start overlay
    createStartOverlay(container, engine.getRenderer().domElement, () => {
        isMenuVisible = false;
    });
}

function createStartOverlay(container: HTMLElement, canvas: HTMLCanvasElement, onStart: () => void): void {
    // Remove existing if any
    const existing = container.querySelector('.click-overlay');
    if (existing) existing.remove();

    const overlay = document.createElement('div');
    overlay.className = 'click-overlay';
    overlay.innerHTML = `
        <div style="text-align: center;">
            <p style="text-transform: uppercase; letter-spacing: 8px; font-size: 14px; margin-bottom: 20px;">Caribbean Odyssey</p>
            <h1>PIRATES</h1>
            <p style="opacity: 0.8; margin-top: 40px; border: 1px solid rgba(255,255,255,0.2); padding: 10px 40px;">Click to Start</p>
        </div>
        
        <div class="controls-hint" style="position: absolute; bottom: 60px; display: flex; gap: 40px; font-family: 'Outfit', sans-serif; font-size: 12px; letter-spacing: 2px; opacity: 0.7;">
            <div>
                <p style="color: #00D9D9; margin-bottom: 10px; font-size: 10px;">NAVIGATION</p>
                <p><strong>WASD</strong> MOVE</p>
                <p><strong>SHIFT</strong> SPRINT</p>
                <p><strong>SPACE</strong> JUMP</p>
            </div>
            <div style="border-left: 1px solid rgba(255,255,255,0.2); padding-left: 40px;">
                <p style="color: #00D9D9; margin-bottom: 10px; font-size: 10px;">VESSEL</p>
                <p><strong>E</strong> TAKE WHEEL</p>
                <p><strong>W/S</strong> SAILS</p>
                <p><strong>A/D</strong> RUDDER</p>
            </div>
        </div>
        <p style="position: absolute; bottom: 20px; font-size: 10px; opacity: 0.4;">ESC to return to menu</p>
    `;
    container.appendChild(overlay);

    overlay.addEventListener('click', () => {
        // Request pointer lock immediately on this interaction to avoid second click
        canvas.requestPointerLock();

        overlay.classList.add('hidden');
        onStart();
        // Wait for fade out animation before removing
        setTimeout(() => overlay.remove(), 800);
    });
}

// Start
main().catch(console.error);
