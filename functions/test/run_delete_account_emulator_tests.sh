#!/usr/bin/env sh
set -eu

cd "$(dirname "$0")/.."
exec "${NODE_BIN:-node}" --test \
  test/delete_account_data.test.js \
  test/delete_account_callable_emulator.test.js \
  test/reject_withdrawal_request.test.js \
  test/reject_withdrawal_callable_emulator.test.js
