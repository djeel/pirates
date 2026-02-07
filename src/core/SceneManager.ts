/**
 * Scene Manager - Entity management and updates
 */
import * as THREE from 'three';

export interface Entity {
    mesh: THREE.Object3D;
    update?: (delta: number, elapsed: number) => void;
    fixedUpdate?: (fixedDelta: number) => void;
    dispose?: () => void;
}

export class SceneManager {
    private scene: THREE.Scene;
    private entities: Map<string, Entity> = new Map();

    constructor(scene: THREE.Scene) {
        this.scene = scene;
    }

    add(id: string, entity: Entity): void {
        if (this.entities.has(id)) {
            console.warn(`Entity "${id}" already exists, replacing`);
            this.remove(id);
        }
        this.entities.set(id, entity);
        this.scene.add(entity.mesh);
    }

    remove(id: string): void {
        const entity = this.entities.get(id);
        if (entity) {
            this.scene.remove(entity.mesh);
            entity.dispose?.();
            this.entities.delete(id);
        }
    }

    get(id: string): Entity | undefined {
        return this.entities.get(id);
    }

    // Called every render frame (variable timestep)
    update(delta: number, elapsed: number): void {
        for (const entity of this.entities.values()) {
            entity.update?.(delta, elapsed);
        }
    }

    // Called at fixed physics rate
    fixedUpdate(fixedDelta: number): void {
        for (const entity of this.entities.values()) {
            entity.fixedUpdate?.(fixedDelta);
        }
    }

    getScene(): THREE.Scene {
        return this.scene;
    }

    clear(): void {
        for (const id of this.entities.keys()) {
            this.remove(id);
        }
    }
}
