#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
project_dir="$(cd -- "${script_dir}/.." && pwd)"
cd "${project_dir}"

# Let exact versions and optional build settings be supplied through .env.
if [[ -f .env ]]; then
  set -a
  # shellcheck disable=SC1091
  source .env
  set +a
fi

if ! command -v npm >/dev/null 2>&1; then
  echo "error: npm is required to resolve the provider versions" >&2
  exit 1
fi

if ! command -v docker >/dev/null 2>&1; then
  echo "error: docker is required to build the image" >&2
  exit 1
fi

latest_version() {
  local package_name="$1"
  local version

  version="$(npm --silent view "${package_name}" version | tr -d '[:space:]')"
  if [[ -z "${version}" ]]; then
    echo "error: npm returned no version for ${package_name}" >&2
    exit 1
  fi

  printf '%s' "${version}"
}

resolve_version() {
  local variable_name="$1"
  local package_name="$2"
  local requested_version="${!variable_name:-}"

  if [[ -n "${requested_version}" && "${requested_version}" != "latest" ]]; then
    printf '%s' "${requested_version}"
    return
  fi

  latest_version "${package_name}"
}

t3_version="$(resolve_version T3_VERSION t3)"
codex_version="$(resolve_version CODEX_VERSION @openai/codex)"
claude_code_version="$(resolve_version CLAUDE_CODE_VERSION @anthropic-ai/claude-code)"
opencode_version="$(resolve_version OPENCODE_VERSION opencode-ai)"

echo "Resolved npm versions:"
echo "  t3:                         ${t3_version}"
echo "  @openai/codex:              ${codex_version}"
echo "  @anthropic-ai/claude-code:  ${claude_code_version}"
echo "  opencode-ai:                ${opencode_version}"

build_args=(
  --build-arg "DEBIAN_MIRROR=${DEBIAN_MIRROR:-deb.debian.org}"
  --build-arg "NPM_REGISTRY=${NPM_REGISTRY:-https://registry.npmmirror.com}"
  --build-arg "T3_VERSION=${t3_version}"
  --build-arg "CODEX_VERSION=${codex_version}"
  --build-arg "CLAUDE_CODE_VERSION=${claude_code_version}"
  --build-arg "OPENCODE_VERSION=${opencode_version}"
)

if [[ "${CLEAR_BUILD_PROXY:-0}" == "1" ]]; then
  build_args+=(
    --build-arg HTTP_PROXY=
    --build-arg HTTPS_PROXY=
    --build-arg ALL_PROXY=
    --build-arg http_proxy=
    --build-arg https_proxy=
    --build-arg all_proxy=
  )
fi

pull_args=()
if [[ "${PULL_BASE_IMAGE:-0}" == "1" ]]; then
  pull_args+=(--pull)
fi

# Concrete package versions make the provider layers cache correctly:
# unchanged versions reuse cache; a changed version invalidates that package's
# layer and the verification layer after it.
if (( ${#pull_args[@]} > 0 )); then
  docker compose build "${pull_args[@]}" "${build_args[@]}"
else
  docker compose build "${build_args[@]}"
fi
