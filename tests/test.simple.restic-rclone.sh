#!/usr/bin/env bash
set -euo pipefail

export RESTIC_REPOSITORY="rclone:/tmp/dest"
exec "$(dirname "${BASH_SOURCE[0]}")/test.simple.restic.sh"
