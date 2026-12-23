#!/usr/bin/env bash
# SPOILER: this file is the answer. Do not read it before solving the ticket.
set -euo pipefail
NS=vote
kubectl -n $NS set image deploy/vote vote=dockersamples/examplevotingapp_vote:v2.1
