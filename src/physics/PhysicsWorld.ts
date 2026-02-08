/**
 * Physics World - Rapier.js integration for robust physics
 */
import RAPIER from '@dimforge/rapier3d-compat';
import * as THREE from 'three';


export class PhysicsWorld {
    private world!: RAPIER.World;
    private initialized: boolean = false;

    // Maps to sync Three.js objects with Rapier bodies
    private rigidBodyMap: Map<THREE.Object3D, RAPIER.RigidBody> = new Map();
    private colliderMap: Map<THREE.Object3D, RAPIER.Collider> = new Map();

    // Pending operations before init
    private pendingOperations: (() => void)[] = [];

    async init(): Promise<void> {
        await RAPIER.init();

        this.world = new RAPIER.World({ x: 0, y: -9.81, z: 0 });
        this.initialized = true;

        // Execute pending operations
        for (const op of this.pendingOperations) {
            op();
        }
        this.pendingOperations = [];
    }

    isReady(): boolean {
        return this.initialized;
    }

    getWorld(): RAPIER.World {
        return this.world;
    }

    // ===========================================
    // RIGID BODY CREATION
    // ===========================================

    createDynamicBody(position: THREE.Vector3): RAPIER.RigidBody {
        const bodyDesc = RAPIER.RigidBodyDesc.dynamic()
            .setTranslation(position.x, position.y, position.z);
        return this.world.createRigidBody(bodyDesc);
    }

    createKinematicBody(position: THREE.Vector3): RAPIER.RigidBody {
        const bodyDesc = RAPIER.RigidBodyDesc.kinematicPositionBased()
            .setTranslation(position.x, position.y, position.z);
        return this.world.createRigidBody(bodyDesc);
    }

    createStaticBody(position: THREE.Vector3): RAPIER.RigidBody {
        const bodyDesc = RAPIER.RigidBodyDesc.fixed()
            .setTranslation(position.x, position.y, position.z);
        return this.world.createRigidBody(bodyDesc);
    }

    // ===========================================
    // COLLIDER CREATION
    // ===========================================

    addCapsuleCollider(
        body: RAPIER.RigidBody,
        halfHeight: number,
        radius: number,
        friction: number = 0.5,
        restitution: number = 0.0,
        collisionGroups?: number
    ): RAPIER.Collider {
        const colliderDesc = RAPIER.ColliderDesc.capsule(halfHeight, radius)
            .setFriction(friction)
            .setRestitution(restitution);

        if (collisionGroups !== undefined) {
            colliderDesc.setCollisionGroups(collisionGroups);
        }

        return this.world.createCollider(colliderDesc, body);
    }

    addBoxCollider(
        body: RAPIER.RigidBody,
        halfExtents: THREE.Vector3,
        friction: number = 0.5,
        restitution: number = 0.0,
        collisionGroups?: number
    ): RAPIER.Collider {
        const colliderDesc = RAPIER.ColliderDesc.cuboid(
            halfExtents.x,
            halfExtents.y,
            halfExtents.z
        )
            .setFriction(friction)
            .setRestitution(restitution);

        if (collisionGroups !== undefined) {
            colliderDesc.setCollisionGroups(collisionGroups);
        }

        return this.world.createCollider(colliderDesc, body);
    }

    addHeightfieldCollider(
        heights: Float32Array,
        nrows: number,
        ncols: number,
        scale: THREE.Vector3,
        position: THREE.Vector3 = new THREE.Vector3(0, 0, 0),
        friction: number = 0.5,
        restitution: number = 0.0,
        collisionGroups?: number
    ): RAPIER.Collider {
        const bodyDesc = RAPIER.RigidBodyDesc.fixed()
            .setTranslation(position.x, position.y, position.z);
        const body = this.world.createRigidBody(bodyDesc);

        const colliderDesc = RAPIER.ColliderDesc.heightfield(
            nrows - 1,
            ncols - 1,
            heights,
            { x: scale.x, y: scale.y, z: scale.z }
        )
            .setFriction(friction)
            .setRestitution(restitution);

        if (collisionGroups !== undefined) {
            colliderDesc.setCollisionGroups(collisionGroups);
        }

        return this.world.createCollider(colliderDesc, body);
    }

    // ===========================================
    // CHARACTER CONTROLLER
    // ===========================================

    createCharacterController(offset: number = 0.01): RAPIER.KinematicCharacterController {
        return this.world.createCharacterController(offset);
    }

    // ===========================================
    // SYNC & UPDATE
    // ===========================================

    step(): void {
        if (!this.initialized) return;
        this.world.step();
    }

    /**
     * Sync a Three.js object with its Rapier rigid body
     */
    syncToThree(mesh: THREE.Object3D, body: RAPIER.RigidBody): void {
        const pos = body.translation();
        const rot = body.rotation();

        mesh.position.set(pos.x, pos.y, pos.z);
        mesh.quaternion.set(rot.x, rot.y, rot.z, rot.w);
    }

    /**
     * Register a mesh-body pair for automatic syncing
     */
    register(mesh: THREE.Object3D, body: RAPIER.RigidBody): void {
        this.rigidBodyMap.set(mesh, body);
    }

    /**
     * Update all registered dynamic bodies
     */
    syncAllToThree(): void {
        for (const [mesh, body] of this.rigidBodyMap) {
            if (!body.isFixed()) {
                this.syncToThree(mesh, body);
            }
        }
    }

    // ===========================================
    // RAYCASTING
    // ===========================================

    raycast(
        origin: THREE.Vector3,
        direction: THREE.Vector3,
        maxDistance: number,
        excludeCollider?: RAPIER.Collider
    ): RAPIER.RayColliderToi | null {
        if (!this.initialized) return null;

        const ray = new RAPIER.Ray(
            { x: origin.x, y: origin.y, z: origin.z },
            { x: direction.x, y: direction.y, z: direction.z }
        );

        return this.world.castRay(
            ray,
            maxDistance,
            true,
            undefined,
            undefined,
            excludeCollider
        );
    }

    // ===========================================
    // CLEANUP
    // ===========================================

    removeBody(body: RAPIER.RigidBody): void {
        this.world.removeRigidBody(body);
    }

    clear(): void {
        // Remove all bodies
        for (const body of this.rigidBodyMap.values()) {
            this.world.removeRigidBody(body);
        }
        this.rigidBodyMap.clear();
        this.colliderMap.clear();
    }
}

// Singleton instance
let physicsWorld: PhysicsWorld | null = null;

export async function initPhysics(): Promise<PhysicsWorld> {
    if (!physicsWorld) {
        physicsWorld = new PhysicsWorld();
        await physicsWorld.init();
    }
    return physicsWorld;
}

export function getPhysicsWorld(): PhysicsWorld | null {
    return physicsWorld;
}
