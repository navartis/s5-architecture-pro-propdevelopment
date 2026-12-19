#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$ROOT/../../scripts/minikube-env.sh"

fail=0

for f in Task7/insecure-manifests/*.yaml; do
  if output="$(kubectl apply --dry-run=server -f "$f" 2>&1)"; then
    echo "FAIL: $f accepted by admission"
    fail=1
  elif grep -q "violates PodSecurity" <<< "$output"; then
    echo "OK: PodSecurity rejected $f"
  else
    echo "FAIL: $f rejected, but not by PodSecurity"
    printf '%s\n' "$output"
    fail=1
  fi
done

if output="$(kubectl apply --dry-run=server -f Task7/verify/gatekeeper-only-probe.yaml 2>&1)"; then
  echo "FAIL: gatekeeper-only-probe accepted by admission"
  fail=1
elif grep -qi "validation.gatekeeper.sh" <<< "$output" || grep -q "readonlyrootfs" <<< "$output"; then
  echo "OK: Gatekeeper rejected gatekeeper-only-probe"
else
  echo "FAIL: gatekeeper-only-probe rejected, but not by Gatekeeper"
  printf '%s\n' "$output"
  fail=1
fi

for f in Task7/secure-manifests/*.yaml; do
  if output="$(kubectl apply --dry-run=server -f "$f" 2>&1)"; then
    echo "OK: $f accepted by admission"
  else
    echo "FAIL: $f rejected by admission"
    printf '%s\n' "$output"
    fail=1
  fi
done

exit "$fail"
