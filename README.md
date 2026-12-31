# CZ RuView add-on repository

Custom Home Assistant add-on wrapping the upstream RuView sensing server image
`ghcr.io/ruvnet/wifi-densepose:latest` (linux/arm64 + amd64).

- `ruview_sensing`: runs the sensing server with host networking on the IoT LAN,
  UDP CSI ingest on 5005/udp from `udp_allow`, HTTP 3000 + WS 3001, MQTT HA
  discovery on the local Mosquitto broker.
