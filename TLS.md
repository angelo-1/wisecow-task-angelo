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

Record the installed chart version using `helm list -n traefik`; reuse `--version VERSION` when reproducing that installation. Docker Desktop should expose the LoadBalancer service on localhost ports 80 and 443. If these ports are already in use, resolve the conflict or use the alternate port-forward test below.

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

```powershell
kubectl get ingress -n wisecow
curl.exe -I http://wisecow.local/
curl.exe --http1.0 --fail --show-error https://wisecow.local/
```

HTTP should redirect to HTTPS. Open https://wisecow.local and inspect the browser's certificate information. Do not bypass certificate warnings: verify the hostname, mkcert CA installation and TLS Secret if validation fails.

If the Windows curl build does not use the Windows trust store, explicitly supply the CA certificate with `curl.exe --cacert "$(mkcert -CAROOT)\rootCA.pem" --http1.0 https://wisecow.local/`.

If Docker Desktop does not expose localhost:443, use:

```powershell
kubectl port-forward -n traefik service/traefik 8443:443
```

Then visit https://wisecow.local:8443. This verifies HTTPS through Traefik but does not test the LoadBalancer or the HTTP redirect. For application connection-reset errors, inspect Wisecow logs separately; the upstream netcat server handles requests serially.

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

Configuration is prepared; live controller installation and HTTPS verification must be completed on the Docker Desktop machine.
