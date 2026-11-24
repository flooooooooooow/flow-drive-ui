#!/bin/sh
# Runs every test in tests/viz/. Each test is a program whose main returns 0 on success and prints a
# PASS line. Usage: tools/run_viz_tests.sh [name ...]   (names without viz_test_ or .flow)
cd "$(dirname "$0")/.." || exit 1
if [ $# -gt 0 ]; then
    tests=""
    for n in "$@"; do tests="$tests tests/viz/viz_test_$n.flow"; done
else
    tests=$(ls tests/viz/viz_test_*.flow)
fi
pass=0
fail=0
for t in $tests; do
    name=$(basename "$t" .flow)
    out=$(nice -n 10 flow run "$t" 2>&1)
    if echo "$out" | grep -q "^PASS $name" && echo "$out" | grep -q "Exit code: 0"; then
        echo "$out" | grep "^PASS $name" | sed 's/^PASS/PASS /'
        pass=$((pass + 1))
    else
        echo "FAIL  $name"
        echo "$out" | grep -E "^FAIL|error:|Exit code" | head -8
        fail=$((fail + 1))
    fi
done
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
