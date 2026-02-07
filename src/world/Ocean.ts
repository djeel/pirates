/**
 * Ocean Shader - Gerstner wave simulation with realistic water effects
 */
import * as THREE from 'three';
import { OCEAN } from '../config/constants';

// ===========================================
// SHADER CODE
// ===========================================
const vertexShader = `
uniform float uTime;
uniform float uWaveHeight;
uniform float uWaveSpeed;

varying vec2 vUv;
varying float vElevation;
varying vec3 vWorldPosition;
varying vec3 vNormal;

// Gerstner wave function
vec3 gerstnerWave(vec2 pos, float steepness, float wavelength, vec2 direction, float time, out vec3 tangent, out vec3 binormal) {
    float k = 2.0 * 3.14159 / wavelength;
    float c = sqrt(9.8 / k);
    vec2 d = normalize(direction);
    float f = k * (dot(d, pos) - c * time);
    float a = steepness / k;
    
    tangent = vec3(
        1.0 - d.x * d.x * steepness * sin(f),
        d.x * steepness * cos(f),
        -d.x * d.y * steepness * sin(f)
    );
    binormal = vec3(
        -d.x * d.y * steepness * sin(f),
        d.y * steepness * cos(f),
        1.0 - d.y * d.y * steepness * sin(f)
    );
    
    return vec3(
        d.x * a * cos(f),
        a * sin(f),
        d.y * a * cos(f)
    );
}

void main() {
    vUv = uv;
    vec3 pos = position;
    
    float time = uTime * uWaveSpeed;
    
    vec3 t1, b1, t2, b2, t3, b3, t4, b4;
    
    // 4 wave layers for realistic motion
    vec3 wave1 = gerstnerWave(pos.xz, 0.08, 60.0, vec2(1.0, 0.3), time, t1, b1);
    vec3 wave2 = gerstnerWave(pos.xz, 0.06, 30.0, vec2(0.6, 0.8), time * 1.1, t2, b2);
    vec3 wave3 = gerstnerWave(pos.xz, 0.04, 15.0, vec2(-0.4, 0.9), time * 0.9, t3, b3);
    vec3 wave4 = gerstnerWave(pos.xz, 0.02, 7.0, vec2(0.8, -0.4), time * 1.2, t4, b4);
    
    vec3 totalWave = (wave1 + wave2 + wave3 + wave4) * uWaveHeight;
    
    pos += totalWave;
    
    // Calculate normal
    vec3 tangent = normalize(t1 + t2 + t3 + t4);
    vec3 binormal = normalize(b1 + b2 + b3 + b4);
    vNormal = normalize(cross(binormal, tangent));
    
    vElevation = totalWave.y;
    vWorldPosition = (modelMatrix * vec4(pos, 1.0)).xyz;
    
    gl_Position = projectionMatrix * modelViewMatrix * vec4(pos, 1.0);
}
`;

const fragmentShader = `
uniform vec3 uDeepColor;
uniform vec3 uSurfaceColor;
uniform vec3 uSkyColor;
uniform vec3 uFoamColor;
uniform vec3 uSunColor;
uniform vec3 uSunDirection;
uniform vec3 uCameraPosition;
uniform float uAmbientStrength;
uniform float uTime;

varying vec2 vUv;
varying float vElevation;
varying vec3 vWorldPosition;
varying vec3 vNormal;

void main() {
    vec3 normal = normalize(vNormal);
    vec3 viewDir = normalize(uCameraPosition - vWorldPosition);
    
    // Base color based on depth
    float depthFactor = smoothstep(-1.0, 1.0, vElevation);
    vec3 baseColor = mix(uDeepColor, uSurfaceColor, depthFactor);
    
    // Fresnel reflection
    float fresnel = pow(1.0 - max(dot(viewDir, normal), 0.0), 3.0);
    fresnel = clamp(fresnel, 0.0, 1.0);
    
    vec3 reflectedColor = mix(baseColor, uSkyColor, fresnel * 0.6);
    
    // Specular sun reflection
    vec3 halfVector = normalize(uSunDirection + viewDir);
    float specular = pow(max(dot(normal, halfVector), 0.0), 256.0);
    specular *= smoothstep(0.0, 0.1, dot(normal, uSunDirection));
    reflectedColor += uSunColor * specular * 3.0; // More punchy specular
    
    // Subsurface scattering approximation - Glowing tropical water look
    // Increased scattering and vibrancy
    float sss = pow(max(dot(viewDir, -uSunDirection), 0.0), 3.0);
    sss *= (smoothstep(-1.0, 0.6, vElevation) + 0.1) * 0.8;
    reflectedColor += vec3(0.0, 0.9, 1.0) * sss * 0.4; // Hyper Cyan SSS glow
    
    // Foam on wave crests - whiter and sharper
    float foam = smoothstep(0.4, 0.7, vElevation);
    float foamNoise = fract(sin(dot(vWorldPosition.xz * 0.4, vec2(12.9898, 78.233))) * 43758.5453);
    foam *= smoothstep(0.2, 0.8, foamNoise + vElevation);
    reflectedColor = mix(reflectedColor, vec3(1.0), foam * 0.8);
    
    // Lighting
    float ambient = uAmbientStrength * 1.5; // Boosted ambient for that "bright day" look
    float diffuse = max(dot(normal, uSunDirection), 0.0);
    vec3 finalColor = reflectedColor * (ambient + diffuse * 0.6);
    
    // Distance fog
    float dist = length(vWorldPosition.xz);
    float fog = smoothstep(150.0, 400.0, dist);
    finalColor = mix(finalColor, uSkyColor * 0.9, fog);
    
    // Transparency
    float alpha = mix(0.92, 0.98, fresnel);
    
    gl_FragColor = vec4(finalColor, alpha);
}
`;

// ===========================================
// OCEAN MATERIAL
// ===========================================
export function createOceanMaterial(): THREE.ShaderMaterial {
    return new THREE.ShaderMaterial({
        uniforms: {
            uTime: { value: 0 },
            uWaveHeight: { value: OCEAN.WAVE_HEIGHT },
            uWaveSpeed: { value: OCEAN.WAVE_SPEED },
            uDeepColor: { value: new THREE.Color(OCEAN.DEEP_COLOR) },
            uSurfaceColor: { value: new THREE.Color(OCEAN.SURFACE_COLOR) },
            uSkyColor: { value: new THREE.Color(OCEAN.SKY_COLOR) },
            uFoamColor: { value: new THREE.Color(OCEAN.FOAM_COLOR) },
            uSunColor: { value: new THREE.Color(0xffffcc) },
            uSunDirection: { value: new THREE.Vector3(0.5, 0.7, 0.3).normalize() },
            uAmbientStrength: { value: 0.4 },
            uCameraPosition: { value: new THREE.Vector3() },
        },
        vertexShader,
        fragmentShader,
        transparent: true,
        side: THREE.DoubleSide,
        depthWrite: true,
        polygonOffset: true,
        polygonOffsetFactor: 1,
        polygonOffsetUnits: 1,
    });
}

export function updateOceanMaterial(material: THREE.ShaderMaterial, time: number, camera: THREE.Camera): void {
    material.uniforms.uTime.value = time;
    material.uniforms.uCameraPosition.value.copy(camera.position);
}

// ===========================================
// WAVE HEIGHT (CPU side, must match shader)
// ===========================================
function gerstnerWaveHeight(
    x: number, z: number,
    steepness: number, wavelength: number,
    dirX: number, dirZ: number,
    time: number
): number {
    const k = (2 * Math.PI) / wavelength;
    const c = Math.sqrt(9.8 / k);
    const len = Math.sqrt(dirX * dirX + dirZ * dirZ);
    const dX = dirX / len;
    const dZ = dirZ / len;
    const f = k * (dX * x + dZ * z - c * time);
    const a = steepness / k;
    return a * Math.sin(f);
}

export function getWaveHeight(x: number, z: number, time: number): number {
    const t = time * OCEAN.WAVE_SPEED;

    let total = 0;
    for (const wave of OCEAN.WAVES) {
        total += gerstnerWaveHeight(
            x, z,
            wave.steepness,
            wave.wavelength,
            wave.direction[0],
            wave.direction[1],
            t * wave.speedMult
        );
    }

    return total * OCEAN.WAVE_HEIGHT;
}

// ===========================================
// OCEAN MESH
// ===========================================
export function createOceanMesh(): THREE.Mesh {
    const geometry = new THREE.PlaneGeometry(
        OCEAN.SIZE,
        OCEAN.SIZE,
        OCEAN.SEGMENTS,
        OCEAN.SEGMENTS
    );
    geometry.rotateX(-Math.PI / 2);

    const material = createOceanMaterial();
    const mesh = new THREE.Mesh(geometry, material);
    mesh.receiveShadow = true;

    return mesh;
}
