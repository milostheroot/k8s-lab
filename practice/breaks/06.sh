#!/usr/bin/env bash
# SPOILER: this file is the answer. Do not read it before solving the ticket.
set -euo pipefail
NS=vote
kubectl -n $NS apply -f - <<'YAML'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: security-baseline
spec:
  podSelector: {}
  policyTypes: [Ingress, Egress]
YAML
kubectl -n $NS rollout restart deploy/worker deploy/result
