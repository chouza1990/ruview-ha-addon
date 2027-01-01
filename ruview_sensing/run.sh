#!/usr/bin/env bash
set -euo pipefail
# Optional local recording export, enabled by an explicit allowlist in /share.
export_recordings() (
  set -eu
  umask 077
  local source_dir="$1" export_dir="$2" file stage
  [[ -d "$export_dir" && ! -L "$export_dir" ]] || return 0
  [[ -f "$export_dir/request" && ! -L "$export_dir/request" ]] || return 0
  [[ ! -e "$export_dir/files" && ! -L "$export_dir/files" ]] || return 0
  stage="$(mktemp -d "$export_dir/.staging.XXXXXXXX")" || return 1
  trap 'rm -f -- "$stage"/*.jsonl; rmdir -- "$stage" 2>/dev/null || true' EXIT
  local copied=0
  while IFS= read -r file || [[ -n "$file" ]]; do
    [[ "$file" =~ ^train_[a-zA-Z0-9_-]+\.jsonl$ ]] || return 1
    [[ -f "$source_dir/$file" && ! -L "$source_dir/$file" ]] || return 1
    [[ ! -e "$stage/$file" ]] || return 1
    cp -- "$source_dir/$file" "$stage/$file" || return 1
    copied=$((copied + 1))
    [[ "$copied" -le 10 ]] || return 1
  done < "$export_dir/request"
  [[ "$copied" -gt 0 ]] || return 1
  mv -T -- "$stage" "$export_dir/files" || return 1
  echo "[ruview-addon] Local recording export: $copied files"
)
export_recordings /data/recordings /share/ruview-export || echo '[ruview-addon] Local recording export failed' >&2

# Guard: oversized recordings make startup die while scanning /data/recordings.
# Keep small ones, move anything over ~200 MB out of the way.
prune_recordings() (
  set -eu
  dir=/data/recordings
  limit=$((200 * 1024 * 1024))
  [ -d "$dir" ] || return 0
  for f in "$dir"/*.jsonl; do
    [ -f "$f" ] || continue
    size=$(stat -c %s -- "$f" 2>/dev/null || echo 0)
    if [ "$size" -gt "$limit" ]; then
      base=$(basename -- "$f")
      rm -f -- "$f" || true
      echo "[ruview-addon] dropped oversized recording $base ($size bytes)"
    fi
  done
)
prune_recordings || echo '[ruview-addon] prune_recordings failed' >&2

# Opt-in purge: /share/ruview-purge.txt lists recording ids (or '*' for all); deleted at start.
purge_recordings() (
  set -eu
  ctl=/share/ruview-purge.txt
  dir=/data/recordings
  [ -f "$ctl" ] && [ ! -L "$ctl" ] || return 0
  [ -d "$dir" ] || return 0
  while IFS= read -r name || [ -n "$name" ]; do
    [ -n "$name" ] || continue
    if [ "$name" = "*" ]; then
      rm -f -- "$dir"/*.jsonl || true
      echo "[ruview-addon] purged ALL recordings"
      continue
    fi
    case "$name" in
      *[!A-Za-z0-9_-]*) echo "[ruview-addon] purge: invalid name $name" >&2; continue ;;
    esac
    if [ -f "$dir/$name.jsonl" ]; then
      rm -f -- "$dir/$name.jsonl"
      echo "[ruview-addon] purged $name"
    fi
  done < "$ctl"
  rm -f -- "$ctl"
)
purge_recordings || echo '[ruview-addon] purge_recordings failed' >&2

OPTS=/data/options.json

get_str()  { sed -n 's/.*"'"$1"'"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$OPTS" | head -n1; }
get_bool() { sed -n 's/.*"'"$1"'"[[:space:]]*:[[:space:]]*\(true\|false\).*/\1/p' "$OPTS" | head -n1; }
get_num()  { sed -n 's/.*"'"$1"'"[[:space:]]*:[[:space:]]*\([0-9][0-9]*\).*/\1/p' "$OPTS" | head -n1; }

UDP_ALLOW="$(get_str udp_allow)"
[ -n "$UDP_ALLOW" ] || UDP_ALLOW="192.168.8.0/24"

export CSI_SOURCE=esp32
export RUVIEW_UDP_BIND=0.0.0.0
export RUVIEW_UDP_ALLOW="$UDP_ALLOW"
export RUVIEW_DATA_DIR=/data
export SENSING_BIND_ADDR=0.0.0.0

ALLOWED_HOSTS="$(get_str allowed_hosts)"
if [ -n "$ALLOWED_HOSTS" ]; then
  export SENSING_ALLOWED_HOSTS="$ALLOWED_HOSTS"
fi

TOKEN="$(get_str api_token)"
if [ -n "$TOKEN" ]; then
  export RUVIEW_API_TOKEN="$TOKEN"
else
  export RUVIEW_ALLOW_UNAUTHENTICATED=1
fi

MQTT="$(get_bool mqtt)"
if [ "$MQTT" = "true" ]; then
  export RUVIEW_MQTT=1
  MQTT_HOST="$(get_str mqtt_host)"; [ -n "$MQTT_HOST" ] || MQTT_HOST=127.0.0.1
  MQTT_PORT="$(get_num mqtt_port)"; [ -n "$MQTT_PORT" ] || MQTT_PORT=1883
  export RUVIEW_MQTT_HOST="$MQTT_HOST"
  export RUVIEW_MQTT_PORT="$MQTT_PORT"
  PREFIX="$(get_str mqtt_prefix)"; [ -n "$PREFIX" ] || PREFIX=homeassistant
  export RUVIEW_MQTT_PREFIX="$PREFIX"
  U="$(get_str mqtt_username)"
  if [ -n "$U" ]; then export RUVIEW_MQTT_USERNAME="$U"; fi
  P="$(get_str mqtt_password)"
  if [ -n "$P" ]; then export MQTT_PASSWORD="$P"; fi
fi

echo "[ruview-addon] udp_allow=$UDP_ALLOW mqtt=${MQTT:-false} data=/data unauth=${RUVIEW_ALLOW_UNAUTHENTICATED:-0}"

# Optional subcarrier filter: /share/ruview-udp-keep contains the only subcarrier
# count to pass (64 or 128); the extender alternates two frame shapes.
KEEP=""
if [ -f /share/ruview-udp-keep ] && [ ! -L /share/ruview-udp-keep ]; then
  KEEP=$(head -n1 /share/ruview-udp-keep 2>/dev/null | tr -dc '0-9')
fi
if [ -n "$KEEP" ] && [ "$KEEP" != "0" ] && [ -x /usr/local/bin/udpfilter ]; then
  /usr/local/bin/udpfilter 5005 127.0.0.1:5006 "$KEEP" &
  echo "[ruview-addon] udpfilter: keep only ${KEEP}-subcarrier frames, server UDP 5006"
  exec /app/docker-entrypoint.sh --udp-port 5006
fi
exec /app/docker-entrypoint.sh
