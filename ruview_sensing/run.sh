#!/usr/bin/env bash
set -euo pipefail
OPTS=/data/options.json
get() { jq -r --arg k "$1" 'if has($k) and .[$k] != null then .[$k] else "" end' "$OPTS"; }

UDP_ALLOW="$(get udp_allow)"
[ -n "$UDP_ALLOW" ] || UDP_ALLOW="192.168.8.0/24"

export CSI_SOURCE=esp32
export RUVIEW_UDP_BIND=0.0.0.0
export RUVIEW_UDP_ALLOW="$UDP_ALLOW"
export RUVIEW_DATA_DIR=/data
export SENSING_BIND_ADDR=0.0.0.0

if [ -n "$(get api_token)" ]; then
  export RUVIEW_API_TOKEN="$(get api_token)"
else
  export RUVIEW_ALLOW_UNAUTHENTICATED=1
fi

if [ "$(get mqtt)" = "true" ]; then
  export RUVIEW_MQTT=1
  MQTT_HOST="$(get mqtt_host)"; [ -n "$MQTT_HOST" ] || MQTT_HOST=127.0.0.1
  MQTT_PORT="$(get mqtt_port)"; [ -n "$MQTT_PORT" ] || MQTT_PORT=1883
  export RUVIEW_MQTT_HOST="$MQTT_HOST"
  export RUVIEW_MQTT_PORT="$MQTT_PORT"
  export RUVIEW_MQTT_PREFIX="$(get mqtt_prefix)"
  U="$(get mqtt_username)"
  if [ -n "$U" ]; then export RUVIEW_MQTT_USERNAME="$U"; fi
  P="$(get mqtt_password)"
  if [ -n "$P" ]; then export MQTT_PASSWORD="$P"; fi
fi

echo "[ruview-addon] udp_allow=$UDP_ALLOW mqtt=$(get mqtt) data=/data unauth=${RUVIEW_ALLOW_UNAUTHENTICATED:-0}"
exec /app/docker-entrypoint.sh
