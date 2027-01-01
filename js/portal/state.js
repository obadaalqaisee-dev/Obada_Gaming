// UI state shared by the portal sections.
import { SCORED } from '../catalog.js';

export const ui = {
  cat: 'all',        // library category
  query: '',         // library search text
  slide: 0,          // featured carousel position
  hof: SCORED[0].id,  // game shown in the hall of fame
  scope: 'local',    // 'local' | 'global' hall of fame
  global: null,      // last /api/stats response, null while offline
};
