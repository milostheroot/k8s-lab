#!/usr/bin/env bash
# SPOILER: this file is the answer. Do not read it before solving the ticket.
set -euo pipefail
NS=vote
kubectl -n $NS apply -f - <<'YAML'
apiVersion: v1
kind: ResourceQuota
metadata:
  name: team-budget
spec:
  hard:
    requests.cpu: "2"
    requests.memory: 2Gi
    limits.cpu: "4"
    limits.memory: 4Gi
YAML
kubectl -n $NS rollout restart deploy/vote
kubectl -n $NS delete pod -l app=worker --wait=false
