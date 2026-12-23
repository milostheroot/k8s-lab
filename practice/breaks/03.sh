#!/usr/bin/env bash
# SPOILER: this file is the answer. Do not read it before solving the ticket.
set -euo pipefail
NS=vote
kubectl -n $NS patch sts db -p '{"spec":{"template":{"spec":{"nodeSelector":{"disktype":"ssd"}}}}}'
