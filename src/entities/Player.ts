/**
 * Player - First-person character with state machine and Rapier physics
 */
import * as THREE from 'three';
import RAPIER from '@dimforge/rapier3d-compat';
import { InputManager } from '../core/InputManager';
import { PhysicsWorld } from '../physics/PhysicsWorld';
import { getWaveHeight } from '../world/Ocean';
import { getHeightAt } from '../world/Terrain';
import { PLAYER, COLLISION_GROUPS } from '../config/constants';

// ===========================================
// PLAYER STATES
// ===========================================
export enum PlayerStateType {
    GROUNDED,
    AIRBORNE,
    SWIMMING,
    AT_WHEEL,
}

interface PlayerStateContext {
    player: Player;
    input: InputManager;
    delta: number;
    elapsed: number;
}

abstract class PlayerState {
    abstract type: PlayerStateType;
    abstract enter(context: PlayerStateContext): void;
    abstract update(context: PlayerStateContext): PlayerStateType | null;
    abstract exit(context: PlayerStateContext): void;
}

// ===========================================
// GROUNDED STATE
// ===========================================
class GroundedState extends PlayerState {
    type = PlayerStateType.GROUNDED;

    enter(_ctx: PlayerStateContext): void { }
    exit(_ctx: PlayerStateContext): void { }

    update(ctx: PlayerStateContext): PlayerStateType | null {
        const { player, input, delta: _delta, elapsed } = ctx;
        const keys = input.getKeys();

        // Check if we should transition to swimming
        const waterHeight = getWaveHeight(player.position.x, player.position.z, elapsed);
        if (player.position.y < waterHeight - 0.3) {
            return PlayerStateType.SWIMMING;
        }

        // Apply movement forces
        let speed = PLAYER.WALK_SPEED;
        if (keys.sprint) speed *= PLAYER.SPRINT_MULTIPLIER;
        if (player.isCrouching) speed *= 0.4; // Crouch speed reduction

        const moveDir = player.getMoveDirection(input);
        player.velocity.x = moveDir.x * speed;
        player.velocity.z = moveDir.z * speed;

        // Jump
        if (keys.jump) {
            player.velocity.y = PLAYER.JUMP_FORCE;
            return PlayerStateType.AIRBORNE;
        }

        // Ground snap
        const groundHeight = player.getGroundHeight();
        const halfHeight = PLAYER.CAPSULE_HEIGHT / 2;
        if (player.position.y > groundHeight + halfHeight + PLAYER.GROUND_SNAP_DISTANCE) {
            // We're above ground, start falling
            return PlayerStateType.AIRBORNE;
        }

        // Snap to ground (Center = Ground + HalfHeight)
        player.position.y = groundHeight + (PLAYER.CAPSULE_HEIGHT / 2);
        player.velocity.y = 0;

        return null;
    }
}

// ===========================================
// AIRBORNE STATE
// ===========================================
class AirborneState extends PlayerState {
    type = PlayerStateType.AIRBORNE;

    enter(_ctx: PlayerStateContext): void { }
    exit(_ctx: PlayerStateContext): void { }

    update(ctx: PlayerStateContext): PlayerStateType | null {
        const { player, input, delta, elapsed } = ctx;

        // Check swimming
        const waterHeight = getWaveHeight(player.position.x, player.position.z, elapsed);
        if (player.position.y < waterHeight - 0.3) {
            return PlayerStateType.SWIMMING;
        }

        // Air control (limited)
        const moveDir = player.getMoveDirection(input);
        player.velocity.x += moveDir.x * PLAYER.AIR_CONTROL * delta * 60;
        player.velocity.z += moveDir.z * PLAYER.AIR_CONTROL * delta * 60;

        // Apply air friction
        player.velocity.x *= PLAYER.AIR_FRICTION;
        player.velocity.z *= PLAYER.AIR_FRICTION;

        // Gravity
        player.velocity.y += PLAYER.GRAVITY * delta;

        // Check ground collision
        const groundHeight = player.getGroundHeight();
        const halfHeight = PLAYER.CAPSULE_HEIGHT / 2;
        if (player.velocity.y < 0 && player.position.y <= groundHeight + halfHeight + 0.1) {
            player.position.y = groundHeight + halfHeight;
            player.velocity.y = 0;
            return PlayerStateType.GROUNDED;
        }

        return null;
    }
}

// ===========================================
// SWIMMING STATE
// ===========================================
class SwimmingState extends PlayerState {
    type = PlayerStateType.SWIMMING;

    enter(_ctx: PlayerStateContext): void { }

    exit(_ctx: PlayerStateContext): void { }

    update(ctx: PlayerStateContext): PlayerStateType | null {
        const { player, input, delta, elapsed } = ctx;
        const keys = input.getKeys();

        const waterHeight = getWaveHeight(player.position.x, player.position.z, elapsed);
        const groundHeight = player.getGroundHeight();

        // Check if we're touching land while in water
        const isShallow = groundHeight > waterHeight - 0.5;
        // CRITICAL FIX: Only snap if we are vertically close to the ground.
        // Previously, (y <= h + 1) was true even if we were 50m BELOW the cliff edge,
        // causing instant teleportation to the top.
        const distToGround = Math.abs(groundHeight - player.position.y);
        const isNearGround = distToGround < 2.0;

        if (isShallow && isNearGround) {
            // We've reached land - snap to ground (Center = Ground + HalfHeight)
            player.position.y = groundHeight + (PLAYER.CAPSULE_HEIGHT / 2);
            player.velocity.y = 0;
            return PlayerStateType.GROUNDED;
        }

        // Check if we've left the water by jumping/swimming up
        if (player.position.y > waterHeight + 0.3) {
            // ONLY transition to grounded if we are actually near the ground
            // Center should be roughly at ground + halfHeight
            const halfHeight = PLAYER.CAPSULE_HEIGHT / 2;
            if (player.position.y <= groundHeight + halfHeight + 0.5) {
                player.position.y = groundHeight + halfHeight;
                return PlayerStateType.GROUNDED;
            }
            return PlayerStateType.AIRBORNE;
        }

        // Calculate target velocity
        const moveDir = player.getMoveDirection(input);
        let speed = PLAYER.SWIM_SPEED;
        if (keys.sprint) speed *= 1.5;
        if (keys.crouch) speed *= 0.6; // Slower when diving/crouching

        const targetVelX = moveDir.x * speed;
        const targetVelZ = moveDir.z * speed;

        // Apply buoyancy and vertical control
        // Buoyancy calculation
        const depth = waterHeight - player.position.y;

        let buoyancy = 0;
        if (depth > 0) {
            // Apply buoyancy if submerged
            buoyancy = Math.min(depth * 4, 8); // Capped
        } else {
            // Gravity if above water
            buoyancy = depth * 2;
        }

        // Vertical movement controls (Dive/Jump)
        let verticalInput = 0;
        if (keys.jump) verticalInput += 10;
        if (keys.crouch) verticalInput -= 18; // Stronger dive

        const targetVelY = buoyancy + verticalInput;

        player.velocity.x = THREE.MathUtils.lerp(player.velocity.x, targetVelX, delta * 2);
        player.velocity.z = THREE.MathUtils.lerp(player.velocity.z, targetVelZ, delta * 2);
        player.velocity.y = THREE.MathUtils.lerp(player.velocity.y, targetVelY, delta * 6);

        return null;
    }
}

// ===========================================
// AT WHEEL STATE (controlling boat)
// ===========================================
class AtWheelState extends PlayerState {
    type = PlayerStateType.AT_WHEEL;

    enter(ctx: PlayerStateContext): void {
        // Lock player to wheel position
        ctx.player.velocity.set(0, 0, 0);
    }

    exit(_ctx: PlayerStateContext): void { }

    update(ctx: PlayerStateContext): PlayerStateType | null {
        const { player: _player, input } = ctx;

        // Exit wheel on interact
        if (input.wasJustPressed('interact')) {
            return PlayerStateType.GROUNDED;
        }

        // Wheel controls handled by Boat entity

        return null;
    }
}

// ===========================================
// PLAYER CLASS
// ===========================================
export class Player {
    // Position and velocity
    position: THREE.Vector3;
    velocity: THREE.Vector3;
    rotation: THREE.Euler;

    // Camera
    private camera: THREE.PerspectiveCamera;
    private yaw: number = 0;
    private pitch: number = 0;

    // State
    isCrouching: boolean = false;
    currentEyeHeight: number = PLAYER.EYE_HEIGHT;

    // State machine
    private states: Map<PlayerStateType, PlayerState> = new Map();
    private currentState: PlayerState;

    // Visuals
    mesh: THREE.Group;
    private isThirdPerson: boolean = false;

    // Physics
    private physics: PhysicsWorld | null = null;
    private characterController: RAPIER.KinematicCharacterController | null = null;
    private rigidBody: RAPIER.RigidBody | null = null;
    private _collider: RAPIER.Collider | null = null;

    // Parent (for boat)
    parent: THREE.Object3D | null = null;
    localPosition: THREE.Vector3 = new THREE.Vector3();
    private lastParentYaw: number = 0;

    constructor(camera: THREE.PerspectiveCamera, startPosition: THREE.Vector3) {
        this.camera = camera;
        this.position = startPosition.clone();
        this.velocity = new THREE.Vector3();
        this.rotation = new THREE.Euler();

        // Initialize states
        this.states.set(PlayerStateType.GROUNDED, new GroundedState());
        this.states.set(PlayerStateType.AIRBORNE, new AirborneState());
        this.states.set(PlayerStateType.SWIMMING, new SwimmingState());
        this.states.set(PlayerStateType.AT_WHEEL, new AtWheelState());

        this.currentState = this.states.get(PlayerStateType.GROUNDED)!;

        // Initialize mesh
        this.mesh = new THREE.Group();
        this.mesh.visible = false; // Start in First Person (invisible)

        // Body Capsule
        const bodyGeo = new THREE.CapsuleGeometry(PLAYER.CAPSULE_RADIUS, PLAYER.CAPSULE_HEIGHT - 2 * PLAYER.CAPSULE_RADIUS, 4, 8);
        const bodyMat = new THREE.MeshStandardMaterial({ color: 0x00aaff, roughness: 0.8 });
        const body = new THREE.Mesh(bodyGeo, bodyMat);
        // body.position.y = 0; // Centered naturally
        body.castShadow = true;
        this.mesh.add(body);

        // Eyes removed as requested
        /*
        const eyeGeo = new THREE.BoxGeometry(0.1, 0.1, 0.1);
        const eyeMat = new THREE.MeshStandardMaterial({ color: 0xffffff });

        const leftEye = new THREE.Mesh(eyeGeo, eyeMat);
        leftEye.position.set(-0.15, PLAYER.EYE_HEIGHT, -0.2);
        this.mesh.add(leftEye);

        const rightEye = new THREE.Mesh(eyeGeo, eyeMat);
        rightEye.position.set(0.15, PLAYER.EYE_HEIGHT, -0.2);
        this.mesh.add(rightEye);
        */
    }

    async initPhysics(physics: PhysicsWorld): Promise<void> {
        this.physics = physics;
        // Create kinematic body for character controller
        this.rigidBody = physics.createKinematicBody(this.position);

        // Create collider
        // Total height = 2 * halfHeight + 2 * radius. 
        // For height 2.0 and radius 0.35, halfHeight = (2.0 - 0.7) / 2 = 0.65
        const halfH = (PLAYER.CAPSULE_HEIGHT - 2 * PLAYER.CAPSULE_RADIUS) / 2;
        this._collider = physics.addCapsuleCollider(
            this.rigidBody,
            halfH,
            PLAYER.CAPSULE_RADIUS,
            0.0, // friction (handled by controller usually)
            0.0, // restitution
            COLLISION_GROUPS.PLAYER
        );
        // Create character controller with slightly larger offset for robustness
        this.characterController = physics.createCharacterController(0.04);
        this.characterController.setApplyImpulsesToDynamicBodies(false); // CRITICAL: Don't push boat around!
        this.characterController.setSlideEnabled(true);
        this.characterController.setMaxSlopeClimbAngle(45 * Math.PI / 180);
        this.characterController.setMinSlopeSlideAngle(30 * Math.PI / 180);
        this.characterController.enableAutostep(0.3, 0.2, true);
        this.characterController.enableSnapToGround(PLAYER.GROUND_SNAP_DISTANCE);
    }

    update(delta: number, elapsed: number, input: InputManager): void {
        // Update camera rotation from mouse
        this.updateCameraRotation(input);

        // Handle Crouch state
        if (this.currentState.type === PlayerStateType.GROUNDED || this.currentState.type === PlayerStateType.AIRBORNE) {
            this.isCrouching = input.getKeys().crouch;
        } else {
            this.isCrouching = false; // Reset crouch when not grounded/airborne
        }

        // State machine update
        const context: PlayerStateContext = {
            player: this,
            input,
            delta,
            elapsed,
        };

        // Enter state on first frame
        const newState = this.currentState.update(context);

        if (newState !== null) {
            this.transitionTo(newState, context);
        }

        // Apply velocity
        if (this.parent) {
            // ROTATION SYNC: Make player turn with the boat
            const currentParentEuler = new THREE.Euler().setFromQuaternion(this.parent.quaternion, 'YXZ');
            const parentYaw = currentParentEuler.y;
            const yawDelta = parentYaw - this.lastParentYaw;
            this.yaw += yawDelta;
            this.lastParentYaw = parentYaw;

            // We need to convert world-space velocity into local-space of the boat
            // to update localPosition correctly.
            const worldVel = new THREE.Vector3(this.velocity.x, 0, this.velocity.z);

            // Get the boat's rotation only (no position/scale)
            const boatRotation = new THREE.Quaternion();
            this.parent.matrixWorld.decompose(new THREE.Vector3(), boatRotation, new THREE.Vector3());

            // Un-rotate the velocity by the boat's rotation
            const localVel = worldVel.applyQuaternion(boatRotation.invert());

            // Local movement on parent
            this.localPosition.x += localVel.x * delta;
            this.localPosition.z += localVel.z * delta;
            this.localPosition.y += this.velocity.y * delta;

            // World position from parent
            this.position.copy(this.localPosition);
            this.position.applyMatrix4(this.parent.matrixWorld);

            // SYNC PHYSICS: Ensure the character controller body follows the boat
            if (this.rigidBody) {
                this.rigidBody.setNextKinematicTranslation(this.position);
            }
        } else {
            // World movement - use character controller for ALL world states (cliffs, seabed, etc.)
            if (this.rigidBody && this.characterController && this._collider) {
                const displacement = new THREE.Vector3().copy(this.velocity).multiplyScalar(delta);

                // Configure ground snapping and autostep based on state
                if (this.currentState.type === PlayerStateType.GROUNDED) {
                    this.characterController.enableSnapToGround(PLAYER.GROUND_SNAP_DISTANCE);
                    this.characterController.enableAutostep(0.3, 0.2, true);
                } else {
                    this.characterController.disableSnapToGround();
                    this.characterController.disableAutostep();
                }

                this.characterController.computeColliderMovement(
                    this._collider,
                    displacement
                );

                const correctedMovement = this.characterController.computedMovement();
                this.position.x += correctedMovement.x;
                this.position.y += correctedMovement.y;
                this.position.z += correctedMovement.z;

                this.rigidBody.setNextKinematicTranslation(this.position);
            } else {
                // Fallback manual movement
                this.position.x += this.velocity.x * delta;
                this.position.z += this.velocity.z * delta;
                this.position.y += this.velocity.y * delta;
            }
        }

        // Update camera position & rotation (visuals)
        // Adjust for Physics Center vs Feet
        const halfHeight = PLAYER.CAPSULE_HEIGHT / 2;
        // Visual offset removed - physics is now correct
        const eyeOffset = (this.isCrouching ? PLAYER.EYE_HEIGHT * 0.5 : PLAYER.EYE_HEIGHT) - halfHeight;
        const swimOffset = PLAYER.SWIM_EYE_HEIGHT - halfHeight;

        const targetOffset = this.currentState.type === PlayerStateType.SWIMMING
            ? swimOffset : eyeOffset;

        // Smooth height transition
        this.currentEyeHeight = THREE.MathUtils.lerp(this.currentEyeHeight, targetOffset, delta * 15);

        // Sync Mesh
        this.mesh.position.copy(this.position);
        this.mesh.rotation.set(0, this.yaw, 0);

        // Toggle View
        if (input.wasJustPressed('viewToggle')) {
            this.isThirdPerson = !this.isThirdPerson;
            this.mesh.visible = this.isThirdPerson;
        }

        if (this.isThirdPerson) {
            // Third Person Camera
            // Offset: Back 4 units, Up 2 units, rotated by yaw
            const offset = new THREE.Vector3(0, 2, 4);
            offset.applyAxisAngle(new THREE.Vector3(0, 1, 0), this.yaw);

            this.camera.position.copy(this.position).add(offset);

            // Look slightly above player center
            const lookTarget = this.position.clone().add(new THREE.Vector3(0, 1.5, 0));
            this.camera.lookAt(lookTarget);
        } else {
            // First Person Camera
            this.camera.position.set(this.position.x, this.position.y + this.currentEyeHeight, this.position.z);
            this.camera.rotation.set(this.pitch, this.yaw, 0, 'YXZ');
        }
    }

    private transitionTo(stateType: PlayerStateType, context: PlayerStateContext): void {
        const newState = this.states.get(stateType);
        if (!newState) return;

        this.currentState.exit(context);
        this.currentState = newState;
        this.currentState.enter(context);
    }

    private updateCameraRotation(input: InputManager): void {
        const mouse = input.getMouseDelta();

        this.yaw -= mouse.x * PLAYER.MOUSE_SENSITIVITY;
        this.pitch -= mouse.y * PLAYER.MOUSE_SENSITIVITY;

        // Clamp pitch
        this.pitch = Math.max(-PLAYER.PITCH_LIMIT, Math.min(PLAYER.PITCH_LIMIT, this.pitch));
    }

    getMoveDirection(input: InputManager): THREE.Vector3 {
        const keys = input.getKeys();
        const dir = new THREE.Vector3();

        if (keys.forward) dir.z -= 1;
        if (keys.backward) dir.z += 1;
        if (keys.left) dir.x -= 1;
        if (keys.right) dir.x += 1;

        if (dir.length() > 0) {
            dir.normalize();
            // Rotate by camera yaw
            dir.applyAxisAngle(new THREE.Vector3(0, 1, 0), this.yaw);
        }

        return dir;
    }

    getGroundHeight(): number {
        const terrainHeight = getHeightAt(this.position.x, this.position.z);

        // Raycast down to find other physical grounds (like boat deck)
        // Pass this._collider to EXCLUDE it from hitting ourselves!
        if (this.physics && this._collider) {
            const rayOrigin = this.position.clone();
            rayOrigin.y += 0.5; // Start slightly above current pos
            const rayDir = new THREE.Vector3(0, -1, 0);
            const hit = this.physics.raycast(rayOrigin, rayDir, 5.0, this._collider);

            if (hit) {
                const hitPointY = rayOrigin.y - hit.toi;
                // Return the highest of terrain or physical object
                return Math.max(terrainHeight, hitPointY);
            }
        }

        return terrainHeight;
    }

    getCurrentStateType(): PlayerStateType {
        return this.currentState.type;
    }

    // Boarding/dismounting boat
    boardBoat(boatMesh: THREE.Object3D, localPos: THREE.Vector3): void {
        this.parent = boatMesh;
        this.localPosition.copy(localPos);

        // Initialize rotation tracking
        const currentParentEuler = new THREE.Euler().setFromQuaternion(this.parent.quaternion, 'YXZ');
        this.lastParentYaw = currentParentEuler.y;

        // Switch collision group to ignore boat physics (prevents freakout)
        if (this._collider) {
            this._collider.setCollisionGroups(COLLISION_GROUPS.PLAYER_ON_BOAT);
        }
    }

    dismountBoat(): void {
        this.parent = null;

        if (this.rigidBody) {
            this.rigidBody.setNextKinematicTranslation(this.position);
        }

        // Restore normal collision (collide with boat again)
        if (this._collider) {
            this._collider.setCollisionGroups(COLLISION_GROUPS.PLAYER);
        }
    }

    enterWheel(): void {
        const context: PlayerStateContext = {
            player: this,
            input: null!,
            delta: 0,
            elapsed: 0,
        };
        this.transitionTo(PlayerStateType.AT_WHEEL, context);
    }

    exitWheel(): void {
        const context: PlayerStateContext = {
            player: this,
            input: null!,
            delta: 0,
            elapsed: 0,
        };
        this.transitionTo(PlayerStateType.GROUNDED, context);
    }
}
