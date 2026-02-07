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

    // State
    let isControllingBoat = false;

    // Update loop (variable timestep - visuals)
    engine.onUpdate((delta, elapsed) => {
        // Update ocean shader
        const oceanMat = ocean.material as THREE.ShaderMaterial;
        updateOceanMaterial(oceanMat, elapsed, camera);

        // Make ocean follow camera
        ocean.position.x = Math.floor(camera.position.x / 100) * 100;
        ocean.position.z = Math.floor(camera.position.z / 100) * 100;

        // Update environment
        environment.update(elapsed, camera);

        // Update player
        player.update(delta, elapsed, input);

        // Update boat
        boat.update(delta, elapsed, isControllingBoat);

        // Check for boat interaction
        if (input.wasJustPressed('interact')) {
            const wheelPos = boat.getWheelWorldPosition();
            const playerPos = player.position;
            const dist = wheelPos.distanceTo(playerPos);

            if (dist < 3 && !isControllingBoat) {
                // Board boat
                isControllingBoat = true;
                player.enterWheel();
                console.log('🎮 Took control of boat');
            } else if (isControllingBoat) {
                // Exit boat
                isControllingBoat = false;
                player.exitWheel();
                console.log('🚶 Left boat controls');
            }
        }

        // Boat controls when at wheel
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
        }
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
    createStartOverlay(container);
}

function createStartOverlay(container: HTMLElement): void {
    const overlay = document.createElement('div');
    overlay.className = 'click-overlay';
    overlay.innerHTML = `
        <h1 style="font-size: 48px; margin-bottom: 20px;">🏴‍☠️ Pirates</h1>
        <p>Click to start</p>
        <div class="controls-hint" style="position: absolute; bottom: 40px; left: 50%; transform: translateX(-50%); text-align: center;">
            <p><strong>WASD/ZQSD</strong> - Move</p>
            <p><strong>Mouse</strong> - Look around</p>
            <p><strong>Space</strong> - Jump / Swim up</p>
            <p><strong>Shift</strong> - Sprint</p>
            <p><strong>E</strong> - Interact with boat wheel</p>
            <p style="margin-top: 10px; opacity: 0.6">At wheel: W/S = Sail, A/D = Steer</p>
        </div>
    `;
    container.appendChild(overlay);

    overlay.addEventListener('click', () => {
        overlay.classList.add('hidden');
    });
}

// Start
main().catch(console.error);
