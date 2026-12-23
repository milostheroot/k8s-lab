#!/usr/bin/env bash
# SPOILER: this file is the answer. Do not read it before solving the ticket.
set -euo pipefail
NS=vote
STATE="$(cd "$(dirname "$0")/.." && pwd)/.state"
mkdir -p "$STATE"
[[ -f $STATE/coredns-corefile ]] || kubectl -n kube-system get cm coredns -o jsonpath='{.data.Corefile}' > "$STATE/coredns-corefile"
kubectl -n kube-system get cm coredns -o json \
  | sed 's/kubernetes cluster\.local /kubernetes cluster.lan /' \
  | kubectl apply -f -
kubectl -n kube-system rollout restart deploy/coredns
kubectl -n kube-system rollout status deploy/coredns --timeout=120s
kubectl -n $NS rollout restart deploy/worker deploy/vote deploy/result
