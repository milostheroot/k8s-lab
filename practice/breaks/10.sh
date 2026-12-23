#!/usr/bin/env bash
# SPOILER: this file is the answer. Do not read it before solving the ticket.
set -euo pipefail
NS=vote
kubectl -n $NS delete secret db-credentials
kubectl -n $NS delete pod db-0 --wait=false
