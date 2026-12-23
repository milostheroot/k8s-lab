# Kubernetes break/fix lab

A real multi-service app running on your 3-node cluster, plus scripted outages to debug.

## The app

```
 browser ──► vote (Python, 2 pods) ──► redis (queue) ◄── worker (.NET) ──► db (Postgres, PVC)
   :31000                                                                    ▲
 browser ──► result (Node.js) ───────────────────────────────────────────────┘
   :31001
```

- Vote:    http://192.168.155.11:31000
- Results: http://192.168.155.11:31001  (any node IP works: .10, .11, .12)

Manifests are in `app/`, one file per component, with comments. **Read them first.**

## How to play

```bash
cd k8s-lab/practice      # wherever you cloned the repo
./lab.sh verify          # is the app healthy end to end? (casts a real test vote)
./lab.sh list            # list the scenarios
./lab.sh break 02        # break something; you get a ticket with symptoms only
#   ... investigate with kubectl, fix it ...
./lab.sh check           # did you fix it properly?
./lab.sh hint 02 1       # stuck? hint 1, then hint 2
./lab.sh solution 02     # full answer + the lesson (read it even after you solve it)
./lab.sh reset           # put everything back to known-good (keeps the votes)
```

Rules for yourself:
- Don't read `breaks/` or `solutions/` before solving. They are the answers.
- Before fixing, say out loud what the **root cause** is. "I restarted it and it worked" is not a fix.
- Try to fix it the way a real team would: in `app/*.yaml` + `kubectl apply -k app`, not only with `kubectl edit`.

Suggested order: 02, 01, 05, 04, 10, 03, 09, 07, 06, 08, then `./lab.sh break boss` (two random failures at once, no ticket).

## Your debugging toolkit

Work top-down: **what's broken → which object → why**.

```bash
kubectl get pods -n vote -o wide                 # status, restarts, which node
kubectl describe pod <pod> -n vote               # Events at the bottom: read them!
kubectl logs <pod> -n vote [--previous]          # --previous = the crashed container
kubectl get events -n vote --sort-by=.lastTimestamp
kubectl get endpointslices -n vote               # does each Service have pods behind it?
kubectl rollout status|history|undo deploy/<x> -n vote
kubectl top pods -n vote / kubectl top nodes     # needs metrics-server (installed)
kubectl run tmp --rm -it -n vote --image=busybox:1.36 -- sh   # debug pod: nslookup, wget, nc
kubectl exec -it db-0 -n vote -- psql -U postgres -c 'select vote,count(*) from votes group by vote'
vagrant ssh worker2 -c 'sudo journalctl -u kubelet -n 50'   # node-level problems (run from the repo folder)
```

Tip: install `k9s` later, but learn the raw kubectl first.

## Missions (build things, not just fix them)

Do these after a few break/fix rounds. Each one teaches something real.

1. **Scale & self-heal.** Scale vote to 4. Delete a pod and watch the replacement. `kubectl drain worker --ignore-daemonsets --delete-emptydir-data`: where did things go? What happened to db? `uncordon` it.
2. **Persistence.** Note the vote count, `kubectl delete pod db-0`, and check again. Then find the actual files on the node's disk (`kubectl get pv -o yaml`, then `vagrant ssh` to that node).
3. **Rolling update done right.** Add `maxSurge`/`maxUnavailable`, deploy a different image tag, use `rollout history`/`undo`. Add `progressDeadlineSeconds`.
4. **Autoscaling.** Add an HPA on vote (`kubectl autoscale deploy vote -n vote --cpu-percent=50 --min=2 --max=6`). Generate load from a busybox pod with a `while true; do wget -qO- http://vote; done` loop. Watch `kubectl get hpa -w`.
5. **Config the right way.** Move the hard-coded settings into a ConfigMap. Make the vote options "Tabs vs Spaces" (env `OPTION_A`/`OPTION_B` on the vote container).
6. **Proper ingress.** Install MetalLB (IP pool 192.168.155.200-192.168.155.220) and a Gateway API controller (e.g. Envoy Gateway or Traefik). Expose vote.lab / result.lab via hostnames instead of NodePorts. Add them to /etc/hosts.
7. **Lock it down.** Write NetworkPolicies so only the arrows in the diagram above are allowed (scenario 06 is the warm-up).
8. **Backups.** A CronJob that runs `pg_dump` every 5 minutes into a PVC. Then delete the votes table and restore from the dump.
9. **Observability.** Install kube-prometheus-stack with Helm (watch memory: the workers have 2 GB). Make a Grafana dashboard for the app's pods.
10. **Cluster ops.** Back up etcd with `etcdctl snapshot save` on the control-plane. Later: upgrade a node with kubeadm.

## Files

```
app/        the app (kustomize). Source of truth.
lab.sh      setup / verify / break / hint / check / reset
tickets/    what the "user" reports
breaks/     SPOILERS: what each scenario does
solutions/  SPOILERS: hints, root cause, fix, lesson
.state/     scratch state (active scenario, CoreDNS backup)
```
