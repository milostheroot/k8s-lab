#!/usr/bin/env bash
# SPOILER: this file is the answer. Do not read it before solving the ticket.
set -euo pipefail
NS=vote
kubectl -n $NS patch deploy vote -p '{"spec":{"template":{"spec":{"containers":[{"name":"vote","livenessProbe":{"httpGet":{"path":"/healthz","port":80}}}]}}}}'
