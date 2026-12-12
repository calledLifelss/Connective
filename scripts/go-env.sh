# Shared Go resolver for release scripts: PATH first, then known
# user-space/system installs. Provides go_run() for update-tool calls.
# The resolved toolchain is VERSION-CHECKED against the pin in
# .github/versions.env: trusting any `go` on PATH silently drifted
# release builds from CI (bug38). Override with
# CONNECTIVE_ALLOW_GO_VERSION_MISMATCH=1 only for local experiments.
# shellcheck disable=SC2148
_GO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GO_VERSION_PIN=""
if [ -f "$_GO_ROOT/.github/versions.env" ]; then
  # shellcheck disable=SC1091
  . "$_GO_ROOT/.github/versions.env"
  GO_VERSION_PIN="$GO_VERSION"
fi
_GO_BIN="$(command -v go || true)"
if [ -z "$_GO_BIN" ]; then
  for _c in "$HOME/.local/golang-root/usr/lib/golang/bin/go" \
           "$HOME/.local/golang-root/bin/go" \
           /usr/local/go/bin/go /usr/lib/golang/bin/go; do
    if [ -x "$_c" ]; then _GO_BIN="$_c"; break; fi
  done
fi
unset _c
if [ -n "$_GO_BIN" ] && [ -n "$GO_VERSION_PIN" ]; then
  _go_ver="$("$_GO_BIN" version 2>/dev/null | sed -n 's/.*go\([0-9]*\.[0-9]*\).*/\1/p' | head -1)"
  if [ "$_go_ver" != "$GO_VERSION_PIN" ]; then
    if [ "${CONNECTIVE_ALLOW_GO_VERSION_MISMATCH:-}" = "1" ]; then
      echo "warning: go version $_go_ver != pinned $GO_VERSION_PIN (override set)" >&2
    else
      echo "error: go toolchain version $_go_ver != pinned $GO_VERSION_PIN (.github/versions.env)" >&2
      echo "error: cached/PATH toolchains are not trusted without verification; install go $GO_VERSION_PIN or set CONNECTIVE_ALLOW_GO_VERSION_MISMATCH=1" >&2
      return 1 2>/dev/null || exit 1
    fi
  fi
  unset _go_ver
fi
go_run() {
  if [ -z "$_GO_BIN" ]; then
    echo "go toolchain not found" >&2
    return 1
  fi
  # update-tool lives in the backend module: run from the module root
  # so package resolution works regardless of caller CWD.
  (cd "$_GO_ROOT/backend" && \
    GOFLAGS="${GOFLAGS:-}" GOPROXY="${GOPROXY:-off}" GOTOOLCHAIN=local \
    "$_GO_BIN" run "$@")
}
