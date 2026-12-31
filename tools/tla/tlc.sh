#!/usr/bin/env bash
# tlc.sh — pinned runner for the sTLA+ TLC model checker (no JVM).
#
# Tool: sTLA+ v1.14.0 (TLC 2026.12.16) from https://github.com/vjeux/stlaplus,
# macOS arm64 release. Pinned by URL + sha256 so any thread or gate can run a
# TLA+ spec in one line:
#
#   tools/tla/tlc.sh Spec.tla [Spec.cfg] [-- TLC args...]
#
#   Spec.cfg defaults to the .tla path with its extension replaced by .cfg.
#   Extra arguments after `--` are passed verbatim to `tlc`.
#
# Examples:
#   tlc.sh MySpec.tla                 # runs MySpec.tla with MySpec.cfg
#   tlc.sh MySpec.tla check.cfg       # explicit config
#   tlc.sh MySpec.tla MySpec.cfg -- -workers 4
#   tlc.sh --version                  # prints the pinned sTLA+ version it runs
#   tlc.sh --ensure                   # (re)install + verify the cached binary only
#
# Environment:
#   STLA_HOME  cache directory (default ~/.capy/work/stla-1.14.0)
#
# The binary is ~47 MB, needs macOS 15+ on Apple Silicon, and downloads once
# into STLA_HOME/stla/stla. sha256 of the release archive:
#   ba4c3862271a8852d55e7e765e84c4862202e58ead810ade4a55775c90b0b54a
set -euo pipefail

STLA_VERSION="1.14.0"
STLA_URL="https://github.com/vjeux/stlaplus/releases/download/v${STLA_VERSION}/stla-macos-arm64.tar.gz"
STLA_SHA256="ba4c3862271a8852d55e7e765e84c4862202e58ead810ade4a55775c90b0b54a"
STLA_HOME="${STLA_HOME:-$HOME/.capy/work/stla-${STLA_VERSION}}"
STLA_BIN="${STLA_HOME}/stla/stla"
STLA_ARCHIVE="${STLA_HOME}/stla-macos-arm64.tar.gz"

die() { printf 'tlc.sh: %s\n' "$*" >&2; exit 1; }

ensure() {
  if [[ -x "${STLA_BIN}" ]]; then
    return 0
  fi
  [[ "$(uname -s)" == "Darwin" && "$(uname -m)" == "arm64" ]] \
    || die "this pin is the macOS arm64 release (got $(uname -s) $(uname -m))"
  command -v curl >/dev/null || die "curl not found"
  command -v shasum >/dev/null || die "shasum not found"
  mkdir -p "${STLA_HOME}"
  if [[ ! -f "${STLA_ARCHIVE}" ]]; then
    printf 'tlc.sh: downloading sTLA+ v%s (macOS arm64) into %s\n' "${STLA_VERSION}" "${STLA_HOME}" >&2
    curl -fsSL --retry 3 -o "${STLA_ARCHIVE}.part" "${STLA_URL}" \
      || die "download failed: ${STLA_URL}"
    mv "${STLA_ARCHIVE}.part" "${STLA_ARCHIVE}"
  fi
  local got
  got="$(shasum -a 256 "${STLA_ARCHIVE}" | awk '{print $1}')"
  [[ "${got}" == "${STLA_SHA256}" ]] \
    || die "sha256 mismatch: got ${got}, expected ${STLA_SHA256}"
  tar -xzf "${STLA_ARCHIVE}" -C "${STLA_HOME}"
  [[ -x "${STLA_BIN}" ]] || die "archive did not contain stla/stla"
  xattr -d com.apple.quarantine "${STLA_BIN}" 2>/dev/null || true
}

ensure

case "${1:-}" in
  ""|-h|--help)
    awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"
    exit 0
    ;;
  --ensure)
    printf 'sTLA+ v%s ready at %s\n' "${STLA_VERSION}" "${STLA_BIN}"
    exit 0
    ;;
  --version)
    exec "${STLA_BIN}" --version
    ;;
esac

SPEC="$1"; shift
[[ -f "${SPEC}" ]] || die "spec not found: ${SPEC}"
if [[ $# -gt 0 && "${1}" != "--" ]]; then
  CFG="$1"; shift
else
  CFG="${SPEC%.tla}.cfg"
fi
[[ -f "${CFG}" ]] || die "config not found: ${CFG} (pass it explicitly or create ${CFG})"
if [[ $# -gt 0 && "${1}" == "--" ]]; then
  shift
  exec "${STLA_BIN}" tlc -config "${CFG}" "$@" "${SPEC}"
fi

exec "${STLA_BIN}" tlc -config "${CFG}" "${SPEC}"
