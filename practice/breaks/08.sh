#!/usr/bin/env bash
# SPOILER: this file is the answer. Do not read it before solving the ticket.
set -euo pipefail
cd "$(dirname "$0")/../.."
vagrant ssh worker2 -c 'sudo systemctl disable --now containerd'
