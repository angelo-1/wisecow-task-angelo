# Wisecow: Docker, Kubernetes and HTTPS

A DevOps demonstration of containerizing the [upstream Wisecow application](https://github.com/nyrahul/wisecow), deploying it to Docker Desktop Kubernetes, and automating image publishing and deployment with GitHub Actions.

Wisecow serves cow-themed fortunes using Bash, fortune, cowsay and netcat. The application listens on port 4499.

## Architecture

```text
GitHub push -> GitHub-hosted build and HTTP smoke test -> GHCR image
                                                        |
                     Windows self-hosted runner <-------+
                                  |
                         Docker Desktop Kubernetes
                                  |
Browser -> HTTPS Traefik Ingress -> Service port 80 -> Wisecow pods port 4499
```

The Deployment runs two replicas with startup, readiness and liveness probes, CPU/memory limits, a non-root user, dropped capabilities and a read-only root filesystem. A writable /tmp volume holds the application's FIFO.

## Repository layout

| Path | Purpose |
| --- | --- |
| Dockerfile | Container image and application dependencies |
| wisecow.sh | Original Wisecow application |
| k8s/deployment.yaml | Two-replica application deployment |
| k8s/service.yaml | ClusterIP service |
| k8s/ingress.yaml | HTTPS routing for wisecow.local |
| infra/traefik-values.yaml | Traefik controller configuration and HTTP redirect |
| .github/workflows/build-image.yml | Build, smoke test, publish and deploy |
| KUBERNETES.md | Manual deployment and troubleshooting |
| TLS.md | Local certificate, ingress and hostname setup |
| scripts/devops/ | Bash system and application health monitoring scripts |

## DevOps health scripts

The repository includes two Bash monitoring scripts in [scripts/devops](scripts/devops):

- `system_health.sh` reports CPU, memory, disk and process health on Linux or WSL.
- `app_health.sh` checks HTTP/HTTPS availability and exit status for a URL.

Requirements: Bash, `awk`, `curl`, `date`, `sleep` and Linux `/proc` access. On Windows, run the scripts from WSL or another Linux environment, not directly in PowerShell.

```bash
cd scripts/devops
bash system_health.sh
bash system_health.sh --watch --interval 60 --log system-health.log
bash app_health.sh https://wisecow.local:8443/ --checks 3 --interval 5
bash tests/test.sh
```

For local Wisecow checks, keep the Traefik port-forward running and pass the mkcert CA with `--ca-file` if the host certificate is not trusted in WSL. Full options and examples are in [scripts/devops/README.md](scripts/devops/README.md). GitHub Actions runs syntax and behavior checks through `.github/workflows/devops-scripts.yml`.

## Prerequisites

- Windows with Docker Desktop running Linux containers and Kubernetes enabled.
- Git and kubectl; the docker-desktop context must be available.
- Helm and mkcert for local HTTPS.
- A public GHCR package for unauthenticated cluster pulls.
- For automatic deployment, a registered Windows x64 runner with label wisecow-local, running under the Windows user that has Kubernetes access.

## Build and run locally

```powershell
git clone https://github.com/angelo-1/wisecow-task-angelo.git
cd wisecow-task-angelo
docker build -t wisecow:v1 .
docker run --rm -p 4499:4499 wisecow:v1
```

Visit http://localhost:4499. Stop with Ctrl+C. Run the remaining commands from the repository directory; the original development checkout is C:\Tasks\wisecow.

## Deploy to Kubernetes

Follow [KUBERNETES.md](KUBERNETES.md) to deploy the application and check its rollout. It uses a published SHA-tagged image from ghcr.io/angelo-1/wisecow-task-angelo. Local docker build tags and GHCR tags are separate references.

For a fresh cluster, deploy the Deployment and Service first, then complete [TLS.md](TLS.md). That guide installs Traefik, creates the wisecow-tls Secret outside Git and adds the Windows hosts mapping.

Start HTTPS access:

```powershell
kubectl --context docker-desktop port-forward -n traefik service/traefik 8443:443
```

Keep the command running and visit **https://wisecow.local:8443**. The hosts file must map wisecow.local to 127.0.0.1, and the mkcert CA must be trusted on the browsing machine.

## CI/CD behavior

- Branch pushes build and HTTP-test the container on a GitHub-hosted Ubuntu runner, then publish a full commit-SHA tag to GHCR.
- Pull requests build and test without publishing or deploying.
- Main pushes also publish latest and, after the build passes, deploy using the matching commit-SHA image tag on the self-hosted Windows runner.
- Deployment checks the docker-desktop context, applies the application and Ingress, and waits for rollout completion. It requires Traefik and wisecow-tls to have been provisioned first.
- The workflow renders the release image into temporary manifests; it does not commit image-tag changes back to Git.
- workflow_dispatch can run the build/publish steps manually; the deployment job is restricted to push events on main.

GHCR publishing uses GitHub's built-in GITHUB_TOKEN. No personal access token or kubeconfig is stored in the workflow. Kubernetes authentication comes from the runner user's local configuration. Keep the public GHCR package accessible separately from repository visibility.

Start the configured runner from its separate folder with `C:\Tasks\actions-runner\run.cmd`. Keep the PC, Docker Desktop and runner active for deployments. Stop the runner with Ctrl+C after demonstrations. Self-hosted runners execute workflow code on their host: this setup is for a controlled local demonstration, with trusted main changes. These job conditions are not a security boundary against malicious workflow changes; a disposable isolated deployment host is preferable for a shared public project.

## Verify and troubleshoot

```powershell
kubectl --context docker-desktop get pods -n wisecow
kubectl --context docker-desktop get services -n wisecow
kubectl --context docker-desktop get ingress -n wisecow
kubectl --context docker-desktop rollout status -n wisecow deployment/wisecow --timeout=180s
kubectl --context docker-desktop logs -n wisecow deployment/wisecow --tail=30
curl.exe --http1.0 --fail --show-error https://wisecow.local:8443/
```

Check Actions for both build and deployment results. For image pull failures, check the GHCR tag and package visibility. For TLS errors, check the hosts entry, local CA trust and certificate Secret. The upstream netcat server handles requests serially; connection resets can interrupt port-forward sessions. Inspect pod logs/restarts and restart forwarding when needed.

To roll back an application release:

```powershell
kubectl --context docker-desktop rollout undo deployment/wisecow -n wisecow
kubectl --context docker-desktop rollout status deployment/wisecow -n wisecow
```

The next successful main deployment will apply its own image again.

## Scope and verification

Application deployment, automated deployment and browser access to the cow/fortune over the local HTTPS URL were demonstrated during setup. Each new commit must still be checked in Actions. The workflow verifies application HTTP during build and Kubernetes rollout during deployment; it does not automatically validate browser trust or the public HTTPS endpoint.

This is a local deployment, not a public website. Certificates are signed by a local CA, not a public certificate authority. TLS terminates at Traefik; internal service traffic is HTTP. Port forwarding on 8443 verifies HTTPS but not LoadBalancer reachability or the configured port-80 HTTP redirect. A production deployment would need suitable hosting, DNS, publicly trusted certificate management and isolated deployment credentials.

Private keys and the mkcert CA must never be committed. The local certificate files are stored outside the repository in C:\Tasks\wisecow-certs; matching key/certificate patterns are also ignored by Git.

## Problem Statement 2: Bash automation

Two objectives are implemented in [scripts/devops](scripts/devops/README.md):

1. **System Health Monitoring**: Linux CPU, memory, disk and process checks with configurable thresholds and console/log alerts.
2. **Application Health Checker**: HTTP(S) status checks, timeouts, configurable accepted codes, repeated checks and sampled availability reports.

Run in Ubuntu/WSL from the repository root:

```bash
cd scripts/devops
bash tests/test.sh
bash system_health.sh
bash app_health.sh https://example.com/ --checks 3 --interval 5
```

For an intentional alert and logging test, run `bash system_health.sh --max-processes 1 --log health.log`; it should exit 1 when more than one process is observed. Generated logs are ignored. See [the validation record](scripts/devops/VALIDATION.md) for observed WSL results and limitations. The separate [Bash test workflow](.github/workflows/devops-scripts.yml) runs on a GitHub-hosted Ubuntu runner.

## Attribution and license

The original application is from nyrahul/wisecow. Its Git history and [Apache-2.0 license](LICENSE) are retained. This repository adds container, Kubernetes, CI/CD and local TLS configuration. Repository visibility is public as required by this assignment's access-control instruction.
