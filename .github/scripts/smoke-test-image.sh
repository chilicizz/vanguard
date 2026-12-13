#!/usr/bin/env bash
set -euo pipefail

if ! command -v docker >/dev/null 2>&1 || ! command -v dig >/dev/null 2>&1; then
  echo "This smoke test requires docker and dig." >&2
  exit 1
fi

docker build --tag vanguard-smoke:local .

container_id=""
cleanup() {
  if [ -n "$container_id" ]; then
    docker rm --force "$container_id" >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

container_id="$(docker run --detach \
  --publish 127.0.0.1::53/udp \
  --publish 127.0.0.1::53/tcp \
  vanguard-smoke:local)"
udp_port="$(docker port "$container_id" 53/udp | awk -F: 'END {print $NF}')"
tcp_port="$(docker port "$container_id" 53/tcp | awk -F: 'END {print $NF}')"

for attempt in $(seq 1 60); do
  udp_answer="$(dig @127.0.0.1 -p "$udp_port" example.com A +short +time=1 +tries=1 2>/dev/null || true)"
  tcp_answer="$(dig @127.0.0.1 -p "$tcp_port" example.com A +short +time=1 +tries=1 +tcp 2>/dev/null || true)"
  if [ -n "$udp_answer" ] && [ -n "$tcp_answer" ]; then
    printf 'DNS smoke test passed (UDP %s; TCP %s)\n' "$udp_answer" "$tcp_answer"
    exit 0
  fi
  sleep 1
done

docker logs "$container_id" >&2
echo "DNS smoke test failed: no A record for example.com over UDP and TCP." >&2
exit 1
