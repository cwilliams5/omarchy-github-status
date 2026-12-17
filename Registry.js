.pragma library
// The shell's GitHub Status service, for another plugin that shows it (Trill's
// side bar; Omarchy gives a plugin only its own): a .pragma library module is
// shared engine-wide. Watchers hear of a new copy (a reload). Overherd's pattern.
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
