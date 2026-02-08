/**
 * Input Manager - Handles keyboard, mouse, and pointer lock
 */

export interface InputState {
    forward: boolean;
    backward: boolean;
    left: boolean;
    right: boolean;
    jump: boolean;
    interact: boolean;
    sprint: boolean;
    map: boolean;
    escape: boolean;
    crouch: boolean;
    viewToggle: boolean;
}

export interface MouseState {
    deltaX: number;
    deltaY: number;
    locked: boolean;
}

export class InputManager {
    private canvas: HTMLCanvasElement;
    private keys: InputState;
    private mouse: MouseState;
    private keysJustPressed: Set<string> = new Set();
    private keysJustReleased: Set<string> = new Set();

    constructor(canvas: HTMLCanvasElement) {
        this.canvas = canvas;

        this.keys = {
            forward: false,
            backward: false,
            left: false,
            right: false,
            jump: false,
            interact: false,
            sprint: false,
            map: false,
            escape: false,
            crouch: false,
            viewToggle: false,
        };

        this.mouse = {
            deltaX: 0,
            deltaY: 0,
            locked: false,
        };

        this.setupEventListeners();
    }

    private setupEventListeners(): void {
        window.addEventListener('keydown', this.onKeyDown.bind(this));
        window.addEventListener('keyup', this.onKeyUp.bind(this));
        document.addEventListener('click', this.onClick.bind(this));
        document.addEventListener('pointerlockchange', this.onPointerLockChange.bind(this));
        document.addEventListener('mousemove', this.onMouseMove.bind(this));
    }

    private onClick(): void {
        if (!this.mouse.locked) {
            this.canvas.requestPointerLock();
        }
    }

    private onKeyDown(e: KeyboardEvent): void {
        if (e.repeat) return;

        this.keysJustPressed.add(e.code);
        this.updateKeyState(e.code, true);
    }

    private onKeyUp(e: KeyboardEvent): void {
        this.keysJustReleased.add(e.code);
        this.updateKeyState(e.code, false);
    }

    private updateKeyState(code: string, pressed: boolean): void {
        switch (code) {
            case 'KeyW':
            case 'KeyZ': // AZERTY
            case 'ArrowUp':
                this.keys.forward = pressed;
                break;
            case 'KeyS':
            case 'ArrowDown':
                this.keys.backward = pressed;
                break;
            case 'KeyA':
            case 'KeyQ': // AZERTY
            case 'ArrowLeft':
                this.keys.left = pressed;
                break;
            case 'KeyD':
            case 'ArrowRight':
                this.keys.right = pressed;
                break;
            case 'Space':
                this.keys.jump = pressed;
                break;
            case 'KeyE':
                this.keys.interact = pressed;
                break;
            case 'ShiftLeft':
            case 'ShiftRight':
                this.keys.sprint = pressed;
                break;
            case 'KeyM':
                this.keys.map = pressed;
                break;
            case 'Escape':
                this.keys.escape = pressed;
                break;
            case 'ControlLeft':
            case 'ControlRight':
                this.keys.crouch = pressed;
                break;
            case 'AltLeft':
            case 'AltRight':
                this.keys.viewToggle = pressed;
                break;
        }
    }

    private onPointerLockChange(): void {
        this.mouse.locked = document.pointerLockElement === this.canvas;
    }

    private onMouseMove(e: MouseEvent): void {
        if (!this.mouse.locked) return;
        this.mouse.deltaX += e.movementX;
        this.mouse.deltaY += e.movementY;
    }

    // Called at end of each frame
    endFrame(): void {
        this.mouse.deltaX = 0;
        this.mouse.deltaY = 0;
        this.keysJustPressed.clear();
        this.keysJustReleased.clear();
    }

    isLocked(): boolean {
        return this.mouse.locked;
    }

    wasJustPressed(key: keyof InputState): boolean {
        const codes = this.getCodesForKey(key);
        return codes.some(code => this.keysJustPressed.has(code));
    }

    wasJustReleased(key: keyof InputState): boolean {
        const codes = this.getCodesForKey(key);
        return codes.some(code => this.keysJustReleased.has(code));
    }

    private getCodesForKey(key: keyof InputState): string[] {
        const keyMap: Record<keyof InputState, string[]> = {
            forward: ['KeyW', 'KeyZ', 'ArrowUp'],
            backward: ['KeyS', 'ArrowDown'],
            left: ['KeyA', 'KeyQ', 'ArrowLeft'],
            right: ['KeyD', 'ArrowRight'],
            jump: ['Space'],
            interact: ['KeyE'],
            sprint: ['ShiftLeft', 'ShiftRight'],
            map: ['KeyM'],
            escape: ['Escape'],
            crouch: ['ControlLeft', 'ControlRight'],
            viewToggle: ['AltLeft', 'AltRight'],
        };
        return keyMap[key] || [];
    }

    getKeys(): InputState {
        return this.keys;
    }

    getMouse(): MouseState {
        return this.mouse;
    }

    getMouseDelta(): { x: number; y: number } {
        return { x: this.mouse.deltaX, y: this.mouse.deltaY };
    }
}
