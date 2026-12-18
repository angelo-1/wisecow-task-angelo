# Local HTTPS with Traefik and mkcert

This demonstration uses wisecow.local, resolved by the Windows hosts file, and a certificate signed by mkcert's local CA. It is trusted only on machines where that CA is installed. It is not a publicly trusted Internet endpoint. TLS terminates at Traefik; traffic to the Wisecow service is HTTP inside Kubernetes.

## 1. Install tools

In PowerShell:

```powershell
winget install --exact --id Helm.Helm
winget install --exact --id FiloSottile.mkcert
```

Open a new PowerShell window afterward. Verify `helm version` and `mkcert -version`.

## 2. Install the ingress controller

From C:\Tasks\wisecow, with Docker Desktop Kubernetes running:

```powershell
kubectl config use-context docker-desktop
helm repo add traefik https://traefik.github.io/charts
helm repo update
helm upgrade --install traefik traefik/traefik --namespace traefik --create-namespace --kube-context docker-desktop --values infra/traefik-values.yaml --wait --timeout 5m
kubectl get svc -n traefik
```

Record the installed chart version using `helm list -n traefik`; reuse `--version VERSION` when reproducing that installation. LoadBalancer reachability depends on the Docker Desktop provisioner. The demonstrated setup uses the explicit localhost port-forward on 8443 below; do not assume the service address is reachable from Windows.

## 3. Generate the certificate outside the repository

Run under your normal Windows user. mkcert -install adds a local CA to your trust store and may request administrator approval. Protect its rootCA-key.pem; never share or commit it.

```powershell
mkcert -install
New-Item -ItemType Directory -Path C:\Tasks\wisecow-certs -Force
mkcert -cert-file C:\Tasks\wisecow-certs\wisecow.local.pem -key-file C:\Tasks\wisecow-certs\wisecow.local-key.pem wisecow.local
kubectl create secret tls wisecow-tls --namespace wisecow --cert=C:\Tasks\wisecow-certs\wisecow.local.pem --key=C:\Tasks\wisecow-certs\wisecow.local-key.pem
kubectl apply -n wisecow -f k8s/ingress.yaml
```

The namespace must already exist from application deployment. If the TLS secret already exists, update it with `kubectl create secret tls ... --dry-run=client -o yaml | kubectl apply -f -`, using the same certificate/key arguments. The private key is stored in the Kubernetes Secret, not in Git or GitHub Actions. Renew with mkcert and update the secret before expiry.

## 4. Map the hostname

Open Notepad as Administrator and open:

`C:\Windows\System32\drivers\etc\hosts`

Add this line once and save:

```text
127.0.0.1 wisecow.local
```

Restart the browser if necessary.

## 5. Verify

Start forwarding to Traefik and keep this PowerShell window open:

```powershell
kubectl port-forward -n traefik service/traefik 8443:443
```

In another window:

```powershell
kubectl get ingress -n wisecow
curl.exe --http1.0 --fail --show-error https://wisecow.local:8443/
```

Open https://wisecow.local:8443 and inspect the browser's certificate information. Do not bypass certificate warnings; verify the hostname, CA trust and Secret instead. The cow and fortune were displayed at this URL during local setup.

If Windows curl does not use the Windows trust store, use `curl.exe --cacert "$(mkcert -CAROOT)\rootCA.pem" --http1.0 https://wisecow.local:8443/`.

This verifies TLS through Traefik, not LoadBalancer reachability or port-80 redirect behavior. If the LoadBalancer is separately reachable on localhost ports 80/443, test `curl.exe -I http://wisecow.local/` for a redirect and access https://wisecow.local. The redirect is configured but was not verified by the 8443 demonstration.

For application connection resets, inspect Wisecow logs separately; its upstream netcat server handles requests serially.

## Continuous deployment

The workflow applies the Ingress after confirming that its TLS Secret and Traefik ingress class exist. Install Traefik and create the secret once before pushing this change. Subsequent application releases keep using the secret; the workflow does not install tools, generate certificates, or change Windows trust/hosts settings.

## Troubleshooting

```powershell
kubectl describe ingress wisecow -n wisecow
kubectl get secret wisecow-tls -n wisecow
kubectl logs -n traefik deployment/traefik --tail=50
kubectl get endpointslices -n wisecow
```

## References

- https://doc.traefik.io/traefik/setup/kubernetes/
- https://github.com/FiloSottile/mkcert

Local controller installation and browser access over HTTPS were demonstrated. Other machines must install their own local CA/certificate and hostname mapping to reproduce the setup.
