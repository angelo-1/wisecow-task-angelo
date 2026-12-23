# Validation record

The following results were observed in Ubuntu/WSL on 18 December 2026 and supplied in the assessment setup session. The integrated scripts match those tested files.

| Check | Result |
| --- | --- |
| `bash tests/test.sh` | Passed: Bash behavior tests passed |
| Default Linux system snapshot | OK: CPU 6.19%, memory 38.84%, disk 0.15%, process count 26; no unreadable process names |
| Process threshold and log output | ALERT recorded in health.log: 26 processes exceeded the configured limit of 1 |
| Three real HTTPS checks of example.com | All UP with HTTP 200; observed availability 100% |
| Unavailable endpoint at 127.0.0.1:1 | DOWN, curl exit 7, script exit 1 |
| Wisecow HTTPS check from WSL | DOWN, curl exit 7 (connection failure); successful WSL-to-Windows HTTPS connectivity is not claimed |

The deterministic application tests simulate HTTP success/error/redirect/custom-status and curl timeout results. System tests also sample real /proc counters and check a missing-process alert. Simulated responses are not live TLS or DNS tests.

The Windows browser separately displayed Wisecow through the local Traefik HTTPS endpoint during Problem Statement 1 setup. That does not establish that WSL can reach the same Windows localhost port.

The GitHub workflow `.github/workflows/devops-scripts.yml` runs shell syntax checks and behavior tests on Ubuntu after publication. Its result must be checked on the final pushed commit; this record does not claim an unseen CI result.

Generated monitoring logs and certificate/private-key files are excluded from submission.

On 23 December 2026, all three shell syntax checks and the behavior tests passed again under Git Bash on Windows. The Linux-only /proc test cases are skipped in that environment; the earlier WSL results remain the live Linux evidence. Both workflow YAML files, all three application manifests and Traefik values parsed successfully, and local documentation links were checked.
