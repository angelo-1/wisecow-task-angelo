# Step 2: Deploy to Kubernetes locally

Prerequisite: build and test `wisecow:v1` using the Dockerfile first. Enable Kubernetes in Docker Desktop and wait for it to become ready. Install kubectl or use Docker Desktop's bundled kubectl if it is not on PATH.

Run these commands from C:\Tasks\wisecow in PowerShell:

```powershell
kubectl config use-context docker-desktop
kubectl get nodes
docker build -t wisecow:v1 .
kubectl create namespace wisecow --dry-run=client -o yaml | kubectl apply -f -
kubectl apply --dry-run=server -n wisecow -f k8s/
kubectl apply -n wisecow -f k8s/
kubectl rollout status -n wisecow deployment/wisecow --timeout=180s
kubectl get pods,svc -n wisecow
kubectl port-forward -n wisecow service/wisecow 8080:80
```

Keep port-forward running and visit http://localhost:8080. Press Ctrl+C to stop forwarding. The Deployment runs two replicas; the ClusterIP Service routes to ready pods and port-forward provides local access. The application listens on 4499; the Service exposes port 80.

The image uses IfNotPresent so an existing local image can run without a registry. Your Kubernetes node must have the image available: Docker Desktop may use a separate image store depending on its provisioner/settings. If pods show ErrImagePull/ImagePullBackOff, load the image into the cluster's image store or push it to an accessible registry and replace `image: wisecow:v1` with that registry reference. For kind use `kind load docker-image wisecow:v1`; for minikube use `minikube image load wisecow:v1`. The registry workflow will be added in a later step.

The container runs as UID 10001, has resource limits and startup/readiness/liveness probes, and uses a read-only root filesystem with writable /tmp for the application's FIFO.

Troubleshooting:

```powershell
kubectl describe pods -n wisecow
kubectl logs -n wisecow deployment/wisecow
kubectl get events -n wisecow --sort-by=.lastTimestamp
```

Commit this step after reviewing and testing it:

```powershell
git add k8s KUBERNETES.md
git commit -m "Add Kubernetes deployment and service"
git push origin main
```

TLS and automated builds/deployments are subsequent steps. These manifests have not yet been applied to a live cluster from the authoring session.
