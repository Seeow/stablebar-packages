#!/bin/bash
set -euo pipefail

listeners=$(lsof -nP -a -u "$(id -un)" -iTCP:"$PORTS" -sTCP:LISTEN -Fpcn 2>&1) || {
  if [[ $? != 1 || -n $listeners ]]; then
    printf '%s\n' "$listeners" >&2
    exit 1
  fi
}

# Docker and OrbStack publish ports through a helper process, so map host ports to container names.
# shortcut: only Docker Desktop and OrbStack helpers get names; other runtimes (Colima, Podman) keep process · PID.
containers=$(docker ps --format '{{.Names}}\t{{.Ports}}' 2>/dev/null) || containers=""

printf '%s' "$listeners" | jq -Rns --arg containers "$containers" '
  ($containers | split("\n") | map(select(length > 0) | split("\t") | .[0] as $name |
    [(.[1] // "") | scan(":([0-9]+)(?:-([0-9]+))?->[0-9-]+/tcp")] |
    map(range(.[0] | tonumber; (.[1] // .[0] | tonumber) + 1) | {key: tostring, value: $name})
  ) | add // [] | from_entries) as $docker |
  reduce (inputs | split("\n")[]) as $line ({pid: "", process: "", servers: []};
    if $line | startswith("p") then .pid = $line[1:]
    elif $line | startswith("c") then .process = $line[1:]
    elif $line | startswith("n") then
      ($line | split(":") | last | tonumber) as $port |
      .servers += [{port: $port, pid, process}]
    else . end
  ) |
  .servers | unique_by([.port, .pid]) |
  {
    text: (map(.port) | unique | length | tostring),
    icon: "server.rack",
    fields: {hint: (if length == 0 then "No listening ports in this range." else "" end)},
    lists: {servers: map(
      (if .process | test("^(OrbStack|com\\.docker)") then $docker[.port | tostring] else null end) as $c |
      {
        address: "localhost:\(.port)",
        process: (if $c then "\($c) · container" else "\(.process) · PID \(.pid)" end),
        link: "http://localhost:\(.port)",
        stop: ("\"$PACKAGE_DIR/scripts/stop.sh\" " + (.pid | @sh) + " " + (.port | tostring | @sh)
          + (if $c then " " + ($c | @sh) else "" end))
      }
    )}
  }'
