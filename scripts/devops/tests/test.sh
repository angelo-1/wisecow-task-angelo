#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
project=$PWD
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
mkdir "$scratch/bin"
cat > "$scratch/bin/curl" <<'EOF'
#!/usr/bin/env bash
printf '%s %s' "${TEST_STATUS:-200}" '0.012'
exit "${TEST_CURL_EXIT:-0}"
EOF
chmod +x "$scratch/bin/curl"
export PATH="$scratch/bin:$PATH"
expect_exit() {
  local wanted=$1 actual=0
  shift
  "$@" > "$scratch/result" 2>&1 || actual=$?
  if [[ $actual != "$wanted" ]]; then cat "$scratch/result"; echo "Expected $wanted, got $actual"; exit 1; fi
}
expect_exit 0 bash app_health.sh http://localhost/
grep -q 'status=UP' "$scratch/result"
export TEST_STATUS=503
expect_exit 1 bash app_health.sh http://localhost/ --checks 2 --interval 0.01 --log "$scratch/check.log"
grep -q 'down_checks=2' "$scratch/result"
[[ $(wc -l < "$scratch/check.log") == 2 ]]
export TEST_STATUS=302
expect_exit 1 bash app_health.sh http://localhost/
export TEST_STATUS=204
expect_exit 0 bash app_health.sh http://localhost/ --expected-status 204
export TEST_STATUS=200 TEST_CURL_EXIT=28
expect_exit 1 bash app_health.sh http://localhost/
grep -q 'curl_exit=28' "$scratch/result"
unset TEST_CURL_EXIT
expect_exit 2 bash app_health.sh http://user:password@localhost/
expect_exit 2 bash app_health.sh http://localhost/ --timeout 0
expect_exit 2 bash system_health.sh --cpu-threshold 101
if [[ $(uname -s) == Linux ]]; then
  # A real /proc snapshot with permissive limits should run without errors.
  expect_exit 0 bash system_health.sh --cpu-threshold 100 --memory-threshold 100 --disk-threshold 100 --max-processes 1000000 --sample-seconds 0.1
  expect_exit 1 bash system_health.sh --require-process missing_process_for_test --cpu-threshold 100 --memory-threshold 100 --disk-threshold 100 --max-processes 1000000 --sample-seconds 0.1
  grep -q 'required process not observed' "$scratch/result"
fi
echo 'Bash behavior tests passed'
