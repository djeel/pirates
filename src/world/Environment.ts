/**
 * Environment - Sky, Sun/Moon, and atmospheric effects with day/night cycle
 * Inspired by threex.daynight patterns
 */
import * as THREE from 'three';

// Day cycle speed: 1.0 = 1 real second = 1 game minute
// 10.0 = 10x faster (full 24h cycle in ~2.4 real minutes)
const DAY_CYCLE_SPEED = 3.0;

export interface EnvironmentData {
    skybox: THREE.Mesh;
    starField: THREE.Points;
    sun: THREE.DirectionalLight;
    sunMesh: THREE.Mesh;
    moonMesh: THREE.Mesh;
    ambient: THREE.AmbientLight;
    update: (elapsed: number) => void;
    getTimeOfDay: () => number;
}

// Determine current phase from sun angle
function getCurrentPhase(sunAngle: number): 'day' | 'twilight' | 'night' {
    const sinAngle = Math.sin(sunAngle);
    if (sinAngle > 0) return 'day';
    if (sinAngle > Math.sin(-Math.PI / 6)) return 'twilight';
    return 'night';
}

export function createEnvironment(scene: THREE.Scene): EnvironmentData {
    // =========================================
    // SKY DOME - Gradient shader
    // =========================================
    const skyGeo = new THREE.SphereGeometry(800, 32, 32);
    const skyMat = new THREE.ShaderMaterial({
        uniforms: {
            topColor: { value: new THREE.Color(0x0088ff) },
            bottomColor: { value: new THREE.Color(0xffffff) },
            offset: { value: 400 },
            exponent: { value: 0.6 },
        },
        vertexShader: `
            varying vec3 vWorldPosition;
            void main() {
                vec4 worldPosition = modelMatrix * vec4(position, 1.0);
                vWorldPosition = worldPosition.xyz;
                gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
            }
        `,
        fragmentShader: `
            uniform vec3 topColor;
            uniform vec3 bottomColor;
            uniform float offset;
            uniform float exponent;
            varying vec3 vWorldPosition;
            
            void main() {
                float h = normalize(vWorldPosition + offset).y;
                gl_FragColor = vec4(mix(bottomColor, topColor, max(pow(h, exponent), 0.0)), 1.0);
            }
        `,
        side: THREE.BackSide,
    });
    const skybox = new THREE.Mesh(skyGeo, skyMat);
    scene.add(skybox);

    // =========================================
    // STAR FIELD - Proper procedural stars using Points
    // =========================================
    const starCount = 3000;
    const starPositions = new Float32Array(starCount * 3);
    const starSizes = new Float32Array(starCount);

    // Generate random stars on a sphere
    for (let i = 0; i < starCount; i++) {
        // Use Fibonacci sphere for even distribution
        const phi = Math.acos(1 - 2 * (i + 0.5) / starCount);
        const theta = Math.PI * (1 + Math.sqrt(5)) * i;

        // Add some randomization to break patterns
        const jitter = 0.05;
        const radius = 750;

        starPositions[i * 3] = radius * Math.sin(phi + (Math.random() - 0.5) * jitter) * Math.cos(theta);
        starPositions[i * 3 + 1] = radius * Math.cos(phi + (Math.random() - 0.5) * jitter);
        starPositions[i * 3 + 2] = radius * Math.sin(phi + (Math.random() - 0.5) * jitter) * Math.sin(theta);

        // Random star sizes (some bigger/brighter)
        starSizes[i] = 1.5 + Math.random() * 2.5;
    }

    const starGeometry = new THREE.BufferGeometry();
    starGeometry.setAttribute('position', new THREE.BufferAttribute(starPositions, 3));
    starGeometry.setAttribute('size', new THREE.BufferAttribute(starSizes, 1));

    const starMaterial = new THREE.ShaderMaterial({
        uniforms: {
            uIntensity: { value: 0.0 },
            uTime: { value: 0.0 },
        },
        vertexShader: `
            attribute float size;
            varying float vSize;
            void main() {
                vSize = size;
                vec4 mvPosition = modelViewMatrix * vec4(position, 1.0);
                gl_PointSize = size * (300.0 / -mvPosition.z);
                gl_Position = projectionMatrix * mvPosition;
            }
        `,
        fragmentShader: `
            uniform float uIntensity;
            uniform float uTime;
            varying float vSize;
            
            void main() {
                // Circular point
                vec2 center = gl_PointCoord - vec2(0.5);
                float dist = length(center);
                if (dist > 0.5) discard;
                
                // Soft glow
                float alpha = (1.0 - dist * 2.0) * uIntensity;
                
                // Twinkle effect
                float twinkle = 0.7 + 0.3 * sin(uTime * (2.0 + vSize) + vSize * 10.0);
                alpha *= twinkle;
                
                gl_FragColor = vec4(1.0, 1.0, 0.95, alpha);
            }
        `,
        transparent: true,
        depthWrite: false,
        blending: THREE.AdditiveBlending,
    });

    const starField = new THREE.Points(starGeometry, starMaterial);
    starField.visible = false;
    scene.add(starField);

    // =========================================
    // SUN
    // =========================================
    const sunGeo = new THREE.SphereGeometry(15, 16, 16);
    const sunMat = new THREE.MeshBasicMaterial({ color: 0xffff88 });
    const sunMesh = new THREE.Mesh(sunGeo, sunMat);
    scene.add(sunMesh);

    // Sun directional light
    const sun = new THREE.DirectionalLight(0xffffcc, 1.5);
    sun.castShadow = true;
    sun.shadow.mapSize.width = 2048;
    sun.shadow.mapSize.height = 2048;
    sun.shadow.camera.near = 10;
    sun.shadow.camera.far = 800;
    sun.shadow.camera.left = -200;
    sun.shadow.camera.right = 200;
    sun.shadow.camera.top = 200;
    sun.shadow.camera.bottom = -200;
    scene.add(sun);

    // =========================================
    // MOON
    // =========================================
    const moonGeo = new THREE.SphereGeometry(10, 16, 16);
    const moonMat = new THREE.MeshBasicMaterial({ color: 0xccccdd });
    const moonMesh = new THREE.Mesh(moonGeo, moonMat);
    scene.add(moonMesh);

    // =========================================
    // AMBIENT LIGHTS
    // =========================================
    const ambient = new THREE.AmbientLight(0x404080, 0.3);
    scene.add(ambient);

    const hemi = new THREE.HemisphereLight(0x88aacc, 0x445533, 0.4);
    scene.add(hemi);

    // =========================================
    // TIME TRACKING
    // =========================================
    let sunAngle = -Math.PI / 6; // Start at sunrise

    const update = (elapsed: number) => {
        // Calculate sun angle (2*PI = full day)
        // Add offset to start at 10:00 AM (morning sun)
        const dayDuration = 144 / DAY_CYCLE_SPEED; // Full day in seconds
        const startOffset = dayDuration * (10 / 24); // Start at 10 AM
        sunAngle = ((elapsed + startOffset) / dayDuration) * Math.PI * 2 - Math.PI / 2;

        const sinAngle = Math.sin(sunAngle);
        const cosAngle = Math.cos(sunAngle);

        // Smooth day factor: 0 = midnight, 1 = noon
        // Using smoothstep for gradual transitions
        const dayFactor = Math.max(0, Math.min(1, (sinAngle + 0.3) / 0.6));
        const smoothDay = dayFactor * dayFactor * (3 - 2 * dayFactor); // Smoothstep

        // Twilight factor: high during sunrise/sunset
        const twilightFactor = Math.max(0, 1 - Math.abs(sinAngle) * 3) * (sinAngle > -0.3 ? 1 : 0);

        // ---- SUN POSITION ----
        const sunDist = 400;
        sunMesh.position.set(cosAngle * sunDist * 0.3, sinAngle * sunDist, cosAngle * sunDist);
        sun.position.copy(sunMesh.position);
        sun.target.position.set(0, 0, 0);

        // ---- MOON POSITION (opposite to sun) ----
        moonMesh.position.set(-cosAngle * sunDist * 0.3, -sinAngle * sunDist, -cosAngle * sunDist);
        moonMesh.visible = sinAngle < 0.1;

        // ---- SKY COLORS (smooth interpolation) ----
        const topColor = skyMat.uniforms.topColor.value as THREE.Color;
        const bottomColor = skyMat.uniforms.bottomColor.value as THREE.Color;

        // Caribbean Day colors - bright tropical blue
        const dayTopR = 0.15, dayTopG = 0.55, dayTopB = 0.95;   // Vivid sky blue
        const dayBotR = 0.55, dayBotG = 0.85, dayBotB = 0.95;   // Light turquoise horizon

        // Caribbean Twilight colors - vibrant sunset
        const twilightTopR = 0.6, twilightTopG = 0.3, twilightTopB = 0.6;    // Purple-pink
        const twilightBotR = 1.0, twilightBotG = 0.5, twilightBotB = 0.25;   // Orange-gold

        // Night colors - deep tropical night
        const nightTopR = 0.02, nightTopG = 0.03, nightTopB = 0.12;
        const nightBotR = 0.05, nightBotG = 0.08, nightBotB = 0.15;

        // Blend based on factors
        const tr = nightTopR + (dayTopR - nightTopR) * smoothDay + twilightFactor * (twilightTopR - dayTopR * smoothDay);
        const tg = nightTopG + (dayTopG - nightTopG) * smoothDay + twilightFactor * (twilightTopG - dayTopG * smoothDay);
        const tb = nightTopB + (dayTopB - nightTopB) * smoothDay + twilightFactor * (twilightTopB - dayTopB * smoothDay);

        const br = nightBotR + (dayBotR - nightBotR) * smoothDay + twilightFactor * (twilightBotR - dayBotR * smoothDay);
        const bg = nightBotG + (dayBotG - nightBotG) * smoothDay + twilightFactor * (twilightBotG - dayBotG * smoothDay);
        const bb = nightBotB + (dayBotB - nightBotB) * smoothDay + twilightFactor * (twilightBotB - dayBotB * smoothDay);

        topColor.setRGB(tr, tg, tb);
        bottomColor.setRGB(br, bg, bb);

        // ---- SUN LIGHT (continuous) ----
        sun.intensity = Math.max(0, smoothDay * 1.5);

        // Sun color: white at noon, orange at horizon
        const sunWarmth = Math.max(0, twilightFactor);
        sun.color.setRGB(
            1.0,
            0.95 - sunWarmth * 0.4,
            0.85 - sunWarmth * 0.5
        );

        // Sun mesh color
        sunMat.color.setRGB(
            1.0,
            0.9 - sunWarmth * 0.5,
            0.7 - sunWarmth * 0.4
        );

        // Sun visibility and shadows
        const sunVisible = sinAngle > -0.15;
        sunMesh.visible = sunVisible;
        sun.castShadow = sunVisible && smoothDay > 0.2; // Disable shadows at night

        // ---- STARS (fade in/out smoothly) ----
        const starIntensity = Math.max(0, 1 - smoothDay * 1.5);
        starField.visible = starIntensity > 0.05;
        if (starField.visible) {
            (starMaterial.uniforms.uIntensity as { value: number }).value = starIntensity;
            (starMaterial.uniforms.uTime as { value: number }).value = elapsed;
            starField.rotation.y = elapsed * 0.005;
        }

        // ---- AMBIENT LIGHT (continuous) ----
        ambient.intensity = 0.1 + smoothDay * 0.4;
        ambient.color.setRGB(
            0.3 + smoothDay * 0.3 + twilightFactor * 0.2,
            0.3 + smoothDay * 0.3,
            0.4 + smoothDay * 0.2
        );

        // ---- HEMISPHERE LIGHT ----
        hemi.intensity = 0.15 + smoothDay * 0.45;
        hemi.color.setRGB(
            0.5 + smoothDay * 0.3,
            0.5 + smoothDay * 0.4,
            0.6 + smoothDay * 0.3
        );
        hemi.groundColor.setRGB(
            0.2 + smoothDay * 0.2,
            0.15 + smoothDay * 0.2,
            0.1 + smoothDay * 0.1
        );
    };

    const getTimeOfDay = () => {
        // Convert sunAngle to 24h format
        const normalized = ((sunAngle + Math.PI / 2) / (Math.PI * 2)) % 1;
        return normalized * 24;
    };

    return {
        skybox,
        starField,
        sun,
        sunMesh,
        moonMesh,
        ambient,
        update,
        getTimeOfDay,
    };
}
