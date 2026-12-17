# Sourceable helpers for a sealed test: a private D-Bus that starts nothing,
# a scratch HOME and XDG folders, no real display, and checks that a running
# process is sealed (cwilliams5's fork; from his plugins' tests, MIT).

# The session bus the test was started on: what "the real bus" means below.
SEALED_REAL_BUS=${SEALED_REAL_BUS:-${DBUS_SESSION_BUS_ADDRESS:-unix:path=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/bus}}
SEALED_REAL_RUNTIME=${SEALED_REAL_RUNTIME:-${XDG_RUNTIME_DIR:-/run/user/$(id -u)}}
SEALED_REAL_DISPLAY=${SEALED_REAL_DISPLAY:-${WAYLAND_DISPLAY:-}}

# sealed_bus_start CONF: a bare dbus-daemon with CONF (no service folders).
# Stopped by its PID (sealed_bus_stop), never by name.
sealed_bus_start() {
  local conf=${1:?nested-bus.conf}
  [[ -r $conf ]] || { echo "sealed_bus_start: no $conf" >&2; return 1; }
  if grep -q -E '<(servicedir|standard_session_servicedirs|includedir)' "$conf"; then
    echo "sealed_bus_start: $conf lists service folders; refusing" >&2; return 1
  fi
  SEALED_BUS='' SEALED_BUS_PID=''
  { read -r SEALED_BUS; read -r SEALED_BUS_PID; } < <(dbus-daemon --config-file="$conf" --fork --print-address=1 --print-pid=1)
  if [[ -z $SEALED_BUS || -z $SEALED_BUS_PID || $SEALED_BUS == "$SEALED_REAL_BUS" ]]; then
    echo "sealed_bus_start: no private bus" >&2; return 1
  fi
}

sealed_bus_stop() {
  [[ -n ${SEALED_BUS_PID:-} ]] && kill "$SEALED_BUS_PID" 2>/dev/null
  SEALED_BUS_PID=''
}

# sealed_activatable ADDR: the names the bus at ADDR could start, one line; a
# sealed bus answers exactly: string "org.freedesktop.DBus". Activates nothing;
# a failed call prints FAILED (`|| echo FAILED` after a pipe would see only grep).
sealed_activatable() {
  local r
  r=$(timeout 5 dbus-send --bus="$1" --print-reply --dest=org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus.ListActivatableNames 2>/dev/null) || { echo FAILED; return; }
  grep -o 'string "[^"]*"' <<< "$r" | tr '\n' ' ' | sed 's/ $//'
}

# sealed_env PID NAME: one variable from a running process's environment.
sealed_env() { { tr '\0' '\n' < "/proc/$1/environ"; } 2>/dev/null | sed -n "s/^$2=//p"; }

# sealed_problems PID HOME [BUS]: every broken seal of process PID, one per
# line; nothing when all four hold.
sealed_problems() {
  local pid=$1 home=$2 bus=${3:-} v runtime
  if [[ ! -r /proc/$pid/environ ]]; then echo "process $pid is gone"; return; fi
  v=$(sealed_env "$pid" DBUS_SESSION_BUS_ADDRESS)
  runtime=$(sealed_env "$pid" XDG_RUNTIME_DIR)
  if [[ -n $bus ]]; then
    [[ $v == "$bus" ]] || echo "bus is [$v], not the private one"
    [[ $(sealed_activatable "$bus") == 'string "org.freedesktop.DBus"' ]] || echo "the private bus can start services: $(sealed_activatable "$bus")"
  else
    [[ -z $v ]] || echo "has a bus address [$v] where none was meant"
    [[ -n $runtime && $runtime != "$SEALED_REAL_RUNTIME" ]] || echo "no bus address but the real runtime folder: libdbus falls back to $SEALED_REAL_RUNTIME/bus"
    [[ -z $runtime || ! -e $runtime/bus ]] || echo "its runtime folder has a bus socket: $runtime/bus"
  fi
  [[ -z $v || $v != "$SEALED_REAL_BUS" ]] || echo "on the REAL session bus"
  [[ $(sealed_env "$pid" HOME) == "$home" ]] || echo "HOME is [$(sealed_env "$pid" HOME)], not $home"
  local x
  for x in XDG_CONFIG_HOME XDG_STATE_HOME XDG_DATA_HOME XDG_CACHE_HOME; do
    v=$(sealed_env "$pid" "$x")
    [[ -z $v || $v == "$home"/* ]] || echo "$x is [$v], outside $home"
  done
  v=$(sealed_env "$pid" WAYLAND_DISPLAY)
  # SEALED_ALLOW_REAL_DISPLAY=1 for a harness that needs the real compositor
  # on purpose (an IdleMonitor test); everything else must not reach it.
  if [[ -n $v && -n $SEALED_REAL_DISPLAY && -z ${SEALED_ALLOW_REAL_DISPLAY:-} ]]; then
    if [[ $v == "$SEALED_REAL_RUNTIME/$SEALED_REAL_DISPLAY" || ( $v == "$SEALED_REAL_DISPLAY" && ${runtime:-$SEALED_REAL_RUNTIME} == "$SEALED_REAL_RUNTIME" ) ]]; then
      echo "WAYLAND_DISPLAY is the real desktop's ($v)"
    fi
  fi
  return 0
}
