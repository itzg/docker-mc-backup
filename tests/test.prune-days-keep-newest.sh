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

# Leave a partial copy, like a full disk does
cat > "${TMP_DIR}/rsync" << 'EOF'
#!/bin/bash
touch "${*: -1}/partial"
exit 11
EOF
# Fail the upload only
cat > "${TMP_DIR}/rclone" << 'EOF'
#!/bin/bash
[ "$1" != copy ] || exit 1
exec /usr/bin/rclone "$@"
EOF
chmod +x "${TMP_DIR}/rsync" "${TMP_DIR}/rclone"

run_backup() {
  timeout 50 docker run --rm \
            --env SRC_DIR="${SRC_DIR}" \
            --env DEST_DIR="${DEST_DIR}" \
            --env BACKUP_INTERVAL=0 \
            --env INITIAL_DELAY=0s \
            --mount "type=bind,src=${LOCAL_SRC_DIR},dst=${SRC_DIR}" \
            --mount "type=bind,src=${LOCAL_DEST_DIR},dst=${DEST_DIR}" \
            --mount "type=bind,src=${TMP_DIR}/rcon-cli,dst=${RCON_PATH}" \
            "${@}" \
            localhost:5000/itzg/mc-backup:latest
}

# When every backup fails, only the newest old one must be left
expect_newest_left() {
  tree "${1}"
  [ "${2}" == "$(ls "${1}")" ]
}

touch -d "8 days ago" "${LOCAL_DEST_DIR}/world-8.tar.gz"
touch -d "9 days ago" "${LOCAL_DEST_DIR}/world-9.tar.gz"
run_backup --env INCLUDES=missing
expect_newest_left "${LOCAL_DEST_DIR}" world-8.tar.gz
sudo rm -rf "${LOCAL_DEST_DIR}"

mkdir -p "${LOCAL_DEST_DIR}/my world-8" "${LOCAL_DEST_DIR}/my world-9"
touch -d "8 days ago" "${LOCAL_DEST_DIR}/my world-8"
touch -d "9 days ago" "${LOCAL_DEST_DIR}/my world-9"
run_backup --env BACKUP_METHOD=rsync --env BACKUP_NAME="my world" \
  --mount "type=bind,src=${TMP_DIR}/rsync,dst=/usr/local/bin/rsync"
expect_newest_left "${LOCAL_DEST_DIR}" "my world-8"

# Backups that work are linked to the previous one, also with a space in the name
for _ in 1 2; do
  run_backup --env BACKUP_METHOD=rsync --env BACKUP_NAME="my world"
  sleep 1
done
[ 2 -eq "$(find "${LOCAL_DEST_DIR}" -name backup_me.1.json -path "*/include_dir/*" -links 2 | wc -l)" ]

mkdir -p "${LOCAL_REMOTE_DIR}"
touch -d "8 days ago" "${LOCAL_REMOTE_DIR}/world-8.tar.gz"
touch -d "9 days ago" "${LOCAL_REMOTE_DIR}/world-9.tar.gz"
run_backup --env BACKUP_METHOD=rclone \
  --env RCLONE_REMOTE=:local \
  --env RCLONE_DEST_DIR="${REMOTE_DIR}" \
  --mount "type=bind,src=${LOCAL_REMOTE_DIR},dst=${REMOTE_DIR}" \
  --mount "type=bind,src=${TMP_DIR}/rclone,dst=/usr/local/bin/rclone" 2>&1 | tee "${TMP_DIR}/output"
# rclone removes files in the background, so check which ones it was asked to remove
grep "world-9.tar.gz" "${TMP_DIR}/output"
if grep "world-8.tar.gz" "${TMP_DIR}/output"; then
  exit 1
fi
