'use strict';
// Where the browser keeps small values (sign-in key, name, class, settings): localStorage, and KV.session for sessionStorage.
// In the Playgama portal build the loader first reads every key from Bridge storage into window.PSTORE, and from then on everything is kept there instead (Playgama allows no other storage).
const KV = (() => {
  const P = () => window.PSTORE, B = () => window.bridge && window.bridge.storage, quiet = p => { try { p && p.catch && p.catch(() => { }); } catch (e) { } };
  const mk = web => ({
    get: k => { const p = P(); if (p) return Object.prototype.hasOwnProperty.call(p, k) ? p[k] : null; try { return web().getItem(k); } catch (e) { return null; } },
    set: (k, v) => { v = String(v); const p = P(); if (p) { p[k] = v; try { quiet(B().set(k, v)); } catch (e) { } return; } try { web().setItem(k, v); } catch (e) { } },
    del: k => { const p = P(); if (p) { delete p[k]; try { quiet(B().delete(k)); } catch (e) { } return; } try { web().removeItem(k); } catch (e) { } },
  });
  const L = mk(() => localStorage); L.session = mk(() => sessionStorage);
  L.KEYS = ['tok', 'cls', 'nm', 'mute', 'in_zoom', 'in_res', 'in_resf', 'runres', 'rejoin'];   // what the Playgama loader reads in one go at startup (map fog is not kept there)
  return L;
})();
