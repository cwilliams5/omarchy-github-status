.pragma library
// One GitHub Status service per shell does the work (the shell's copy).
// Another plugin showing GitHub Status (Trill's side bar, cwilliams5's
// fork) can't reach it through Omarchy (a plugin gets only its own
// service): it finds it here. A .pragma library module is shared by every
// QML file in the engine that imports it, and survives a plugin reload, so
// the owner is checked for life before reuse. Watchers are told when the
// working copy changes (a reload makes a new one); one that throws is
// dropped. (Pattern from Overherd's Registry.js, MIT.)
var owner = null
var watchers = []

function alive(svc) {
  try { return svc !== null && svc !== undefined && svc.apiVersion > 0 } catch (e) { return false }
}
function watch(fn) { if (typeof fn === "function") watchers.push(fn) }
function tell() { watchers = watchers.filter(function(fn) { try { fn(); return true } catch (e) { return false } }) }
function claim(svc) {
  if (!alive(owner)) { owner = svc; tell() }
  return owner === svc
}
function release(svc) {
  if (owner === svc) { owner = null; tell() }
}
function current() {
  return alive(owner) ? owner : null
}
