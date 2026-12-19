#!/usr/bin/env bash
set -euo pipefail
umask 077

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$ROOT/../scripts/minikube-env.sh"
CERTS="$ROOT/certs"
KUBECONFIG_OUT="$ROOT/users.kubeconfig"

current_context="$(kubectl config current-context)"
if [[ "$current_context" != "sprint5" ]]; then
  echo "current context is $current_context, expected sprint5" >&2
  exit 1
fi

mkdir -p "$CERTS"

cluster="$(kubectl config view --minify -o jsonpath='{.contexts[0].context.cluster}')"
current_server="$(kubectl config view --minify -o jsonpath='{.clusters[0].cluster.server}')"
current_ca="$(kubectl config view --minify -o jsonpath='{.clusters[0].cluster.certificate-authority}')"
ca_file="$CERTS/ca.crt"
if [[ -n "$current_ca" ]]; then
  ca_file="$current_ca"
else
  current_ca_data="$(kubectl config view --minify -o jsonpath='{.clusters[0].cluster.certificate-authority-data}')"
  if [[ -z "$current_ca_data" ]]; then
    echo "current kubeconfig has no certificate-authority or certificate-authority-data" >&2
    exit 1
  fi
  printf '%s' "$current_ca_data" | base64 -d > "$ca_file"
fi

rm -f "$KUBECONFIG_OUT"
kubectl --kubeconfig="$KUBECONFIG_OUT" config set-cluster "$cluster" \
  --server="$current_server" --certificate-authority="$ca_file" --embed-certs=true >/dev/null
chmod 600 "$KUBECONFIG_OUT"
echo "cluster: $cluster"

for spec in alice:developers bob:platform-admins carol:security dave:operations; do
  user="${spec%%:*}"
  group="${spec#*:}"

  key="$CERTS/$user.key"
  csr_file="$CERTS/$user.csr"
  crt="$CERTS/$user.crt"

  if [[ ! -f "$key" ]]; then
    openssl genrsa -out "$key" 2048 >/dev/null 2>&1
  fi
  openssl req -new -key "$key" -out "$csr_file" -subj "/CN=$user/O=$group" >/dev/null 2>&1

  csr_name="sprint5-$user"
  kubectl delete csr "$csr_name" --ignore-not-found >/dev/null 2>&1 || true
  csr_b64="$(base64 < "$csr_file" | tr -d '\n')"

  cat <<EOF | kubectl apply -f - >/dev/null
apiVersion: certificates.k8s.io/v1
kind: CertificateSigningRequest
metadata:
  name: $csr_name
spec:
  request: $csr_b64
  signerName: kubernetes.io/kube-apiserver-client
  usages:
  - client auth
EOF

  kubectl certificate approve "$csr_name" >/dev/null
  cert=""
  for _ in $(seq 1 60); do
    cert="$(kubectl get csr "$csr_name" -o jsonpath='{.status.certificate}')"
    if [[ -n "$cert" ]]; then
      break
    fi
    sleep 2
  done
  if [[ -z "$cert" ]]; then
    echo "certificate was not issued for $user" >&2
    exit 1
  fi

  printf '%s' "$cert" | base64 -d > "$crt"
  kubectl --kubeconfig="$KUBECONFIG_OUT" config set-credentials "$user" \
    --client-certificate="$crt" --client-key="$key" --embed-certs=true >/dev/null
  kubectl --kubeconfig="$KUBECONFIG_OUT" config set-context "$user" \
    --cluster="$cluster" --user="$user" >/dev/null

  echo "user $user: created, group $group"
done

echo "kubeconfig: $KUBECONFIG_OUT"
