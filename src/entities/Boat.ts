/**
 * Boat - Sailing vessel with buoyancy physics and wind simulation
 */
import * as THREE from 'three';
import RAPIER from '@dimforge/rapier3d-compat';
import { PhysicsWorld } from '../physics/PhysicsWorld';
import { getWaveHeight } from '../world/Ocean';
import { BOAT, COLLISION_GROUPS } from '../config/constants';

// ===========================================
// BUOYANCY POINTS
// ===========================================
interface BuoyancyPoint {
    localPos: THREE.Vector3;
    force: number;
}

// ===========================================
// BOAT CLASS
// ===========================================
export class Boat {
    mesh: THREE.Group;

    // Sail state
    sailAmount: number = 0; // 0 = lowered, 1 = fully raised
    rudderAngle: number = 0; // -1 to 1

    // Physics
    private rigidBody: RAPIER.RigidBody | null = null;

    // Buoyancy sample points
    private buoyancyPoints: BuoyancyPoint[] = [];

    // Parts for animation
    private sail: THREE.Object3D | null = null;
    private rudder: THREE.Object3D | null = null;
    private wheel: THREE.Object3D | null = null;

    constructor() {
        this.mesh = new THREE.Group();

        // Setup buoyancy points (corners + center)
        const halfL = BOAT.LENGTH / 2;
        const halfW = BOAT.WIDTH / 2;

        this.buoyancyPoints = [
            { localPos: new THREE.Vector3(-halfW, 0.2, -halfL), force: 2 },
            { localPos: new THREE.Vector3(halfW, 0.2, -halfL), force: 2 },
            { localPos: new THREE.Vector3(-halfW, 0.2, halfL), force: 2 },
            { localPos: new THREE.Vector3(halfW, 0.2, halfL), force: 2 },
            { localPos: new THREE.Vector3(0, 0.1, 0), force: 4 }, // Center, more force
        ];

        this.buildMesh();
    }

    private buildMesh(): void {
        // Hull
        const hullShape = new THREE.Shape();
        const w = BOAT.WIDTH / 2;
        const l = BOAT.LENGTH / 2;

        hullShape.moveTo(-w * 0.8, -l);
        hullShape.quadraticCurveTo(-w, 0, -w * 0.6, l * 0.8);
        hullShape.lineTo(0, l);
        hullShape.lineTo(w * 0.6, l * 0.8);
        hullShape.quadraticCurveTo(w, 0, w * 0.8, -l);
        hullShape.lineTo(-w * 0.8, -l);

        const hullGeo = new THREE.ExtrudeGeometry(hullShape, {
            depth: 1.2,
            bevelEnabled: true,
            bevelThickness: 0.15,
            bevelSize: 0.1,
            bevelSegments: 2,
        });
        hullGeo.rotateX(-Math.PI / 2);
        hullGeo.translate(0, 0.3, 0);

        const woodMat = new THREE.MeshStandardMaterial({
            color: 0x8b4513,
            roughness: 0.8,
        });

        const hull = new THREE.Mesh(hullGeo, woodMat);
        hull.castShadow = true;
        hull.receiveShadow = true;
        this.mesh.add(hull);

        // Deck
        const deckGeo = new THREE.BoxGeometry(BOAT.WIDTH * 0.9, 0.1, BOAT.LENGTH * 0.85);
        const deck = new THREE.Mesh(deckGeo, woodMat);
        deck.position.y = 1.1;
        deck.castShadow = true;
        this.mesh.add(deck);

        // Mast
        const mastGeo = new THREE.CylinderGeometry(0.15, 0.25, 16, 8);
        const mast = new THREE.Mesh(mastGeo, woodMat);
        mast.position.set(0, 8, 0); // Center at y=8, so it goes from 0 to 16
        mast.castShadow = true;
        this.mesh.add(mast);

        // Sail
        const sailGeo = new THREE.PlaneGeometry(8, 12);
        const sailMat = new THREE.MeshStandardMaterial({
            color: 0xf5f5dc,
            side: THREE.DoubleSide,
            roughness: 0.9,
        });
        this.sail = new THREE.Mesh(sailGeo, sailMat);
        this.sail.position.set(0, 10, 0);
        this.sail.rotation.y = Math.PI / 2;
        this.sail.castShadow = true;
        this.mesh.add(this.sail);

        // Wheel
        const wheelGroup = new THREE.Group();
        const wheelCore = new THREE.Mesh(
            new THREE.CylinderGeometry(0.05, 0.05, 0.3, 8),
            woodMat
        );
        wheelCore.rotation.x = Math.PI / 2;
        wheelGroup.add(wheelCore);

        // Wheel spokes
        for (let i = 0; i < 8; i++) {
            const spoke = new THREE.Mesh(
                new THREE.CylinderGeometry(0.02, 0.02, 0.4, 6),
                woodMat
            );
            spoke.rotation.z = Math.PI / 2;
            spoke.rotation.y = (i / 8) * Math.PI * 2;
            spoke.position.x = Math.cos((i / 8) * Math.PI * 2) * 0.2;
            spoke.position.y = Math.sin((i / 8) * Math.PI * 2) * 0.2;
            wheelGroup.add(spoke);
        }

        // Wheel rim
        const rimGeom = new THREE.TorusGeometry(0.4, 0.03, 8, 24);
        const rim = new THREE.Mesh(rimGeom, woodMat);
        wheelGroup.add(rim);

        wheelGroup.position.set(
            BOAT.WHEEL_LOCAL_POSITION.x,
            BOAT.WHEEL_LOCAL_POSITION.y + 1,
            BOAT.WHEEL_LOCAL_POSITION.z
        );
        this.wheel = wheelGroup;
        this.mesh.add(wheelGroup);

        // Rudder
        const rudderGeo = new THREE.BoxGeometry(0.1, 1.5, 0.8);
        this.rudder = new THREE.Mesh(rudderGeo, woodMat);
        this.rudder.position.set(0, 0, -BOAT.LENGTH / 2 - 0.2);
        this.mesh.add(this.rudder);
    }

    async initPhysics(physics: PhysicsWorld, position: THREE.Vector3): Promise<void> {
        // Create dynamic body for the boat
        this.rigidBody = physics.createDynamicBody(position);
        this.rigidBody.setLinearDamping(0.3); // Reduced from 0.5
        this.rigidBody.setAngularDamping(0.1); // significantly reduced from 0.8 for easier pivoting

        // Add hull collider with LOW friction and smaller height (0.4) to avoid "digging" into floor
        physics.addBoxCollider(
            this.rigidBody,
            new THREE.Vector3(BOAT.WIDTH / 2, 0.4, BOAT.LENGTH / 2),
            0.05, // Even lower friction
            0.0,
            COLLISION_GROUPS.BOAT
        );

        physics.register(this.mesh, this.rigidBody);

        // Set initial position
        this.mesh.position.copy(position);
    }

    // Physics update (called at fixed timestep)
    physicsUpdate(fixedDelta: number, elapsed: number): void {
        if (!this.rigidBody) return;

        // Update buoyancy
        this.updateBuoyancy(elapsed, fixedDelta);

        // Apply sailing forces (autonomous movement if sails are raised)
        if (this.sailAmount > 0) {
            this.applySailingForces(fixedDelta);
        }
    }

    update(delta: number, _elapsed: number, isControlled: boolean): void {
        if (!this.rigidBody) return;

        // Visual smoothing: Interpolate mesh position and rotation from rigid body
        const t = this.rigidBody.translation();
        const r = this.rigidBody.rotation();

        // Slightly LERP the visuals to eliminate high-frequency physics jitter
        // Using a high alpha (0.4) to keep it responsive but filter out the "buzz"
        const lerpAlpha = Math.min(1.0, delta * 25);
        this.mesh.position.lerp(new THREE.Vector3(t.x, t.y, t.z), lerpAlpha);
        this.mesh.quaternion.slerp(new THREE.Quaternion(r.x, r.y, r.z, r.w), lerpAlpha);

        // Update sail animation
        this.updateSail(delta);

        // Update parts
        if (this.rudder) {
            this.rudder.rotation.y = this.rudderAngle * Math.PI * 0.25;
        }

        if (this.wheel && isControlled) {
            this.wheel.rotation.z = this.rudderAngle * Math.PI * 0.3;
        }
    }

    private updateBuoyancy(elapsed: number, delta: number): void {
        if (!this.rigidBody) return;

        let totalForce = 0;

        // Get average water height at boat position
        const avgWaterHeight = getWaveHeight(this.mesh.position.x, this.mesh.position.z, elapsed);

        // Target height: deck well above water
        const targetY = avgWaterHeight + 1.2;

        for (const point of this.buoyancyPoints) {
            // Transform local point to world
            const worldPos = point.localPos.clone();
            worldPos.applyMatrix4(this.mesh.matrixWorld);

            const waterHeight = getWaveHeight(worldPos.x, worldPos.z, elapsed);
            const submersion = waterHeight - worldPos.y;

            if (submersion > 0) {
                // Physical force proportional to submersion
                // Mass is ~200, so we need several thousand units of force to lift
                const force = submersion * point.force * 1000.0;
                // Construct impulse vector (upward)
                const impulse = { x: 0, y: force * delta, z: 0 };
                // Apply impulse at world position of buoyancy point
                this.rigidBody.applyImpulseAtPoint(
                    impulse,
                    { x: worldPos.x, y: worldPos.y, z: worldPos.z },
                    true
                );

                totalForce += force;
            }
        }

        // Spring force to keep boat generally at water level if far away
        const heightDiff = targetY - this.mesh.position.y;
        if (Math.abs(heightDiff) > 0.01) {
            const springForce = heightDiff * 2500.0;
            this.rigidBody.applyImpulse({ x: 0, y: springForce * delta, z: 0 }, true);
        }

        // Upright stabilization torque (gyroscope effect)
        const currentParentEuler = new THREE.Euler().setFromQuaternion(this.rigidBody.rotation() as any, 'YXZ');
        const currentTiltX = currentParentEuler.x;
        const currentTiltZ = currentParentEuler.z;

        if (Math.abs(currentTiltX) > 0.01 || Math.abs(currentTiltZ) > 0.01) {
            const stabilizationTorque = {
                x: -currentTiltX * 500.0, // Increased for stability
                y: 0,
                z: -currentTiltZ * 500.0
            };
            this.rigidBody.applyTorqueImpulse(
                { x: stabilizationTorque.x * delta, y: 0, z: stabilizationTorque.z * delta },
                true
            );
        }

        // Add additional dampings while in water (increased to stabilize rocking)
        const pos = this.rigidBody.translation();
        if (pos.y < avgWaterHeight + 1.5) {
            this.rigidBody.setLinearDamping(0.8);
            this.rigidBody.setAngularDamping(2.5); // Boosted for high speed stability
        } else {
            this.rigidBody.setLinearDamping(0.3);
            this.rigidBody.setAngularDamping(0.5);
        }
    }

    // lastY removed as it's handled by physics now


    private updateSail(_delta: number): void {
        if (!this.sail) return;

        // Scale sail based on sail amount
        this.sail.scale.y = 0.1 + this.sailAmount * 0.9;
        this.sail.position.y = 4 + this.sailAmount * 6;
    }

    private applySailingForces(delta: number): void {
        if (!this.rigidBody) return;

        // Forward direction
        const forward = new THREE.Vector3(0, 0, 1);
        forward.applyQuaternion(this.mesh.quaternion);

        // Apply thrust
        const thrustIntensity = this.sailAmount * BOAT.MAX_SPEED * 30.0;
        this.rigidBody.applyImpulse(
            { x: forward.x * thrustIntensity * delta, y: 0, z: forward.z * thrustIntensity * delta },
            true
        );

        // Apply steering torque - massive boost at low speeds to help escape being stuck
        const linVel = this.rigidBody.linvel();
        const currentSpeed = Math.sqrt(linVel.x * linVel.x + linVel.z * linVel.z);
        const lowSpeedBoost = Math.max(1.0, 3.0 - currentSpeed / 2.0); // Boost up to 3x when slow

        const torqueIntensity = -this.rudderAngle * BOAT.TURN_SPEED * 350.0 * lowSpeedBoost; // Inverted sign to fix controls
        this.rigidBody.applyTorqueImpulse(
            { x: 0, y: torqueIntensity * delta, z: 0 },
            true
        );
    }

    getLinearVelocity(): { x: number; y: number; z: number } {
        if (!this.rigidBody) return { x: 0, y: 0, z: 0 };
        return this.rigidBody.linvel();
    }

    // Controls
    raiseSail(_delta: number): void {
        this.sailAmount = Math.min(1, this.sailAmount + BOAT.SAIL_RAISE_SPEED);
    }

    lowerSail(_delta: number): void {
        this.sailAmount = Math.max(0, this.sailAmount - BOAT.SAIL_RAISE_SPEED);
    }

    steer(amount: number): void {
        this.rudderAngle = Math.max(-1, Math.min(1, amount));
    }

    // Get wheel world position for player interaction
    getWheelWorldPosition(): THREE.Vector3 {
        const pos = new THREE.Vector3(
            BOAT.WHEEL_LOCAL_POSITION.x,
            BOAT.WHEEL_LOCAL_POSITION.y + 1,
            BOAT.WHEEL_LOCAL_POSITION.z
        );
        pos.applyMatrix4(this.mesh.matrixWorld);
        return pos;
    }

    // Check if player is on deck
    isOnDeck(worldPos: THREE.Vector3): boolean {
        // Transform to local
        const local = worldPos.clone();
        const inverseMatrix = new THREE.Matrix4().copy(this.mesh.matrixWorld).invert();
        local.applyMatrix4(inverseMatrix);

        const halfW = BOAT.WIDTH / 2 + 0.8; // Added slack
        const halfL = BOAT.LENGTH / 2 + 0.8; // Added slack

        return (
            Math.abs(local.x) < halfW &&
            Math.abs(local.z) < halfL &&
            local.y > BOAT.DECK_HEIGHT - 0.5 && // More height slack
            local.y < BOAT.DECK_HEIGHT + 4.0 // Higher limit
        );
    }
}
