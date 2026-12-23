# DevOps automation with Bash

Problem Statement 2: **Objective 1 — System Health Monitoring** and **Objective 4 — Application Health Checker**.

## Requirements

- Bash 4 or later, awk, date and sleep.
- Linux with /proc and GNU df for system_health.sh.
- curl for app_health.sh (HTTP and HTTPS support).
- On Windows, use a Linux environment such as WSL with Ubuntu. Run these scripts in its Bash terminal, not directly in PowerShell. Git Bash is not a Linux system monitor.

On Ubuntu/WSL, install dependencies if missing:

```bash
sudo apt-get update
sudo apt-get install -y bash curl coreutils gawk ca-certificates
cd /mnt/c/Tasks/wisecow/scripts/devops
```

The .sh files use Linux LF line endings. Run with `bash FILE.sh`; executable permission is optional.

## System health monitoring

```bash
bash system_health.sh
bash system_health.sh --cpu-threshold 80 --memory-threshold 80 --disk-threshold 85 --max-processes 500
bash system_health.sh --disk-path / --require-process nginx --require-process sshd
bash system_health.sh --watch --interval 60 --log system-health.log
```

Each snapshot reports UTC time, OK/ALERT, CPU/memory/disk usage and observed process count. Threshold breaches and missing required processes produce console alerts; --log appends reports and alerts to a file. Its parent directory must exist. Thresholds trigger when values are strictly greater than their configured limit.

- CPU uses differences in aggregate /proc/stat counters over --sample-seconds (default 1). Idle and I/O wait count as idle; guest counters are not double-counted.
- Memory uses MemTotal minus MemAvailable from /proc/meminfo.
- Disk is used blocks divided by total blocks for the filesystem containing --disk-path.
- Processes are counted from /proc. Optional required checks use exact comm names (often truncated to 15 characters), not command-line substrings. Unreadable process names trigger an incomplete-check alert. The snapshot is approximate because processes start/exit during enumeration.

--watch repeats until Ctrl+C, waiting --interval seconds after each completed snapshot. Processes visible depend on permissions and namespaces. This is a Linux host monitor, not a Windows or cgroup-aware container monitor. In WSL it reports the Linux environment, not the Windows host.

## Application health checker

```bash
bash app_health.sh http://localhost:8080/
bash app_health.sh https://example.com/ --checks 5 --interval 10 --timeout 5 --log app-health.log
bash app_health.sh http://localhost:8080/ --checks 0 --interval 30
bash app_health.sh https://example.com/health --expected-status 200 --expected-status 204
```

The default is one GET request with a five-second curl maximum duration. HTTP 200 is UP by default. Other statuses, DNS/connectivity failures, timeouts and certificate validation failures are DOWN. Expected statuses are configurable and repeatable. Redirects are not followed; a 3xx is DOWN unless explicitly accepted. User curl configuration is disabled so it cannot silently override TLS verification or redirect behavior. The response body is discarded; application business behavior is not validated.

Each report includes status, HTTP code (000 if unavailable), response time, curl exit code, counts and observed availability percentage. Availability means successful samples / total samples during this run, not historical uptime or an SLA. A finite run exits unsuccessfully if any sample was DOWN, even if a later check recovers.

URLs containing embedded credentials are rejected. URLs and headers are not written to reports. Private keys are never needed. For local certificates use --ca-file with a public CA certificate; certificate verification is never disabled.

### Check Wisecow HTTPS from WSL

Keep the Windows Traefik port-forward running. WSL localhost forwarding and Windows hosts-file resolution depend on your WSL networking mode; verify reachability before interpreting a DOWN result. The Windows hosts entry may also need to be added to WSL's /etc/hosts (127.0.0.1 only if Windows localhost is reachable from WSL).

Find the CA location in Windows PowerShell with `mkcert -CAROOT`, then translate that path to /mnt/c/... in WSL and run:

```bash
bash app_health.sh https://wisecow.local:8443/ --ca-file /mnt/c/PATH/TO/mkcert/rootCA.pem --checks 3 --interval 5
```

Replace the CA path with the actual path. Do not copy rootCA-key.pem. If WSL cannot reach Windows localhost, run against a reachable address with the correct hostname/certificate mapping or test a Linux-hosted HTTP endpoint first.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | System healthy, or all completed HTTP checks UP |
| 1 | System alert, or at least one HTTP check DOWN |
| 2 | Invalid arguments or configuration/measurement/logging failure |
| 130 | Interrupted with Ctrl+C |

Use `echo $?` immediately after a script to inspect its result. Reports append without log rotation; configure logrotate for long-running monitoring.

## Scheduling

Example cron entry, using absolute script/log paths and a user allowed to write the log:

```cron
*/5 * * * * /bin/bash /opt/devops-scripts/system_health.sh --log /var/log/devops-health.log
```

## Tests

```bash
bash -n system_health.sh
bash -n app_health.sh
bash tests/test.sh
```

Tests simulate curl responses for healthy, failed, redirected, custom-status and timeout requests, test invalid arguments/logging, and exercise real /proc readings and a missing-process alert on Linux. These simulated HTTP tests do not prove network or TLS reachability. The repository workflow `.github/workflows/devops-scripts.yml` runs syntax and behavior tests on Ubuntu from scripts/devops.

See VALIDATION.md for checks actually completed. These scripts implement the two selected assessment objectives using Bash.
