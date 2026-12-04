#!/bin/bash
# run_suite.sh <simv> <title> <hex>...  -- runs each program, prints one line each, fails if any fail.
simv="$1"; title="$2"; shift 2
pass=0; fail=0; failed=()
echo "== $title"
for h in "$@"; do
  name=$(basename "$h" .hex)
  out=$("$simv" +program="$h" 2>&1)
  verdict=$(echo "$out" | grep -E '^(PASS|FAIL|LOCKSTEP|HANG|TIMEOUT)' | head -1)
  stats=$(echo "$out" | grep '^cycles=' | head -1)
  if [[ "$verdict" == PASS ]]; then pass=$((pass+1)); printf "  %-22s PASS  %s\n" "$name" "$stats"
  else fail=$((fail+1)); failed+=("$name"); printf "  %-22s %s\n" "$name" "$verdict"; fi
done
echo "   -> $pass passed, $fail failed"
[[ $fail -eq 0 ]] || { echo "   failed: ${failed[*]}"; exit 1; }
