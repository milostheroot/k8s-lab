# k8s-lab

A 3-node Kubernetes cluster on your own PC, built with one command, plus a break/fix lab
with a real multi-service app and 10 realistic outages to debug.

- **Vagrant** creates 3 Rocky Linux 9 VMs in VirtualBox.
- **Ansible** turns them into a kubeadm cluster: containerd, Kubernetes v1.36, Calico.
- **practice/** is the lab: a voting app (Python, Redis, .NET, Postgres, Node.js) and scripted outages.

```
control-plane  192.168.155.10   2 CPU, 4 GB
worker         192.168.155.11   2 CPU, 2 GB
worker2        192.168.155.12   2 CPU, 2 GB
```

## What you need

- A PC with **at least 16 GB RAM** (the VMs use 8 GB), about 30 GB free disk, and an x86-64 CPU
  with virtualization enabled in the BIOS. Apple Silicon Macs are not supported.
- [VirtualBox](https://www.virtualbox.org/wiki/Downloads) 7.x
- [Vagrant](https://developer.hashicorp.com/vagrant/install) 2.4+
- [Git](https://git-scm.com/downloads). On Windows, Git for Windows includes **Git Bash**,
  which you'll use to run the lab scripts.
- [kubectl](https://kubernetes.io/docs/tasks/tools/) on your PC (optional, but you'll want it)

You do **not** need Ansible on your PC. It is installed inside the control-plane VM and
configures all three nodes from there.

### Linux and macOS only: allow the lab network

VirtualBox only allows host-only networks in 192.168.56.0/21 unless told otherwise:

```bash
sudo mkdir -p /etc/vbox
echo '* 192.168.155.0/24' | sudo tee -a /etc/vbox/networks.conf
```

Windows doesn't need this.

## Build the cluster

```bash
git clone <this repo> k8s-lab
cd k8s-lab
vagrant up            # 15-20 minutes the first time (downloads the box and packages)
```

When it finishes, the Ansible output ends with `kubectl get nodes` showing 3 Ready nodes,
and a file called `kubeconfig` appears in the repo folder. Point kubectl at it:

```bash
export KUBECONFIG=$PWD/kubeconfig          # Git Bash / Linux / macOS
$env:KUBECONFIG = "$PWD\kubeconfig"        # PowerShell
kubectl get nodes
```

No kubectl on your PC? Run `vagrant ssh control-plane`, where kubectl is already set up.

## Start the lab

```bash
cd practice
./lab.sh setup        # installs storage + metrics-server, deploys the voting app
./lab.sh verify       # end-to-end check
```

Then open http://192.168.155.11:31000 and read [practice/README.md](practice/README.md).

## Day-to-day

| Command | What it does |
|---|---|
| `./cluster.sh stop` | Clean shutdown: drain the workers, power them off, then the control-plane. |
| `./cluster.sh start` | Boot the VMs, uncordon the workers, wait until the apps are up. |
| `vagrant provision` | Re-run Ansible. Safe: every step checks first, so a healthy cluster is left alone. |
| `vagrant ssh worker2` | Shell on a node. |
| `vagrant destroy -f && vagrant up` | Start over from nothing. |

## How it's built (worth reading)

- `Vagrantfile`: the VMs and the order they boot in. The control-plane is defined last, so
  both workers are up when it runs Ansible. It also generates an SSH key in `.vagrant/` that
  lets the control-plane's Ansible log in to the workers.
- `ansible/site.yml`: the four steps: prepare all nodes, `kubeadm init` + Calico, join the
  workers, check the result.
- `ansible/group_vars/all.yml`: all versions and network ranges, in one place.
- `ansible/roles/common`: OS prep (swap, kernel modules, sysctl, SELinux, containerd, kubelet).
  Each task has a comment explaining *why* Kubernetes needs it.

Every task is idempotent: it checks the current state and only changes what's different.
For example, `kubeadm init` only runs if `/etc/kubernetes/admin.conf` doesn't exist yet.

### Stopping and starting

`cluster.sh` is a small wrapper around two playbooks, `ansible/cluster-stop.yml` and
`ansible/cluster-start.yml`. On Windows, run it in Git Bash. Your data on volumes is kept.

- Use the pair together: after a `stop`, the workers stay cordoned until `./cluster.sh start`.
- `stop` refuses to run if a node isn't Ready (for example during scenario 08). Fix the node
  or run `./lab.sh reset` first.
- `stop` also refuses if you left a bare pod running (one made with `kubectl run`), because
  nothing would recreate it. Delete it and try again.
- `start` uncordons every worker, including any that you cordoned yourself.
- In a hurry, `vagrant halt` and `vagrant up` also work, just without the drain.

## Troubleshooting

- **"The IP address configured for the host-only network is not within the allowed ranges"**:
  you skipped the `networks.conf` step (Linux/macOS).
- **VMs won't start, "VT-x is not available"**: enable virtualization in the BIOS. On Windows,
  Hyper-V or WSL2 can also get in the way; VirtualBox 7 usually copes, but if it doesn't,
  look up "VirtualBox Hyper-V conflict".
- **Ansible fails half-way** (usually a download timeout): run `vagrant provision` again. It
  continues where it stopped.
- **lab.sh says "command not found" or `$'\r'` errors on Windows**: use Git Bash, and clone
  with Git (the repo forces Unix line endings via `.gitattributes`).
