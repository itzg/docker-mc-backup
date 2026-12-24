#!/usr/bin/env bash
set -euo pipefail

set -x

WORKDIR="$(readlink -m "$(dirname "${0}")")"

cd "${WORKDIR}/.."

TMP_DIR="$(mktemp --directory)"
trap 'sudo rm -rf "${TMP_DIR}"' EXIT

: "${SRC_DIR:=/tmp/source}"
: "${DEST_DIR:=/tmp/dest}"
: "${REMOTE_DIR:=/tmp/remote}"
: "${RCON_PATH:=/usr/bin/rcon-cli}"

export LOCAL_SRC_DIR="${TMP_DIR}/${SRC_DIR}"
export LOCAL_DEST_DIR="${TMP_DIR}/${DEST_DIR}"
export LOCAL_REMOTE_DIR="${TMP_DIR}/${REMOTE_DIR}"
export TMP_DIR

"${WORKDIR}/common.bootstrap.sh"
mkdir -p "${LOCAL_REMOTE_DIR}"
touch -d "1 hour ago" "${LOCAL_REMOTE_DIR}/world-previous.tar.gz"

# With pruning by days disabled, PRUNE_BACKUPS_COUNT must not make rclone remove every backup
timeout 50 docker run --rm \
          --env SRC_DIR="${SRC_DIR}" \
          --env DEST_DIR="${DEST_DIR}" \
          --env BACKUP_INTERVAL=0 \
          --env INITIAL_DELAY=0s \
          --env BACKUP_METHOD=rclone \
          --env RCLONE_REMOTE=:local \
          --env RCLONE_DEST_DIR="${REMOTE_DIR}" \
          --env PRUNE_BACKUPS_DAYS=0 \
          --env PRUNE_BACKUPS_COUNT=5 \
          --mount "type=bind,src=${LOCAL_SRC_DIR},dst=${SRC_DIR}" \
          --mount "type=bind,src=${LOCAL_DEST_DIR},dst=${DEST_DIR}" \
          --mount "type=bind,src=${LOCAL_REMOTE_DIR},dst=${REMOTE_DIR}" \
          --mount "type=bind,src=${TMP_DIR}/rcon-cli,dst=${RCON_PATH}" \
          localhost:5000/itzg/mc-backup:latest 2>&1 | tee "${TMP_DIR}/output"

tree "${LOCAL_REMOTE_DIR}"
[ 2 -eq "$(find "${LOCAL_REMOTE_DIR}" -maxdepth 1 -type f -name '*.tar.gz' | wc -l)" ]
# rclone removes files in the background, so also make sure it was not asked to
if grep "Pruning backup files older than" "${TMP_DIR}/output"; then
  exit 1
fi
