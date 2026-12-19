#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$ROOT/../../scripts/minikube-env.sh"

fail=0

kubectl -n gatekeeper-system wait --for=condition=Ready pod -l control-plane=audit-controller --timeout=180s >/dev/null
kubectl -n gatekeeper-system wait --for=condition=Ready pod -l control-plane=controller-manager --timeout=180s >/dev/null

labels="$(kubectl get ns audit-zone --show-labels)"
pods="$(kubectl -n gatekeeper-system get pods --no-headers)"
for label in \
  "pod-security.kubernetes.io/enforce=restricted" \
  "pod-security.kubernetes.io/audit=restricted" \
  "pod-security.kubernetes.io/warn=restricted"; do
  if grep -q "$label" <<< "$labels"; then
    echo "OK: audit-zone label $label"
  else
    echo "FAIL: audit-zone label $label missing"
    fail=1
  fi
done

if grep -q "gatekeeper-audit.*Running" <<< "$pods"; then
  echo "OK: gatekeeper-audit is Running"
else
  echo "FAIL: gatekeeper-audit is not Running"
  fail=1
fi

if grep -q "gatekeeper-controller-manager.*Running" <<< "$pods"; then
  echo "OK: gatekeeper-controller-manager is Running"
else
  echo "FAIL: gatekeeper-controller-manager is not Running"
  fail=1
fi

for template in hostpath privilegedcontainer runasnonroot readonlyrootfilesystem; do
  if kubectl get constrainttemplates "$template" >/dev/null 2>&1; then
    echo "OK: ConstraintTemplate $template exists"
  else
    echo "FAIL: ConstraintTemplate $template missing"
    fail=1
  fi
done

for resource in hostpath privilegedcontainer runasnonroot readonlyrootfilesystem; do
  if kubectl get "$resource" >/dev/null 2>&1; then
    echo "OK: constraint resource $resource exists"
  else
    echo "FAIL: constraint resource $resource missing"
    fail=1
  fi
done

exit "$fail"
