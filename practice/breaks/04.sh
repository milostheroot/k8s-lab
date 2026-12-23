#!/usr/bin/env bash
# SPOILER: this file is the answer. Do not read it before solving the ticket.
set -euo pipefail
NS=vote
kubectl -n $NS patch deploy result -p '{"spec":{"strategy":{"type":"Recreate","rollingUpdate":null},"template":{"spec":{"containers":[{"name":"result","resources":{"requests":{"memory":"20Mi"},"limits":{"memory":"20Mi"}}}]}}}}'
