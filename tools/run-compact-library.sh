#!/bin/sh
# Wait for the priority batch before starting the persistent library batch.
set -eu
output=$1
shift
while systemctl --user is-active --quiet lobby-compact-movies.service; do
  sleep 60
done
# Let the catalogue index the final priority movie.
sleep 60
mountpoint -q "$(dirname "$output")"
exec "$HOME/lobby/runtime/bin/node" "$HOME/lobby/tools/compact-movies.ts" --all --output "$output" "$@"
