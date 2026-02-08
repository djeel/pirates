import * as THREE from 'three';

export class HUD {
    private container: HTMLElement;
    private compass: HTMLElement;
    private compassStrip: HTMLElement;
    private speedIndicator: HTMLElement;
    private crosshair: HTMLElement;
    private interactPrompt: HTMLElement;
    private coords: HTMLElement;

    constructor(parent: HTMLElement) {
        this.container = document.createElement('div');
        this.container.className = 'hud-container';
        parent.appendChild(this.container);

        // --- Compass (Modern AAA style - horizontal strip) ---
        const compassBg = document.createElement('div');
        compassBg.className = 'hud-compass-bg';

        this.compass = document.createElement('div');
        this.compass.className = 'hud-compass';

        this.compassStrip = document.createElement('div');
        this.compassStrip.className = 'hud-compass-strip';
        // Add markers
        const markers = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
        for (let i = 0; i < markers.length * 3; i++) {
            const marker = document.createElement('div');
            marker.className = 'hud-compass-marker';
            const label = markers[i % markers.length];
            marker.innerHTML = `<span>${label}</span>`;
            this.compassStrip.appendChild(marker);
        }

        this.compass.appendChild(this.compassStrip);
        compassBg.appendChild(this.compass);

        // Compass central notch
        const notch = document.createElement('div');
        notch.className = 'hud-compass-notch';
        compassBg.appendChild(notch);

        this.container.appendChild(compassBg);

        // --- Boat Status (Bottom Right) ---
        const boatStatus = document.createElement('div');
        boatStatus.className = 'hud-boat-status';

        this.speedIndicator = document.createElement('div');
        this.speedIndicator.className = 'hud-speed';
        this.speedIndicator.innerHTML = '<span class="value">0</span><span class="unit">KTS</span>';

        boatStatus.appendChild(this.speedIndicator);
        this.container.appendChild(boatStatus);

        // --- Crosshair ---
        this.crosshair = document.createElement('div');
        this.crosshair.className = 'hud-crosshair';
        this.container.appendChild(this.crosshair);

        // --- Interaction Prompt ---
        this.interactPrompt = document.createElement('div');
        this.interactPrompt.className = 'hud-interact';
        this.interactPrompt.innerHTML = '<span class="key">E</span> Interact';
        this.interactPrompt.innerHTML = '<span class="key">E</span> Interact';
        this.container.appendChild(this.interactPrompt);

        // --- Debug Coordinates (Top Left) ---
        this.coords = document.createElement('div');
        this.coords.className = 'hud-coords';
        this.coords.style.position = 'absolute';
        this.coords.style.top = '10px';
        this.coords.style.left = '10px';
        this.coords.style.color = 'white';
        this.coords.style.fontFamily = 'monospace';
        this.coords.style.fontSize = '12px';
        this.coords.style.pointerEvents = 'none';
        this.coords.style.textShadow = '1px 1px 0 #000';
        this.container.appendChild(this.coords);

        // Hide by default
        this.boatStatusVisible = false;
        this.updateBoatStatusVisibility(false);
    }

    private boatStatusVisible: boolean = false;

    update(camera: THREE.Camera, boatSpeed: number = 0, sailLevel: number = 0, canInteract: boolean = false, position?: THREE.Vector3): void {
        // --- Update Compass ---
        // Get camera yaw
        const forward = new THREE.Vector3(0, 0, -1);
        forward.applyQuaternion(camera.quaternion);
        const yaw = Math.atan2(forward.x, forward.z);
        // Create infinite scroll effect:
        // Strip has 3 sets of markers (0-33%, 33-66%, 66-100%).
        // We map heading 0-360 to the middle set (33-66%).
        const degree = (yaw * 180 / Math.PI + 180) % 360;
        const normalizedHeading = degree / 360; // 0 to 1
        const offset = 33.333 + (normalizedHeading * 33.333);
        this.compassStrip.style.transform = `translateX(${-offset}%)`;

        // --- Update Boat Status ---
        const knots = Math.round(boatSpeed * 1.94);
        this.speedIndicator.querySelector('.value')!.textContent = knots.toString();

        // --- Update Interact Prompt ---
        if (canInteract) {
            this.interactPrompt.classList.add('visible');
        } else {
            this.interactPrompt.classList.remove('visible');
        }

        // --- Update Coordinates ---
        if (position) {
            this.coords.innerText = `X: ${position.x.toFixed(1)}  Y: ${position.y.toFixed(1)}  Z: ${position.z.toFixed(1)}`;
        }
    }

    updateBoatStatusVisibility(visible: boolean): void {
        const boatStatus = this.container.querySelector('.hud-boat-status') as HTMLElement;
        if (visible) {
            boatStatus.classList.add('visible');
        } else {
            boatStatus.classList.remove('visible');
        }
    }
}
