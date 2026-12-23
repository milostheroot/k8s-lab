#!/usr/bin/env bash
# Break/fix lab driver for the voting app.
#   ./lab.sh setup        install storage + metrics-server, deploy the app
#   ./lab.sh verify       end-to-end test: cast a vote, check it lands in Postgres
#   ./lab.sh list         list the scenarios
#   ./lab.sh break N      break something (N = 01..10, or "boss" for two at once)
#   ./lab.sh ticket N     show the ticket again
#   ./lab.sh hint N [k]   show hint k (1 or 2) for scenario N
#   ./lab.sh solution N   show the full answer (try not to)
#   ./lab.sh reset        put everything back to the known-good state
set -euo pipefail

LAB="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$LAB/.." && pwd)"          # repo root (where the Vagrantfile is)
STATE="$LAB/.state"
# Use the kubeconfig that 'vagrant up' saves in the repo, unless you set your own.
if [[ -z ${KUBECONFIG:-} && -f $ROOT/kubeconfig ]]; then export KUBECONFIG="$ROOT/kubeconfig"; fi
NS=vote
NODE_IP=192.168.155.11
LOCAL_PATH_VER=v0.0.38
METRICS_VER=v0.9.1
mkdir -p "$STATE"

say()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m  ok\033[0m %s\n' "$*"; }
bad()  { printf '\033[1;31mFAIL\033[0m %s\n' "$*"; }

# Run a command on a node VM. Uses 'vagrant ssh', so it works on any OS.
node_ssh() { local node=$1; shift; (cd "$ROOT" && vagrant ssh "$node" -c "$*" -- -o ConnectTimeout=5); }

norm() { printf '%02d' "$((10#$1))" 2>/dev/null || echo "$1"; }

setup() {
  say "Installing local-path storage provisioner ($LOCAL_PATH_VER)"
  kubectl apply -f "https://raw.githubusercontent.com/rancher/local-path-provisioner/$LOCAL_PATH_VER/deploy/local-path-storage.yaml"

  say "Installing metrics-server ($METRICS_VER)"
  kubectl apply -f "https://github.com/kubernetes-sigs/metrics-server/releases/download/$METRICS_VER/components.yaml"
  # kubeadm kubelets use self-signed serving certs; metrics-server must be told to accept them.
  if ! kubectl -n kube-system get deploy metrics-server -o jsonpath='{.spec.template.spec.containers[0].args}' | grep -q insecure-tls; then
    kubectl -n kube-system patch deploy metrics-server --type=json \
      -p '[{"op":"add","path":"/spec/template/spec/containers/0/args/-","value":"--kubelet-insecure-tls"}]'
  fi

  say "Deploying the voting app"
  kubectl apply -k "$LAB/app"
  kubectl -n "$NS" rollout status sts/db --timeout=300s
  for d in redis vote result worker; do kubectl -n "$NS" rollout status "deploy/$d" --timeout=300s; done
  say "Done. Vote:   http://$NODE_IP:31000"
  say "      Result: http://$NODE_IP:31001"
}

vote_count() {
  kubectl -n "$NS" exec db-0 -c postgres -- psql -U postgres -tAc 'select count(*) from votes' 2>/dev/null | tr -d '[:space:]' || true
}

# GET a page, retrying briefly: a just-started pod can take a few seconds to join its Service.
page() {
  local code
  for _ in 1 2 3 4 5; do
    code=$(curl -s -m 3 -o /dev/null -w '%{http_code}' "$1" || true)
    [[ $code == 200 ]] && break
    sleep 2
  done
  echo "$code"
}

verify() {
  local fail=0 code before after id
  say "Checking pages"
  code=$(page "http://$NODE_IP:31000/")
  [[ $code == 200 ]] && ok "vote page answers (200)" || { bad "vote page returned '$code'"; fail=1; }
  code=$(page "http://$NODE_IP:31001/")
  [[ $code == 200 ]] && ok "result page answers (200)" || { bad "result page returned '$code'"; fail=1; }

  say "Casting a test vote and waiting for it to reach Postgres"
  before=$(vote_count); before=${before:-0}
  [[ $before =~ ^[0-9]+$ ]] || before=0
  id="lab-$(date +%s)-$RANDOM"
  code=$(curl -s -m 5 -o /dev/null -w '%{http_code}' -b "voter_id=$id" -d vote=a "http://$NODE_IP:31000/" || true)
  [[ $code == 200 ]] && ok "vote accepted by the vote app" || { bad "vote POST returned '$code'"; fail=1; }
  for _ in $(seq 1 15); do
    after=$(vote_count)
    [[ $after =~ ^[0-9]+$ ]] && (( after > before )) && break
    sleep 2
  done
  if [[ ${after:-} =~ ^[0-9]+$ ]] && (( after > before )); then
    ok "vote counted in Postgres ($before -> $after)"
  else
    bad "vote never reached Postgres (count before=$before, now='${after:-unreadable}')"; fail=1
  fi

  if (( fail )); then bad "App is BROKEN"; return 1; fi
  printf '\n\033[1;32mAll good: the app works end to end.\033[0m\n'
  if [[ -f $STATE/active ]]; then
    echo "(Active scenario: $(cat "$STATE/active"). If you think you fixed it, run ./lab.sh check)"
  fi
}

check() {
  # verify plus a few "did you fix it properly" checks per scenario
  verify || return 1
  local extra=0
  kubectl get nodes --no-headers | grep -v ' Ready ' && { bad "a node is not Ready"; extra=1; }
  local restarts
  restarts=$(kubectl -n "$NS" get pods --no-headers | awk '$3!="Running" && $3!="Completed"{print}')
  [[ -n $restarts ]] && { bad "pods not Running:"; echo "$restarts"; extra=1; }
  if [[ $(kubectl -n "$NS" get deploy vote -o jsonpath='{.status.updatedReplicas}/{.status.replicas}') != 2/2 ]]; then
    bad "vote deployment rollout is not complete"; extra=1
  fi
  if (( extra )); then bad "Works, but not cleanly fixed yet"; return 1; fi
  if [[ -f $STATE/active ]]; then
    ok "Scenario $(cat "$STATE/active") solved. Read the lesson: ./lab.sh solution $(cat "$STATE/active" | cut -d' ' -f1)"
    rm -f "$STATE/active"
  fi
}

list() {
  for f in "$LAB"/tickets/*.md; do
    printf '  %s  %s\n' "$(basename "$f" .md)" "$(head -1 "$f" | sed 's/^# //')"
  done
  echo "  boss  Two random scenarios at once (no ticket hints about which)"
}

ticket()   { cat "$LAB/tickets/$(norm "$1").md"; }
solution() { cat "$LAB/solutions/$(norm "$1").md"; }
hint() {
  local n; n=$(norm "$1"); local k=${2:-1}
  awk -v h="## Hint $k" '$0==h{p=1;next} /^## /{p=0} p' "$LAB/solutions/$n.md"
}

do_break() {
  local n
  if [[ $1 == boss ]]; then
    local picks
    picks=$(printf '%s\n' 01 02 03 04 05 06 07 09 10 | shuf -n 2 | sort)
    say "Boss level: two things are broken. No ticket. Start with ./lab.sh verify"
    for n in $picks; do bash "$LAB/breaks/$n.sh" >/dev/null 2>&1; done
    echo "boss $(echo $picks | tr ' ' '+')" > "$STATE/active"
    echo "(When you are done: ./lab.sh check. The answer is in $STATE/active, don't peek.)"
    return
  fi
  n=$(norm "$1")
  [[ -f $LAB/breaks/$n.sh ]] || { echo "no scenario $n"; exit 1; }
  bash "$LAB/breaks/$n.sh" >/dev/null 2>&1
  echo "$n" > "$STATE/active"
  echo; ticket "$n"; echo
  echo "Stuck? ./lab.sh hint $n 1   then   ./lab.sh hint $n 2"
  echo "Fixed?  ./lab.sh check"
}

reset() {
  say "Restoring nodes"
  for h in worker worker2; do
    node_ssh "$h" 'sudo systemctl enable --now containerd kubelet' >/dev/null 2>&1 || echo "  (could not reach $h with vagrant ssh)"
  done
  kubectl uncordon worker worker2 >/dev/null 2>&1 || true
  kubectl label nodes --all disktype- >/dev/null 2>&1 || true

  if [[ -f $STATE/coredns-corefile ]]; then
    say "Restoring CoreDNS config"
    kubectl -n kube-system create configmap coredns --from-file=Corefile="$STATE/coredns-corefile" \
      --dry-run=client -o yaml | kubectl apply -f -
    kubectl -n kube-system rollout restart deploy/coredns
    kubectl -n kube-system rollout status deploy/coredns --timeout=120s
    rm -f "$STATE/coredns-corefile"
  fi

  say "Removing policies and quotas from namespace $NS"
  kubectl -n "$NS" delete networkpolicy,resourcequota,limitrange --all --ignore-not-found

  say "Recreating workloads from manifests (Postgres data is kept on its volume)"
  kubectl -n "$NS" delete deploy --all --ignore-not-found
  kubectl -n "$NS" delete sts db --ignore-not-found
  kubectl apply -k "$LAB/app"
  kubectl -n "$NS" rollout status sts/db --timeout=300s
  for d in redis vote result worker; do kubectl -n "$NS" rollout status "deploy/$d" --timeout=300s; done
  rm -f "$STATE/active"
  verify
}

cmd=${1:-help}; shift || true
case $cmd in
  setup) setup ;;
  verify) verify ;;
  check) check ;;
  list) list ;;
  break) do_break "${1:?which scenario? see ./lab.sh list}" ;;
  ticket) ticket "${1:?}" ;;
  hint) hint "${1:?}" "${2:-1}" ;;
  solution) solution "${1:?}" ;;
  reset) reset ;;
  *) sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//' ;;
esac
