#!/usr/bin/env bash
set -euo pipefail

TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${TESTS_DIR}/.."

test_scripts=()
while IFS= read -r test_script; do
  test_scripts+=("${test_script}")
done < <(find "${TESTS_DIR}" -maxdepth 1 -type f -name 'test.*.sh' | sort)

if [ "${#test_scripts[@]}" -eq 0 ]; then
  echo "No test scripts found in ${TESTS_DIR}" >&2
  exit 1
fi

for test_script in "${test_scripts[@]}"; do
  echo ""
  echo "=== $(basename "${test_script}") ==="
  "${test_script}"
done
