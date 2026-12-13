#!/bin/bash
# Compare the current receiver's rules with a pre-optimization source checkout.
set -euo pipefail
baseline=$(cd "${1:?Provide the baseline CodeDrop checkout}" && pwd)
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
echo "Results in $work"
echo "Columns: workload, checked operations, CPU us/op, elapsed us/op"
uptime
getconf _NPROCESSORS_ONLN
swiftc --version
Tests/Performance/build.sh "$baseline" "$work/base" -D BASELINE
Tests/Performance/build.sh . "$work/new"
"$work/base" "$work/names.json" --reference
for round in {1..5}; do
    for version in base new; do
        uptime
        "$work/$version" "$work/names.json" "${2:-1}" | tee "$work/$version-$round.txt"
    done
done
python3 Tests/Performance/summary.py "$work"
