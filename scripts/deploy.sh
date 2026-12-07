#!/bin/bash
# Deploys to Fly only what is on GitHub's main and only once it passes the check. Refuses when
# the working tree has changes (tracked or untracked: fly deploy ships the folder as it is), when
# HEAD is not origin/main, or when the full python + docker check fails. The image is labeled
# with the short commit, so every Fly release maps to one commit (`fly releases --image`).
#
#   scripts/deploy.sh      # or: make deploy
set -euo pipefail
cd "$(dirname "$0")/.."

refuse() { echo "REFUSED: not deploying: $*" >&2; exit 1; }

git fetch --quiet origin main || refuse "could not fetch origin/main"
if [ -n "$(git status --porcelain)" ]; then
  git status --short >&2
  refuse "the working tree has changes; commit or remove them first"
fi
head=$(git rev-parse HEAD)
[ "$head" = "$(git rev-parse origin/main)" ] \
  || refuse "HEAD ($(git rev-parse --short HEAD)) is not origin/main ($(git rev-parse --short origin/main)); push or pull first"

scripts/check.sh --part python --part docker || refuse "the check failed"

# The check must not have changed the tree it just passed.
[ -z "$(git status --porcelain)" ] || refuse "the working tree changed during the check"
[ "$(git rev-parse HEAD)" = "$head" ] || refuse "HEAD moved during the check"

label=$(git rev-parse --short HEAD)
echo "== fly deploy --image-label $label"
fly deploy --image-label "$label"
