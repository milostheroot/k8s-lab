#!/usr/bin/env bash
# Turn the whole lab cluster off and on cleanly.
#   ./cluster.sh stop     drain the workers, then shut down all VMs
#   ./cluster.sh start    boot the VMs, uncordon the workers, wait for the apps
#   ./cluster.sh status   show the VMs
#
# The real work is in ansible/cluster-stop.yml and ansible/cluster-start.yml. Ansible
# runs inside the control-plane VM, but only your PC can power the VMs on, hence this script.
set -euo pipefail
cd "$(dirname "$0")"
export MSYS_NO_PATHCONV=1    # Git Bash on Windows: don't rewrite Linux paths

vms()       { vagrant status --machine-readable | tr -d '\r' | awk -F, '$3=="state"{print $2, $4}'; }
all_are()   { ! vms | grep -qv " $1\$"; }

playbook() {
  # Copy the playbooks first, so the VM always runs the current version
  vagrant ssh control-plane -c 'rm -rf ansible' >/dev/null 2>&1
  vagrant upload ansible ansible control-plane >/dev/null
  vagrant ssh control-plane -c "cd ansible && ansible-playbook $1"
}

case ${1:-help} in
  stop)
    if all_are poweroff; then echo "The cluster is already off."; exit 0; fi
    if ! all_are running; then
      echo "Not all VMs are running, so the workers can't be drained cleanly:"; vms
      echo "Run './cluster.sh start' first, or 'vagrant halt' to just switch everything off."
      exit 1
    fi
    if ! playbook cluster-stop.yml; then
      echo
      echo "Stopped before finishing; see the error above. To undo: ./cluster.sh start"
      exit 1
    fi
    echo "Waiting for the VMs to power off..."
    for _ in $(seq 1 30); do
      if all_are poweroff; then echo "The cluster is off. Start it with: ./cluster.sh start"; exit 0; fi
      sleep 3
    done
    echo "Some VMs are still on:"; vms
    echo "Switch them off with: vagrant halt"
    exit 1 ;;
  start)
    vagrant up
    playbook cluster-start.yml ;;
  status) vms ;;
  *) sed -n '2,5p' "$0" | sed 's/^# \{0,1\}//' ;;
esac
