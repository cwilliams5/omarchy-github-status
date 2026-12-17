#!/bin/bash
# cwilliams5's fork: another plugin (Trill's side bar) shows GitHub Status.
# The real Service.qml and BarWidget.qml, offscreen and sealed (a private bus
# that starts nothing, a scratch HOME; a stand-in gh that fails, so nothing
# reaches GitHub or a token): the Registry, a hosted copy, the icon's rules.
#   bash test/hosted.test.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
source "$ROOT/test/sealed.sh"
D=$(mktemp -d "${TMPDIR:-/tmp}/ghs-hosted.XXXXXX"); H=$D/home CFG=$D/cfg FAILS=0 PASSES=0 QPID=""
cleanup() { [ -n "$QPID" ] && kill "$QPID" 2>/dev/null; wait "$QPID" 2>/dev/null; sealed_bus_stop; [ "$FAILS" = 0 ] && rm -rf -- "$D" || echo "kept: $D"; }
trap cleanup EXIT
check() { if [ "$2" = "$3" ]; then PASSES=$((PASSES + 1)); echo "ok   $1"; else FAILS=$((FAILS + 1)); echo "FAIL $1"; echo "     expected [$2]"; echo "     actual   [$3]"; fi; }
eventually() { local s=$1 d=$2 w=$3 g i; shift 3; for ((i = 0; i < s * 10; i++)); do g=$("$@" 2>/dev/null); [ "$g" = "$w" ] && break; sleep 0.1; done; check "$d" "$w" "$g"; }
mkdir -p "$H/.config/omarchy" "$H/.local/state" "$H/.local/share" "$H/.cache" "$D/rt" "$D/bin" "$CFG" && chmod 700 "$D/rt"
printf '#!/bin/sh\nexit 1\n' > "$D/bin/gh"; chmod +x "$D/bin/gh"
ln -s /usr/share/omarchy/shell/Commons "$CFG/Commons"
# Omarchy's UI kit, its layer-shell panel stubbed (offscreen has no layer shell;
# Overherd's widget suite does the same)
mkdir -p "$CFG/Ui"; for f in /usr/share/omarchy/shell/Ui/*; do [ "$(basename "$f")" = KeyboardPanel.qml ] || ln -s "$f" "$CFG/Ui/"; done
cat > "$CFG/Ui/KeyboardPanel.qml" <<'EOF'
import QtQuick
// Test stand-in for Omarchy's KeyboardPanel: its content built at once, never a window.
Item {
  id: root
  required property Item anchorItem
  property var owner: null
  property QtObject bar: null
  property bool open: false
  property Item focusTarget: null
  property int contentWidth: 400
  property int contentHeight: 700
  property Component content: null
  readonly property Item loadedContent: loader.item
  readonly property real loadedContentHeight: loader.item ? loader.item.implicitHeight : 0
  function fittedContentWidth(w) { return w }
  function fittedContentHeight(h, max) { return Math.min(h, max) }
  width: contentWidth
  height: 2000
  Loader { id: loader; sourceComponent: root.content; width: root.contentWidth; height: 2000 }
}
EOF
cat > "$CFG/shell.qml" <<Q
import QtQuick
import Quickshell
import Quickshell.Io
import "file://$ROOT" as G
ShellRoot {
  G.Service { id: svc }
  QtObject { id: ownShell; function serviceFor(id) { return id === "halmylyseas.github-status" ? svc : null } }
  QtObject { id: noShell; function serviceFor(id) { return null } }
  QtObject { id: topBar; property var shell: ownShell; property bool vertical: false; property string position: "top"; property int barSize: 26; property color foreground: "white"; property color urgent: "red"; property string fontFamily: "sans"; function showTooltip(i, t) {} function hideTooltip(i) {} }
  QtObject { id: hostBar; property string hostedBy: "io.github.cwilliams5.trill"; property var shell: noShell; property bool vertical: true; property string position: "left"; property int barSize: 40; property color foreground: "white"; property color urgent: "red"; property string fontFamily: "sans"; function showTooltip(i, t) {} function hideTooltip(i) {} }
  Loader { id: top; sourceComponent: Component { G.BarWidget { bar: topBar } } }
  Loader { id: hosted; active: false; sourceComponent: Component { G.BarWidget { bar: hostBar } } }
  IpcHandler {
    target: "test"
    function host(on: bool): string { hosted.active = on; return "ok" }
    function state(): string { return JSON.stringify({ owner: svc.owner, attention: Object.keys(svc.attention).sort().join(","), copies: svc.hostedCopies, canHide: svc.canHideIcon, hostedSame: !!hosted.item && hosted.item.svc === svc, iconShown: svc.iconShown }) }
  }
}
Q
sealed_bus_start "$ROOT/test/sealed-bus.conf" || { echo "FAIL no private bus"; exit 1; }
env -u WAYLAND_DISPLAY -u DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u QT_QPA_PLATFORMTHEME DBUS_SESSION_BUS_ADDRESS="$SEALED_BUS" \
  HOME="$H" XDG_CONFIG_HOME="$H/.config" XDG_STATE_HOME="$H/.local/state" XDG_DATA_HOME="$H/.local/share" XDG_CACHE_HOME="$H/.cache" \
  XDG_RUNTIME_DIR="$D/rt" PATH="$D/bin:$PATH" QT_QPA_PLATFORM=offscreen qs -p "$CFG" > "$D/qs.log" 2>&1 &
QPID=$!
q() { XDG_RUNTIME_DIR="$D/rt" qs ipc -p "$CFG" --any-display call test "$@" 2>/dev/null; }
st() { q state | jq -r "$1"; }
for _ in $(seq 100); do q state >/dev/null && break; sleep 0.1; done
check "the service claims the Registry (another plugin can find it there)" true "$(st .owner)"
check "attention: what needs you, by kind (the reader picks which add up)" "ciFailing,issues,openPRs,reviewRequests,unread" "$(st .attention)"
check "no hosted copy: the icon can't hide" "0 false" "$(st '"\(.copies) \(.canHide)"')"
q host true >/dev/null
eventually 3 "a hosted copy, its bar giving no service, finds it through the Registry and counts itself" "1 true true" st '"\(.copies) \(.hostedSame) \(.canHide)"'
q host false >/dev/null
eventually 3 "...gone: nothing counted" 0 st .copies
check "no QML errors" "" "$(grep -E 'ReferenceError|TypeError|is not defined|Cannot assign|Property value set multiple times|unavailable' "$D/qs.log" | head -3)"
check "sealed" "" "$(sealed_problems "$QPID" "$H" "$SEALED_BUS")"
echo "hosted: $PASSES passed, $FAILS failed"
exit $FAILS
