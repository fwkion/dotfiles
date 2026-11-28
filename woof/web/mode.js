// Runs in <head>, before anything is drawn: decides whether this visit came
// from the tag (HTTPS://WOOF.FWKION.COM/T/<tagKey>) and sets
// <html data-mode="tag"> (show the app) or "idle" (show only the tag picture,
// record nothing). With JavaScript off, no mode is set and the CSS shows the
// picture.
(function () {
  'use strict';
  var cfg = window.WOOF_CONFIG || {};
  var key = String(cfg.tagKey || '').toUpperCase();
  var m = location.pathname.match(/^\/t\/([^\/]+)\/?$/i);
  var tag = m ? decodeURIComponent(m[1]).toUpperCase() : null; // case-insensitive, in case it's typed
  if (window.__woof && window.__woof.simulateScan) tag = key; // artifact test bench
  var tagged = !key || tag === key;
  window.WOOF_TAG = tagged ? tag : null;
  document.documentElement.setAttribute('data-mode', tagged ? 'tag' : 'idle');
})();
