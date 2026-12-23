#!/usr/bin/env bash
# HTTP availability checker. Exit: 0 all UP, 1 any DOWN, 2 setup error.
set -euo pipefail
export LC_ALL=C
url= timeout=5 interval=30 checks=1 ca_file= log_file=
expected=(200)
custom_status=false
usage() {
  cat <<'EOF'
Usage: bash app_health.sh URL [options]
  --timeout N            curl maximum request duration; default 5 seconds
  --checks N             Default 1; 0 repeats until Ctrl+C
  --interval N           Delay between checks; default 30 seconds
  --expected-status N    Repeatable; replaces default 200
  --ca-file FILE         PEM CA certificate for verified local HTTPS
  --log FILE             Append reports; parent directory must exist
EOF
}
die() { echo "ERROR: $*" >&2; exit 2; }
trap 'exit 130' INT
while (($#)); do
  case "$1" in
    --help|-h) usage; exit 0 ;;
    --timeout|--checks|--interval|--expected-status|--ca-file|--log)
      (($# >= 2)) || die "Missing value for $1"
      case "$1" in
        --timeout) timeout=$2 ;; --checks) checks=$2 ;; --interval) interval=$2 ;;
        --ca-file) ca_file=$2 ;; --log) log_file=$2 ;;
        --expected-status)
          [[ $2 =~ ^[1-5][0-9][0-9]$ ]] || die 'Expected status must be 100-599'
          if [[ $custom_status == false ]]; then expected=(); custom_status=true; fi
          expected+=("$2") ;;
      esac
      shift 2 ;;
    --*) die "Unknown option: $1" ;;
    *) [[ -z $url ]] || die 'Only one URL is accepted'; url=$1; shift ;;
  esac
done
[[ $url =~ ^https?://[^/[:space:]]+ ]] || die 'Supply an HTTP(S) URL'
authority=${url#*://}; authority=${authority%%/*}
[[ $authority != *@* ]] || die 'URLs with embedded credentials are not accepted'
[[ $url != *$'\n'* && $url != *$'\r'* ]] || die 'URL must not contain line breaks'
for value in "$timeout" "$interval"; do
  [[ $value =~ ^[0-9]+([.][0-9]+)?$ ]] && awk -v n="$value" 'BEGIN {exit !(n>0)}' || die 'Timeout and interval must be positive numbers'
done
[[ $checks =~ ^[0-9]+$ ]] || die 'checks must be a nonnegative integer'
checks=$((10#$checks))
for command in curl awk date sleep; do command -v "$command" >/dev/null || die "Missing command: $command"; done
[[ -z $ca_file || -r $ca_file ]] || die 'CA certificate is not readable'
if [[ -n $log_file ]]; then : >> "$log_file" || die 'Cannot open log file'; fi
options=(--disable --silent --output /dev/null --max-time "$timeout" --http1.0 --proto '=http,https' --write-out '%{http_code} %{time_total}')
[[ -z $ca_file ]] || options+=(--cacert "$ca_file")
total=0 up=0 down=0
while :; do
  rc=0
  # --disable is first: ignore user curl configuration, including redirects/-k.
  result=$(curl "${options[@]}" --url "$url" 2>/dev/null) || rc=$?
  code=000 elapsed=0
  read -r code elapsed <<< "$result" || true
  state=DOWN
  if ((rc == 0)); then
    for wanted in "${expected[@]}"; do [[ $code != "$wanted" ]] || state=UP; done
  fi
  total=$((total+1))
  if [[ $state == UP ]]; then up=$((up+1)); else down=$((down+1)); fi
  availability=$(awk -v u="$up" -v n="$total" 'BEGIN {printf "%.2f",100*u/n}')
  timestamp=$(date -u +'%Y-%m-%dT%H:%M:%SZ')
  line="$timestamp status=$state http_status=${code:-000} latency_seconds=${elapsed:-0} curl_exit=$rc checks=$total up_checks=$up down_checks=$down observed_availability_percent=$availability"
  printf '%s\n' "$line"
  [[ -z $log_file ]] || printf '%s\n' "$line" >> "$log_file" || die 'Log write failed'
  if ((checks > 0 && total >= checks)); then ((down == 0)) && exit 0 || exit 1; fi
  sleep "$interval"
done
