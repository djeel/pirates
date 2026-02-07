/**
 * Game Engine - Core rendering loop with fixed timestep physics
 * 
 * Uses hybrid approach:
 * - Fixed timestep for physics (60Hz)
 * - Variable timestep for rendering (smooth visuals)
 */
import * as THREE from 'three';
import { InputManager } from './InputManager';
import { SceneManager } from './SceneManager';
import { RENDER } from '../config/constants';

export type UpdateCallback = (delta: number, elapsed: number) => void;
export type FixedUpdateCallback = (fixedDelta: number) => void;

export class Engine {
    private renderer: THREE.WebGLRenderer;
    private scene: THREE.Scene;
    private camera: THREE.PerspectiveCamera;
    private clock: THREE.Clock;
    private inputManager: InputManager;
    private sceneManager: SceneManager;
    private isRunning: boolean = false;

    // Fixed timestep accumulator
    private accumulator: number = 0;
    private elapsedTime: number = 0;

    // Callbacks
    private updateCallbacks: UpdateCallback[] = [];
    private fixedUpdateCallbacks: FixedUpdateCallback[] = [];

    constructor(container: HTMLElement) {
        // Renderer
        this.renderer = new THREE.WebGLRenderer({
            antialias: true,
            powerPreference: 'high-performance'
        });
        this.renderer.setSize(window.innerWidth, window.innerHeight);
        this.renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
        this.renderer.shadowMap.enabled = true;
        this.renderer.shadowMap.type = THREE.PCFSoftShadowMap;
        container.appendChild(this.renderer.domElement);

        // Scene
        this.scene = new THREE.Scene();
        this.scene.background = new THREE.Color(RENDER.FOG_COLOR);
        this.scene.fog = new THREE.Fog(RENDER.FOG_COLOR, RENDER.FOG_NEAR, RENDER.FOG_FAR);

        // Camera
        this.camera = new THREE.PerspectiveCamera(
            RENDER.FOV,
            window.innerWidth / window.innerHeight,
            RENDER.NEAR,
            RENDER.FAR
        );
        this.camera.position.set(0, 5, 10);

        // Clock
        this.clock = new THREE.Clock();

        // Managers
        this.inputManager = new InputManager(this.renderer.domElement);
        this.sceneManager = new SceneManager(this.scene);

        // Resize handler
        window.addEventListener('resize', this.onResize.bind(this));

        // NOTE: Lighting is handled by Environment.ts, not here
    }


    private onResize(): void {
        this.camera.aspect = window.innerWidth / window.innerHeight;
        this.camera.updateProjectionMatrix();
        this.renderer.setSize(window.innerWidth, window.innerHeight);
    }

    start(): void {
        if (this.isRunning) return;
        this.isRunning = true;
        this.clock.start();
        this.loop();
    }

    stop(): void {
        this.isRunning = false;
    }

    private loop(): void {
        if (!this.isRunning) return;
        requestAnimationFrame(() => this.loop());

        // Get delta with cap to prevent physics explosions
        const rawDelta = this.clock.getDelta();
        const delta = Math.min(rawDelta, RENDER.MAX_DELTA);
        this.elapsedTime += delta;

        // ========== FIXED TIMESTEP PHYSICS ==========
        this.accumulator += delta;
        let steps = 0;

        while (this.accumulator >= RENDER.FIXED_TIMESTEP && steps < RENDER.MAX_SUBSTEPS) {
            // Fixed update callbacks
            for (const callback of this.fixedUpdateCallbacks) {
                callback(RENDER.FIXED_TIMESTEP);
            }

            // Scene manager fixed update
            this.sceneManager.fixedUpdate(RENDER.FIXED_TIMESTEP);

            this.accumulator -= RENDER.FIXED_TIMESTEP;
            steps++;
        }

        // ========== VARIABLE TIMESTEP RENDERING ==========
        // Update callbacks (animations, visuals)
        for (const callback of this.updateCallbacks) {
            callback(delta, this.elapsedTime);
        }

        // Scene manager update
        this.sceneManager.update(delta, this.elapsedTime);

        // Render
        this.renderer.render(this.scene, this.camera);

        // Reset input at end of frame
        this.inputManager.endFrame();
    }

    // Register callbacks
    onUpdate(callback: UpdateCallback): void {
        this.updateCallbacks.push(callback);
    }

    onFixedUpdate(callback: FixedUpdateCallback): void {
        this.fixedUpdateCallbacks.push(callback);
    }

    // Getters
    getScene(): THREE.Scene {
        return this.scene;
    }

    getCamera(): THREE.PerspectiveCamera {
        return this.camera;
    }

    getInputManager(): InputManager {
        return this.inputManager;
    }

    getSceneManager(): SceneManager {
        return this.sceneManager;
    }

    getRenderer(): THREE.WebGLRenderer {
        return this.renderer;
    }

    getElapsedTime(): number {
        return this.elapsedTime;
    }
}
