/**
 * Boat - Sailing vessel with buoyancy physics and wind simulation
 */
import * as THREE from 'three';
import RAPIER from '@dimforge/rapier3d-compat';
import { PhysicsWorld } from '../physics/PhysicsWorld';
import { getWaveHeight } from '../world/Ocean';
import { BOAT } from '../config/constants';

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
    velocity: THREE.Vector3 = new THREE.Vector3();
    angularVelocity: number = 0;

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
            { localPos: new THREE.Vector3(-halfW, 0, -halfL), force: 1 },
            { localPos: new THREE.Vector3(halfW, 0, -halfL), force: 1 },
            { localPos: new THREE.Vector3(-halfW, 0, halfL), force: 1 },
            { localPos: new THREE.Vector3(halfW, 0, halfL), force: 1 },
            { localPos: new THREE.Vector3(0, 0, 0), force: 2 }, // Center, more force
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
        const mastGeo = new THREE.CylinderGeometry(0.1, 0.15, 8, 8);
        const mast = new THREE.Mesh(mastGeo, woodMat);
        mast.position.set(0, 5, 0);
        mast.castShadow = true;
        this.mesh.add(mast);

        // Sail
        const sailGeo = new THREE.PlaneGeometry(3, 5);
        const sailMat = new THREE.MeshStandardMaterial({
            color: 0xf5f5dc,
            side: THREE.DoubleSide,
            roughness: 0.9,
        });
        this.sail = new THREE.Mesh(sailGeo, sailMat);
        this.sail.position.set(0, 5, 0);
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
        this.rigidBody.setLinearDamping(0.5);
        this.rigidBody.setAngularDamping(0.8);

        // Add hull collider
        physics.addBoxCollider(
            this.rigidBody,
            new THREE.Vector3(BOAT.WIDTH / 2, 0.6, BOAT.LENGTH / 2)
        );

        physics.register(this.mesh, this.rigidBody);

        // Set initial position
        this.mesh.position.copy(position);
    }

    update(delta: number, elapsed: number, isControlled: boolean): void {
        // Update buoyancy
        this.updateBuoyancy(elapsed, delta);

        // Update sail animation
        this.updateSail(delta);

        // Update rudder
        if (this.rudder) {
            this.rudder.rotation.y = this.rudderAngle * Math.PI * 0.25;
        }

        // Update wheel animation
        if (this.wheel && isControlled) {
            this.wheel.rotation.z = this.rudderAngle * Math.PI * 0.3;
        }

        // Apply sailing forces if controlled
        if (isControlled && this.sailAmount > 0) {
            this.applySailingForces(delta);
        }

        // Apply velocity to position (simplified, Rapier would handle this)
        this.mesh.position.x += this.velocity.x * delta;
        this.mesh.position.z += this.velocity.z * delta;
        this.mesh.rotation.y += this.angularVelocity * delta;

        // Deceleration
        this.velocity.multiplyScalar(1 - BOAT.DECELERATION * delta * 0.1);
        this.angularVelocity *= 0.95;
    }

    private updateBuoyancy(elapsed: number, delta: number): void {
        let totalForce = 0;
        let tiltX = 0;
        let tiltZ = 0;

        for (const point of this.buoyancyPoints) {
            // Transform local point to world
            const worldPos = point.localPos.clone();
            worldPos.applyMatrix4(this.mesh.matrixWorld);

            const waterHeight = getWaveHeight(worldPos.x, worldPos.z, elapsed);
            const submersion = waterHeight - worldPos.y;

            if (submersion > 0) {
                const force = submersion * point.force * 15;
                totalForce += force;

                // Calculate tilt based on point position
                tiltX += point.localPos.x * force * 0.1;
                tiltZ += point.localPos.z * force * 0.1;
            }
        }

        // Apply buoyancy
        const gravity = 9.81;
        const netForce = totalForce - gravity;
        this.mesh.position.y += netForce * delta * 0.1;

        // Apply tilt smoothly
        const targetTiltX = -tiltX * 0.02;
        const targetTiltZ = tiltZ * 0.02;

        this.mesh.rotation.x += (targetTiltX - this.mesh.rotation.x) * delta * 2;
        this.mesh.rotation.z += (targetTiltZ - this.mesh.rotation.z) * delta * 2;
    }

    private updateSail(_delta: number): void {
        if (!this.sail) return;

        // Scale sail based on sail amount
        this.sail.scale.y = 0.1 + this.sailAmount * 0.9;
        this.sail.position.y = 3 + this.sailAmount * 2;
    }

    private applySailingForces(delta: number): void {
        // Forward direction
        const forward = new THREE.Vector3(0, 0, 1);
        forward.applyQuaternion(this.mesh.quaternion);

        // Apply thrust based on sail
        const thrust = this.sailAmount * BOAT.MAX_SPEED * BOAT.ACCELERATION * delta;
        this.velocity.x += forward.x * thrust;
        this.velocity.z += forward.z * thrust;

        // Apply steering
        this.angularVelocity += this.rudderAngle * BOAT.TURN_SPEED * delta;

        // Cap speed
        const speed = Math.sqrt(this.velocity.x * this.velocity.x + this.velocity.z * this.velocity.z);
        if (speed > BOAT.MAX_SPEED * this.sailAmount) {
            this.velocity.normalize().multiplyScalar(BOAT.MAX_SPEED * this.sailAmount);
        }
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

        const halfW = BOAT.WIDTH / 2 + 0.5;
        const halfL = BOAT.LENGTH / 2 + 0.5;

        return (
            Math.abs(local.x) < halfW &&
            Math.abs(local.z) < halfL &&
            local.y > BOAT.DECK_HEIGHT &&
            local.y < BOAT.DECK_HEIGHT + 3
        );
    }
}
