#!/usr/bin/env bash
set -euo pipefail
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
exec /app/docker-entrypoint.sh
