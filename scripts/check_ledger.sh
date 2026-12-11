#!/usr/bin/env bash

failures=0

fail() {
  echo "[FAIL] $1" >&2
  failures=$((failures + 1))
}

pass() {
  echo "[PASS] $1"
}

check_structure() {
  local dir
  echo "--- Phase 1: Structure ---"
  for dir in batches scripts tests/sample_batches; do
    if [[ -d "$dir" ]]; then
      pass "directory $dir exists"
    else
      fail "missing directory $dir"
    fi
  done
  if [[ -f tests/expected_output.txt ]]; then
    pass "tests/expected_output.txt exists"
  else
    fail "missing tests/expected_output.txt"
  fi
}

check_scripts() {
  local script first_line
  echo "--- Phase 2: Script hygiene & syntax ---"
  for script in scripts/*.sh; do
    first_line=$(head -n 1 "$script")
    if [[ "$first_line" == "#!/usr/bin/env bash" || "$first_line" == "#!/bin/bash" ]]; then
      pass "$script shebang OK"
    else
      fail "$script has a bad shebang"
    fi
    if [[ -x "$script" ]]; then
      pass "$script is executable"
    else
      fail "$script is not executable"
    fi
    if bash -n "$script"; then
      pass "$script syntax OK"
    else
      fail "$script has syntax errors"
    fi
  done
}

check_secrets() {
  echo "--- Phase 3: Secret scan ---"
  if grep -rnE --exclude="check_ledger.sh" "CARD_NUMBER=|CVV=|SECRET_KEY=" batches/ scripts/; then
    fail "possible secret found"
  else
    pass "no secrets found"
  fi
}

check_batches() {
  local file tx_id category status amount extra line_no
  echo "--- Phase 4: CSV validation ---"
  for file in batches/*.csv; do
    if [[ ! -s "$file" ]]; then
      fail "$file is empty"
      continue
    fi
    line_no=0
    while IFS=, read -r tx_id category status amount extra || [[ -n "$tx_id" ]]; do
      line_no=$((line_no + 1))
      if [[ -z "$tx_id" || -z "$category" || -z "$status" || -z "$amount" || -n "$extra" ]]; then
        fail "$file line $line_no: must have exactly 4 columns"
        continue
      fi
      if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
        fail "$file line $line_no: bad status '$status'"
      fi
      if [[ ! "$amount" =~ ^[0-9]+$ ]]; then
        fail "$file line $line_no: bad amount '$amount'"
      fi
    done < "$file"
  done
}

check_functional_test() {
  echo "--- Phase 5: Functional test ---"
  if diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
    pass "report matches expected output"
  else
    fail "report differs from expected output"
  fi
}

check_structure
check_scripts
check_secrets
check_batches
check_functional_test

if (( failures == 0 )); then
  echo "RESULT: ALL CHECKS PASSED!"
  exit 0
else
  echo "RESULT: $failures CHECK(S) FAILED!" >&2
  exit 1
fi
