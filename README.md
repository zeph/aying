# Ubuntu VM deployment + automated hardening (Terraform + Ansible)

## Overview
This repository provisions an Ubuntu Server VM with Terraform (libvirt/KVM) and hardens/configures it with Ansible.

### What gets created/configured
- Terraform provisions an Ubuntu VM with:
  - 2 NICs
    - External: attached to libvirt `default` NAT network
    - Internal: attached to a host bridge expected to carry **VLAN 150** traffic
  - Static addressing on the internal NIC: `10.200.16.101/29`
- Ansible configures:
  - OpenSSH bound to the external IP only
  - Nginx bound to the external IP only
  - A simple TCP service on `9000/tcp` bound to the internal IP only
  - Baseline hardening: UFW, fail2ban, unattended upgrades, SSH hardening

## Network assumptions (important)
- The device `10.200.16.100/29` is on the internal L2 segment.
- The internal network requires **802.1Q VLAN tagging with VLAN ID 150**.
- On your KVM host, create a Linux bridge that carries VLAN 150 (example name used by this repo: `br-vlan150`).

You can implement this in different ways depending on your lab. One straightforward approach:
1. Ensure you have a physical NIC connected to the VLAN150 trunk (example: `enp3s0`).
2. Create a VLAN subinterface.
3. Add it to a bridge `br-vlan150`.

(Exact commands vary by distro/network manager; keep this persistent using NetworkManager or systemd-networkd.)

## Prerequisites
- KVM/libvirt installed and running
- Terraform
- Ansible
- User in `libvirt` group (run: `sudo usermod -aG libvirt $USER` and reboot)
- A working libvirt `default` network (NAT) OR adjust `terraform/variables.tf`
- A host bridge named `br-vlan150` that carries VLAN 150

**Note:** If you encounter permission errors with disk images, you may need to disable the security driver:
```bash
echo 'security_driver = "none"' | sudo tee -a /etc/libvirt/qemu.conf
sudo systemctl restart libvirtd
```

## How to run

### Quick start (using Makefile)
```bash
# Full deployment from clean state
make

# Or step by step:
make cache      # Download and cache Ubuntu cloud image (optional, speeds up subsequent runs)
make clean      # Clean up any existing resources
make setup      # Set up libvirt environment
make apply      # Deploy VM with Terraform
make configure  # Configure VM with Ansible

# Full test (deploy + configure)
make test

# Show all available targets
make help
```

### Manual steps (if not using Makefile)

#### 1) Set up environment
Ensure the libvirt default network is running and create the test bridge:
```bash
sudo virsh net-start default
sudo virsh net-autostart default
sudo ip link add br-vlan150 type bridge
sudo ip link set br-vlan150 up
```

#### 2) Terraform: provision the VM
```bash
terraform -chdir=terraform init
terraform -chdir=terraform apply -var "ssh_public_key=$(cat ~/.ssh/id_rsa_gitea.pub)"
```
Terraform prints outputs including:
- `vm_name` (used to query the VM)
- `internal_ip`

The external IP is obtained dynamically via `virsh domifaddr` when running Ansible (the inventory queries it automatically).

#### 3) Ansible: configure + harden
```bash
ansible-galaxy collection install -r ansible/requirements.yml
ansible-playbook -i ansible/inventory/terraform.yml ansible/site.yml
```

## Notes / intentions
- NIC separation is enforced at multiple layers:
  - Services bind to the external IP (SSH + Nginx)
  - The `9000/tcp` service binds to the internal IP only
  - UFW allows `9000/tcp` only from `10.200.16.100` to the internal IP
- The internal VLAN constraint is modeled by attaching the VM’s internal NIC to a host bridge (`br-vlan150`) that must carry VLAN 150.

## Bridging/VLAN note
Terraform attaches the VM's internal interface to a libvirt network in `bridge` mode, pointing at `br-vlan150`. This repo assumes **you already configured** `br-vlan150` on the host to carry **VLAN 150** frames to/from the device network.

## Clean up
```bash
terraform -chdir=terraform destroy
```
