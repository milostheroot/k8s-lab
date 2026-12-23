# 3-node Kubernetes lab on Rocky Linux 9 (VirtualBox), configured by Ansible.
#
#   vagrant up        create the VMs and build the cluster (~15-20 min the first time)
#   vagrant provision re-run Ansible (safe: every step checks before it changes anything)
#   vagrant destroy   delete the VMs
#
# Each VM gets two network cards:
#   NIC 1 - NAT        (added by Vagrant automatically; internet access + vagrant ssh)
#   NIC 2 - Host-Only  (the "private_network" line; nodes talk to each other here)
#
# How Ansible runs: it is installed INSIDE the control-plane VM ("ansible_local") and
# configures all three nodes from there over SSH. So the laptop only needs VirtualBox
# and Vagrant, and this works the same on Windows, macOS and Linux.

require "openssl"
require "base64"

ENV["VAGRANT_DEFAULT_PROVIDER"] = "virtualbox"
ROOT = File.dirname(File.expand_path(__FILE__))

# The control-plane is defined LAST on purpose: Vagrant boots machines in order, so by
# the time the control-plane runs Ansible, both workers are up and reachable.
NODES = [
  { name: "worker",        ip: "192.168.155.11", cpus: 2, memory: 2048 },
  { name: "worker2",       ip: "192.168.155.12", cpus: 2, memory: 2048 },
  { name: "control-plane", ip: "192.168.155.10", cpus: 2, memory: 4096 },
]

# --- Lab SSH key ---------------------------------------------------------------
# Ansible on the control-plane needs an SSH key that every node trusts. We create one
# with Ruby (bundled with Vagrant, so no ssh-keygen needed on Windows) and keep it in
# .vagrant/, which is git-ignored. It only works on the private host-only network.
KEY_FILE = File.join(ROOT, ".vagrant", "lab_ssh_key")
unless File.exist?(KEY_FILE)
  Dir.mkdir(File.dirname(KEY_FILE)) unless Dir.exist?(File.dirname(KEY_FILE))
  rsa   = OpenSSL::PKey::RSA.generate(3072)
  str   = ->(s) { [s.bytesize].pack("N") + s }
  mpint = ->(bn) { b = bn.to_s(2); b = "\x00".b + b if b.getbyte(0) >= 0x80; str.(b) }
  pub   = "ssh-rsa " + Base64.strict_encode64(str.("ssh-rsa") + mpint.(rsa.e) + mpint.(rsa.n)) + " k8s-lab"
  File.binwrite(KEY_FILE, rsa.to_pem)
  File.chmod(0600, KEY_FILE)        # owner-only (no effect on Windows, harmless)
  File.binwrite(KEY_FILE + ".pub", pub + "\n")
end
LAB_PRIVATE_KEY = File.binread(KEY_FILE)
LAB_PUBLIC_KEY  = File.binread(KEY_FILE + ".pub").strip

Vagrant.configure("2") do |config|
  config.vm.box = "bento/rockylinux-9"

  # Not needed for this lab, and avoids Guest Additions version mismatches
  config.vm.synced_folder ".", "/vagrant", disabled: true

  # Every node trusts the lab key (so the control-plane's Ansible can log in)
  config.vm.provision "shell", name: "trust-lab-key", inline: <<~SH
    install -d -m 700 -o vagrant -g vagrant /home/vagrant/.ssh
    touch /home/vagrant/.ssh/authorized_keys
    grep -qxF '#{LAB_PUBLIC_KEY}' /home/vagrant/.ssh/authorized_keys \
      || echo '#{LAB_PUBLIC_KEY}' >> /home/vagrant/.ssh/authorized_keys
    chown vagrant:vagrant /home/vagrant/.ssh/authorized_keys
    chmod 600 /home/vagrant/.ssh/authorized_keys
  SH

  NODES.each do |node|
    config.vm.define node[:name] do |n|
      n.vm.hostname = node[:name]
      n.vm.network "private_network", ip: node[:ip]

      n.vm.provider "virtualbox" do |vb|
        vb.name   = "k8s-#{node[:name]}"
        vb.cpus   = node[:cpus]
        vb.memory = node[:memory]
      end

      next unless node[:name] == "control-plane"

      # Give the control-plane the private half of the lab key, and install Ansible
      n.vm.provision "shell", name: "ansible-controller", inline: <<~SH
        cat > /home/vagrant/.ssh/lab_key <<'KEY'
        #{LAB_PRIVATE_KEY.strip}
        KEY
        chown vagrant:vagrant /home/vagrant/.ssh/lab_key
        chmod 600 /home/vagrant/.ssh/lab_key
        rpm -q ansible-core >/dev/null || dnf install -y -q ansible-core
        # Remove the old copy first: Vagrant's file upload would nest a second
        # ansible/ folder inside an existing one.
        rm -rf /home/vagrant/ansible
      SH

      # Copy the playbook into the VM (no shared folder needed, so it works on Windows too)
      n.vm.provision "file", source: File.join(ROOT, "ansible"), destination: "/home/vagrant/ansible"

      # Run Ansible from the control-plane against ALL nodes
      n.vm.provision "ansible_local" do |ansible|
        ansible.provisioning_path  = "/home/vagrant/ansible"
        ansible.playbook           = "site.yml"
        ansible.inventory_path     = "inventory.ini"
        ansible.config_file        = "ansible.cfg"
        ansible.limit              = "all"
        ansible.install            = false   # installed by the shell step above
        ansible.compatibility_mode = "2.0"
      end

      # After up/provision: save the cluster's admin kubeconfig next to this file, so
      # kubectl on the laptop works with: export KUBECONFIG=$PWD/kubeconfig
      n.trigger.after [:up, :provision] do |t|
        t.name = "Save kubeconfig"
        t.ruby do |env, machine|
          out = +""
          machine.communicate.sudo("cat /etc/kubernetes/admin.conf", error_check: false) do |type, data|
            out << data if type == :stdout
          end
          if out.include?("apiVersion")
            File.binwrite(File.join(ROOT, "kubeconfig"), out)
            env.ui.info("kubeconfig written to #{File.join(ROOT, 'kubeconfig')}")
          end
        end
      end
    end
  end
end
