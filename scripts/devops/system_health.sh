#!/usr/bin/env bash
# Linux health snapshot. Exit: 0 healthy, 1 alert, 2 error.
set -euo pipefail
export LC_ALL=C
cpu_limit=80 memory_limit=80 disk_limit=85 max_processes=500
disk_path=/ sample_seconds=1 interval=60 watch=false log_file=
required=()
usage() {
  cat <<'EOF'
Usage: bash system_health.sh [options]
  --cpu-threshold N       Percent, default 80
  --memory-threshold N    Percent, default 80
  --disk-threshold N      Percent, default 85
  --max-processes N       Default 500
  --disk-path PATH        Default /
  --require-process NAME  Exact /proc comm name; repeatable
  --sample-seconds N      CPU sample duration, default 1
  --watch                Repeat until Ctrl+C
  --interval N           Delay after each report, default 60 seconds
  --log FILE             Append reports; parent must exist
EOF
}
die() { echo "ERROR: $*" >&2; exit 2; }
trap 'exit 130' INT
while (($#)); do
  case "$1" in
    --help|-h) usage; exit 0 ;;
    --watch) watch=true; shift; continue ;;
    --cpu-threshold|--memory-threshold|--disk-threshold|--max-processes|--disk-path|--require-process|--sample-seconds|--interval|--log)
      (($# >= 2)) || die "Missing value for $1"
      case "$1" in
        --cpu-threshold) cpu_limit=$2 ;; --memory-threshold) memory_limit=$2 ;;
        --disk-threshold) disk_limit=$2 ;; --max-processes) max_processes=$2 ;;
        --disk-path) disk_path=$2 ;; --require-process) required+=("$2") ;;
        --sample-seconds) sample_seconds=$2 ;; --interval) interval=$2 ;; --log) log_file=$2 ;;
      esac
      shift 2 ;;
    *) die "Unknown option: $1" ;;
  esac
done
number() { [[ $1 =~ ^[0-9]+([.][0-9]+)?$ ]]; }
for value in "$cpu_limit" "$memory_limit" "$disk_limit"; do
  number "$value" && awk -v n="$value" 'BEGIN {exit !(n>=0 && n<=100)}' || die 'Thresholds must be 0-100'
done
for value in "$sample_seconds" "$interval"; do
  number "$value" && awk -v n="$value" 'BEGIN {exit !(n>0)}' || die 'Durations must be positive numbers'
done
[[ $max_processes =~ ^[0-9]+$ ]] || die 'max-processes must be a nonnegative integer'
max_processes=$((10#$max_processes))
[[ $(uname -s) == Linux && -r /proc/stat && -r /proc/meminfo ]] || die 'Linux with /proc is required (use WSL on Windows)'
for command in awk df date sleep; do command -v "$command" >/dev/null || die "Missing command: $command"; done
if [[ -n $log_file ]]; then : >> "$log_file" || die 'Cannot open log file'; fi
cpu_sample() {
  awk '/^cpu / {total=0; for(i=2;i<=9 && i<=NF;i++)total+=$i; print total, $5+$6; found=1; exit} END {if(!found)exit 1}' /proc/stat
}
while :; do
  before=$(cpu_sample) || die 'Cannot read CPU counters'
  read -r total1 idle1 <<< "$before"
  sleep "$sample_seconds"
  after=$(cpu_sample) || die 'Cannot read CPU counters'
  read -r total2 idle2 <<< "$after"
  cpu=$(awk -v t1="$total1" -v i1="$idle1" -v t2="$total2" -v i2="$idle2" 'BEGIN {d=t2-t1; if(d<=0 || i2<i1)exit 1; printf "%.2f",100*(d-(i2-i1))/d}') || die 'CPU counters did not advance normally'
  memory=$(awk '/^MemTotal:/ {t=$2} /^MemAvailable:/ {a=$2; found=1} END {if(t<=0 || !found || a<0 || a>t)exit 1; printf "%.2f",100*(t-a)/t}' /proc/meminfo) || die 'Cannot read memory counters'
  disk_data=$(df -Pk -- "$disk_path") || die 'Cannot inspect disk path'
  disk=$(awk 'NR==2 {if($2<=0)exit 1; printf "%.2f",100*$3/$2; found=1} END {if(!found)exit 1}' <<< "$disk_data") || die 'Cannot read disk usage'
  declare -A names=()
  process_count=0 unreadable=0
  for entry in /proc/[0-9]*; do
    [[ -d $entry ]] || continue
    process_count=$((process_count+1))
    if [[ -r $entry/comm ]]; then
      if IFS= read -r name < "$entry/comm"; then
        [[ -n $name ]] && names["$name"]=$(( ${names["$name"]:-0} + 1 ))
      fi
    elif [[ -d $entry ]]; then
      unreadable=$((unreadable+1))
    fi
  done
  alerts=()
  for metric in cpu memory disk; do
    case "$metric" in cpu) value=$cpu limit=$cpu_limit ;; memory) value=$memory limit=$memory_limit ;; disk) value=$disk limit=$disk_limit ;; esac
    if awk -v v="$value" -v t="$limit" 'BEGIN {exit !(v>t)}'; then alerts+=("$metric usage $value% exceeds $limit%"); fi
  done
  ((process_count <= max_processes)) || alerts+=("process count $process_count exceeds $max_processes")
  for name in "${required[@]}"; do [[ -n ${names["$name"]:-} ]] || alerts+=("required process not observed: $name"); done
  ((unreadable == 0)) || alerts+=("$unreadable process names unreadable")
  status=OK; ((${#alerts[@]} == 0)) || status=ALERT
  timestamp=$(date -u +'%Y-%m-%dT%H:%M:%SZ')
  line="$timestamp status=$status cpu_percent=$cpu memory_percent=$memory disk_percent=$disk process_count=$process_count unreadable_processes=$unreadable"
  printf '%s\n' "$line"
  [[ -z $log_file ]] || printf '%s\n' "$line" >> "$log_file" || die 'Log write failed'
  for alert in "${alerts[@]}"; do
    printf 'ALERT: %s\n' "$alert"
    [[ -z $log_file ]] || printf 'ALERT: %s\n' "$alert" >> "$log_file" || die 'Log write failed'
  done
  if [[ $watch == false ]]; then [[ $status == OK ]] && exit 0 || exit 1; fi
  sleep "$interval"
done
