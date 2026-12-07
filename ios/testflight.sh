#!/bin/bash
# Ships to TestFlight with the shared ship (~/Projects/skills/scripts/ios/ADOPTION.md), set up
# by ios.conf: a clean main equal to origin, the check gate, archive with the UTC timestamp as
# the build number, export, upload, ledger, kept archive, notes, and a v<version>+<build> tag.
# Credentials come from ~/.appstoreconnect/asc.env and signing.env, never this repo.
#
#   ios/testflight.sh --dry-run     # verify checkout, credentials and profiles; change nothing
#   ios/testflight.sh --no-upload   # check, archive and export only
#   ios/testflight.sh               # ship
set -euo pipefail
cd "$(dirname "$0")"
exec "$HOME/Projects/skills/scripts/ios/ship.sh" "$@"
