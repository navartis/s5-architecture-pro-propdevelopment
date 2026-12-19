#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$ROOT/../../scripts/minikube-env.sh"

kubectl apply -f https://raw.githubusercontent.com/open-policy-agent/gatekeeper/v3.24.0/deploy/gatekeeper.yaml
kubectl -n gatekeeper-system rollout status deploy/gatekeeper-audit --timeout=300s
kubectl -n gatekeeper-system rollout status deploy/gatekeeper-controller-manager --timeout=300s
