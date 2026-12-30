// Small DOM helpers shared by the portal and the game shells.
export const $ = (sel, root = document) => root.querySelector(sel);
export const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

const reducedMq = globalThis.matchMedia?.('(prefers-reduced-motion: reduce)');
const fineMq = globalThis.matchMedia?.('(hover: hover) and (pointer: fine)');
export const reducedMotion = () => !!reducedMq?.matches;
/** A mouse or trackpad is the main pointer (desktop / laptop). */
export const finePointer = () => !!fineMq?.matches;

/** setPointerCapture throws when the pointer is already gone (quick taps, synthetic events). Losing the capture is harmless. */
export function capturePointer(el, id) {
  try { el.setPointerCapture?.(id); } catch { /* pointer already released */ }
}

let opened = false;
/** True for the first game of a visit: only that one gets the full studio opening, later ones start almost at once. */
export function firstLaunch() { const first = !opened; opened = true; return first; }
