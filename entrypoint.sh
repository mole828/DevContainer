#!/usr/bin/env bash
set -euo pipefail

# Avoid a trust prompt for the starter mise.toml before T3 starts. The image
# sets MISE_TRUSTED_CONFIG_PATHS=/workspace; remove that setting if arbitrary
# mounted repositories must be trusted manually.
if [[ -f /workspace/mise.toml || -f /workspace/.mise.toml || -f /workspace/.tool-versions ]]; then
  mise trust /workspace >/dev/null 2>&1 || true
fi

exec "$@"

