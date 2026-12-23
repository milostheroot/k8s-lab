#!/usr/bin/env bash
# SPOILER: this file is the answer. Do not read it before solving the ticket.
set -euo pipefail
NS=vote
kubectl -n $NS patch svc redis -p '{"spec":{"selector":{"app":"redis-cache"}}}'
