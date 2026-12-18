# Kubernetes deployment

Enable Docker Desktop Kubernetes and confirm that the node is Ready. Run commands from the repository directory in PowerShell.

```powershell
kubectl config use-context docker-desktop
kubectl get nodes
kubectl create namespace wisecow --dry-run=client -o yaml | kubectl apply -f -
kubectl apply --dry-run=server -n wisecow -f k8s/deployment.yaml -f k8s/service.yaml
kubectl apply -n wisecow -f k8s/deployment.yaml -f k8s/service.yaml
kubectl rollout status -n wisecow deployment/wisecow --timeout=180s
kubectl get pods -n wisecow
kubectl get services -n wisecow
kubectl port-forward -n wisecow service/wisecow 8080:80
```

Visit http://localhost:8080 while forwarding runs. This is an HTTP diagnostic route. For HTTPS use [TLS.md](TLS.md).

The checked-in Deployment uses a previously published GHCR commit-SHA tag. To select a different release for manual deployment, replace that image reference with the full SHA tag from a successful build. Automatic deployment renders the current build's SHA tag in a temporary manifest without changing this file.

Building `wisecow:v1` locally does not replace the GHCR image selected by the Deployment. If using a local image instead, explicitly change the image reference and ensure the Kubernetes node's image store contains it. For ImagePullBackOff, check tag existence, GHCR package visibility and pod events.

Two replicas are configured with non-root execution, resource limits, HTTP probes and writable /tmp on an otherwise read-only root filesystem. The Service routes port 80 to container port 4499. kubectl service port-forward chooses a pod for the session; it is not a test of balancing across replicas.

```powershell
kubectl describe pods -n wisecow
kubectl logs -n wisecow deployment/wisecow --tail=30
kubectl get events -n wisecow --sort-by=.lastTimestamp
```

If forwarding exits with a connection reset, check restarts and logs, then restart forwarding. The original netcat application handles requests serially.

Provision Traefik and the TLS Secret before applying k8s/ingress.yaml or running the complete deployment workflow. See [README.md](README.md) for the architecture and CI/CD behavior.
