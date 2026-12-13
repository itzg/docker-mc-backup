#!/usr/bin/env bash
set -euo pipefail

set -x

WORKDIR="$(readlink -m "$(dirname "${0}")")"

cd "${WORKDIR}/.."

TMP_DIR="$(mktemp --directory)"
trap 'sudo rm -rf "${TMP_DIR}"' EXIT

: "${SRC_DIR:=/tmp/source}"
: "${DEST_DIR:=/tmp/dest}"
: "${RCON_PATH:=/usr/bin/rcon-cli}"

export RESTIC_REPOSITORY="${DEST_DIR}"
export RESTIC_PASSWORD=1234
export LOCAL_SRC_DIR="${TMP_DIR}/${SRC_DIR}"
export LOCAL_DEST_DIR="${TMP_DIR}/${DEST_DIR}"
export TMP_DIR

"${WORKDIR}/common.bootstrap.sh"

restic() {
  docker run --rm \
      --env RESTIC_REPOSITORY \
      --env RESTIC_PASSWORD \
      --entrypoint=restic \
      --mount "type=bind,src=${LOCAL_SRC_DIR},dst=${SRC_DIR}" \
      --mount "type=bind,src=${LOCAL_DEST_DIR},dst=${DEST_DIR}" \
      localhost:5000/itzg/mc-backup:latest "${@}"
}

# A snapshot from 10 days ago must survive with PRUNE_BACKUPS_DAYS=30
restic init
restic backup --host restic-host --tag mc_backups --tag world \
  --time "$(date -d '10 days ago' '+%F %T')" "${SRC_DIR}"

timeout 50 docker run --rm \
          --env SRC_DIR="${SRC_DIR}" \
          --env BACKUP_INTERVAL=0 \
          --env INITIAL_DELAY=0s \
          --env BACKUP_METHOD=restic \
          --env RESTIC_REPOSITORY \
          --env RESTIC_PASSWORD \
          --env RESTIC_HOSTNAME=restic-host \
          --env PRUNE_BACKUPS_DAYS=30 \
          --mount "type=bind,src=${LOCAL_SRC_DIR},dst=${SRC_DIR}" \
          --mount "type=bind,src=${LOCAL_DEST_DIR},dst=${DEST_DIR}" \
          --mount "type=bind,src=${TMP_DIR}/rcon-cli,dst=${RCON_PATH}" \
          localhost:5000/itzg/mc-backup:latest

[ 2 -eq "$(restic snapshots --json | jq length)" ]
