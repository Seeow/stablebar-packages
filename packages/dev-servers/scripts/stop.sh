#!/bin/bash
set -euo pipefail

pid=$1
port=$2
container=${3-}

# The helper process forwards every container's ports, so stop only the container.
if [[ -n $container ]]; then
  docker stop "$container" > /dev/null
elif lsof -nP -a -u "$(id -un)" -p "$pid" -iTCP:"$port" -sTCP:LISTEN -t > /dev/null; then
  kill -TERM "$pid"
fi
