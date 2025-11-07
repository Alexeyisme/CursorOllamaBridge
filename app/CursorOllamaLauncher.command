#!/usr/bin/env bash
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -f "${DIR}/../.env" ]]; then
  set -a
  # shellcheck disable=SC1091
  source "${DIR}/../.env"
  set +a
fi
"${DIR}/../scripts/start-tunnel.sh" "$@"
