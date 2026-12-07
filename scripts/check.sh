#!/bin/bash
# The one entry point for every check in this repo. CI runs it (one job per part), the
# pre-push hook runs its quick tier, and `make deploy` runs it before anything reaches Fly.
# Exits non-zero on the first failure and always ends with one PASS or FAIL line.
#
#   scripts/check.sh                          # full tier, every part: python, docker, ios
#   scripts/check.sh --fast                   # quick tier (python only): ruff, mypy, pytest without coverage
#   scripts/check.sh --part python            # one part; repeat --part for several
#   scripts/check.sh --part python --part docker
#
# Parts, full tier:
#   python  ruff, mypy, the pytest suite with the 92% coverage floor (the Makefile targets)
#   docker  build the image, boot it in demo mode, wait for GET /health
#   ios     the shared iOS check stage (ios/ios.conf): the scheme's tests on a pinned simulator
# With --fast, `--part ios` passes --fast to the shared stage (it skips UI test targets).
set -euo pipefail
cd "$(dirname "$0")/.."

usage() { echo "usage: $0 [--fast] [--part python|docker|ios]..." >&2; exit 2; }

tier=full
parts=()
while [ $# -gt 0 ]; do
  case "$1" in
    --fast) tier=fast ;;
    --part)
      [ $# -ge 2 ] || usage
      case "$2" in python|docker|ios) parts+=("$2") ;; *) usage ;; esac
      shift ;;
    --part=*)
      case "${1#--part=}" in python|docker|ios) parts+=("${1#--part=}") ;; *) usage ;; esac ;;
    -h|--help) sed -n '2,15p' "$0"; exit 0 ;;
    *) usage ;;
  esac
  shift
done
if [ ${#parts[@]} -eq 0 ]; then
  if [ "$tier" = fast ]; then parts=(python); else parts=(python docker ios); fi
fi

start=$SECONDS
step=setup
container=
timings=()
finish() {
  local status=$?
  [ -z "$container" ] || docker rm -f "$container" >/dev/null 2>&1 || true
  [ ${#timings[@]} -eq 0 ] || echo "timings: ${timings[*]}"
  if [ "$status" -eq 0 ]; then
    echo "PASS: scripts/check.sh $tier tier (${parts[*]}) in $((SECONDS - start))s"
  else
    echo "FAIL: scripts/check.sh $tier tier (${parts[*]}) at '$step' after $((SECONDS - start))s"
  fi
}
trap finish EXIT

mkdir -p build
fast_flag=
[ "$tier" = fast ] && fast_flag=--fast

check_python() {
  if [ "$tier" = fast ]; then
    step="python: ruff + mypy + pytest (no coverage)"
    echo "== $step"
    make --no-print-directory lint typecheck test-fast
  else
    step="python: ruff + mypy + pytest with coverage"
    echo "== $step"
    make --no-print-directory lint typecheck test
  fi
}

check_docker() {
  step="docker: build"
  echo "== $step"
  docker info >/dev/null 2>&1 || { echo "error: no Docker daemon is running" >&2; return 1; }
  local log=build/check-docker.log
  docker build -t chess-dashboard:check . > "$log" 2>&1 || { tail -30 "$log"; return 1; }
  step="docker: boot in demo mode and GET /health"
  echo "== $step"
  # A container name and host port of its own, so parallel checks never collide.
  container=chess-dashboard-check-$$
  docker run -d --name "$container" -e DEMO_MODE=1 -p 127.0.0.1::8050 chess-dashboard:check >/dev/null
  local port
  port=$(docker port "$container" 8050/tcp | head -1 | sed 's/.*://')
  for _ in $(seq 1 30); do
    if curl -fsS "http://127.0.0.1:$port/health"; then echo; echo "healthy"; return 0; fi
    sleep 2
  done
  echo "error: the health check never passed" >&2
  docker logs "$container" 2>&1 | tail -30
  return 1
}

check_ios() {
  command -v xcodebuild >/dev/null || { echo "error: the ios part needs Xcode (xcodebuild)" >&2; return 1; }
  # The shared iOS check stage (~/Projects/skills/scripts/ios/ADOPTION.md), set up by
  # ios/ios.conf: preflight, xcodegen, then the scheme's tests (the ChessDashboardKit suite) on
  # the pinned simulator. IOS_SIM gives a run its own simulator copy; the CI runner sets it.
  local shared=$HOME/Projects/skills/scripts/ios/check.sh
  [ -x "$shared" ] || { echo "error: the shared iOS check is missing: $shared (clone ~/Projects/skills)" >&2; return 1; }
  step="ios: shared check stage${fast_flag:+ (--fast)}"
  echo "== $step"
  (cd ios && "$shared" ${fast_flag:+"$fast_flag"})
}

for part in "${parts[@]}"; do
  part_start=$SECONDS
  "check_$part"
  timings+=("$part=$((SECONDS - part_start))s")
done
step=done
