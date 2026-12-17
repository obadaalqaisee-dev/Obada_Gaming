#!/usr/bin/env sh
# Obada Gaming — start the server and open the browser (macOS / Linux).
cd "$(dirname "$0")" || exit 1
if ! command -v node >/dev/null 2>&1; then
  echo "Node.js is not installed. Download it from https://nodejs.org and run this again."
  exit 1
fi
exec node --no-warnings server/server.js --port "${PORT:-8080}" --open
