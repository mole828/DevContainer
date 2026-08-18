#!/usr/bin/env bash
set -euo pipefail

exec t3 serve \
  --host "${T3_HOST:-0.0.0.0}" \
  --port "${T3_PORT:-3773}" \
  --no-browser

