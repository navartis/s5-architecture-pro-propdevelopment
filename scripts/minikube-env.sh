#!/usr/bin/env bash
# Source this file from the repository root:
# source scripts/minikube-env.sh
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
export MINIKUBE_HOME="$REPO_ROOT/.minikube"
export KUBECONFIG="$REPO_ROOT/.kube/config"
