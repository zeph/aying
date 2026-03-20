# Ubuntu VM deployment + automated hardening (Terraform + Ansible)

## Overview
This repository provisions an Ubuntu Server VM with Terraform (libvirt/KVM) and hardens/configures it with Ansible.

**Note:** This implementation uses Terraform libvirt provider v0.7.6 (legacy version) instead of the latest v0.9.x due to a bug in v0.9.x where VMs start in paused state despite `running = true`. v0.7.6 is stable and works correctly.

### What gets created/configured
- Terraform provisions an Ubuntu VM with:
  - 2 NICs
    - External: attached to libvirt `default` NAT network
    - Internal: attached to a host bridge expected to carry **VLAN 150** traffic
  - Static addressing on the internal NIC: `10.200.16.101/29`
  - 10GB disk with automatic partition expansion
- Ansible configures:
  - OpenSSH bound to the external IP only
  - Nginx bound to the external IP only
  - A simple TCP service on `9000/tcp` bound to the internal IP only
  - Security hardening:
    - **UFW firewall**: Default deny incoming, allow SSH/HTTP on external IP only, allow port 9000 only from 10.200.16.100
    - **SSH hardening**: Password authentication disabled, root login disabled, key-based auth only
    - **fail2ban**: Automatic IP banning after failed login attempts
    - **Unattended upgrades**: Automatic security updates enabled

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
- SSH public key at `~/.ssh/id_rsa.pub` (or set `SSH_KEY_PATH` environment variable)

**Note:** If you encounter permission errors with disk images, you may need to disable the security driver:
```bash
echo 'security_driver = "none"' | sudo tee -a /etc/libvirt/qemu.conf
sudo systemctl restart libvirtd
```

**Storage location:** By default, VM images are stored in `/var/lib/libvirt/images`. To use a different location (e.g., `/opt/libvirt/images` if you have more space there), create `terraform/terraform.tfvars`:
```hcl
storage_pool_path = "/opt/libvirt/images"
```

## How to run

### Quick start (using Makefile)
```bash
# Full deployment and configuration
make test

# Or step by step:
make cache      # Download and cache Ubuntu cloud image (optional, speeds up subsequent runs)
make setup      # Set up libvirt environment
make apply      # Deploy VM with Terraform
make configure  # Configure VM with Ansible

# Clean up existing VM before redeploying
make clean

# View VM console during boot
make console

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
terraform -chdir=terraform apply -var "ssh_public_key=$(cat ~/.ssh/id_rsa.pub)"
```
Terraform prints outputs including:
- `vm_name` (used to query the VM)
- `internal_ip`
- `external_ip` (dynamically assigned via DHCP)

#### 3) Ansible: configure + harden
```bash
ansible-galaxy collection install -r ansible/requirements.yml
ansible-playbook -i ansible/inventory/terraform.yml ansible/site.yml
```

## Design intentions
- **Defense in depth**: Security is enforced at multiple layers:
  - Network layer: Services bind to specific IPs (SSH/Nginx on external, port 9000 on internal)
  - Firewall layer: UFW restricts access by IP and port
  - Access layer: SSH hardened with key-only authentication, fail2ban active
  - Maintenance layer: Automatic security updates via unattended-upgrades
- **Network segmentation**: External and internal networks are completely isolated. The internal VLAN 150 requirement is satisfied by attaching the VM's internal NIC to a host bridge (`br-vlan150`) that carries VLAN 150 tagged traffic.

## Clean up
```bash
make clean
# or manually:
terraform -chdir=terraform destroy -var "ssh_public_key=$(cat ~/.ssh/id_rsa.pub)"
```
