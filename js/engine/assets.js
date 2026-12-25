// Asset manager: cached, lazy GLB / HDRI loading with a progress callback. Nothing is loaded until a game asks for it.
import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { EXRLoader } from 'three/addons/loaders/EXRLoader.js';
import { MeshoptDecoder } from 'three/addons/libs/meshopt_decoder.module.js';

const ROOT = new URL('../../assets/', import.meta.url).href;

export class Assets {
  constructor(renderer) {
    this.r = renderer; this.models = new Map(); this.envs = new Map(); this.total = 0; this.done = 0; this.onProgress = null;
    this.gltf = new GLTFLoader(); this.gltf.setMeshoptDecoder(MeshoptDecoder);
  }
  track(p) { this.total++; const f = () => { this.done++; this.onProgress?.(this.done / this.total); }; p.then(f, f); return p; }
  model(name) {
    if (!this.models.has(name)) this.models.set(name, this.track(this.gltf.loadAsync(`${ROOT}models/${name}.glb`)));
    return this.models.get(name);
  }
  /** Pre-filtered environment map for image-based lighting. Falls back to a neutral sky if the file fails. */
  env(name) {
    if (!this.envs.has(name)) {
      this.envs.set(name, this.track((async () => {
        const pm = new THREE.PMREMGenerator(this.r.gl);
        try {
          const tex = await new EXRLoader().loadAsync(`${ROOT}hdri/${name}.exr`);
          tex.mapping = THREE.EquirectangularReflectionMapping;
          const rt = pm.fromEquirectangular(tex); tex.dispose(); return rt.texture;
        } catch (e) {
          console.warn(`[assets] HDRI ${name}: ${e.message}`);
          const s = new THREE.Scene(); s.background = new THREE.Color(0x8fa6c4); const rt = pm.fromScene(s); return rt.texture;
        } finally { pm.dispose(); }
      })()));
    }
    return this.envs.get(name);
  }
  dispose() { for (const p of this.envs.values()) p.then((t) => t.dispose()).catch(() => {}); this.models.clear(); this.envs.clear(); }
}
