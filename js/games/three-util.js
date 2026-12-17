// Helpers for 3D games running inside the arcade shell (WebGL canvas under the 2D HUD canvas).
import * as THREE from 'three';

export function create3D(api, { antialias = true, fov = 60, far = 600 } = {}) {
  const test = document.createElement('canvas');
  if (!(test.getContext('webgl2') || test.getContext('webgl'))) {
    throw Object.assign(new Error('webgl'), { code: 'webgl' });
  }
  const renderer = new THREE.WebGLRenderer({ antialias, powerPreference: 'high-performance' });
  renderer.setPixelRatio(Math.min(devicePixelRatio || 1, matchMedia('(pointer: coarse)').matches ? 1.5 : 2));
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  const cv = renderer.domElement;
  cv.className = 'arcade-gl';
  cv.setAttribute('aria-hidden', 'true');
  api.root.prepend(cv);
  const camera = new THREE.PerspectiveCamera(fov, 1, 0.1, far);
  const scene = new THREE.Scene();
  const resize = () => {
    renderer.setSize(api.w, api.h, false);
    camera.aspect = api.w / api.h;
    camera.updateProjectionMatrix();
  };
  resize();
  const dispose = () => {
    scene.traverse((o) => {
      o.geometry?.dispose();
      const mats = Array.isArray(o.material) ? o.material : o.material ? [o.material] : [];
      mats.forEach((m) => { m.map?.dispose(); m.dispose(); });
    });
    renderer.dispose();
    renderer.forceContextLoss();
    cv.remove();
  };
  return { THREE, renderer, scene, camera, resize, dispose };
}

/** Clears the 2D HUD canvas that sits on top of the WebGL view. */
export function clear2D(ctx, api) {
  ctx.clearRect(-50, -50, api.w + 100, api.h + 100);
}
