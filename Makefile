# Makefile for Ubuntu VM deployment and hardening
# 
# Prerequisites:
#   - KVM/libvirt installed and running
#   - User in 'libvirt' group (run: sudo usermod -aG libvirt $USER && reboot)
#   - Terraform installed
#   - Ansible installed
#   - SSH public key at ~/.ssh/id_rsa.pub (or set SSH_KEY_PATH variable)
#
# Usage:
#   make          - Full deployment from clean state (clean + setup + apply)
#   make clean    - Remove all Terraform state and libvirt resources
#   make setup    - Set up libvirt environment (network + bridge)
#   make cache    - Download and cache Ubuntu cloud image
#   make apply    - Deploy VM with Terraform
#   make configure - Configure VM with Ansible
#   make test     - Full deployment + configuration
#   make destroy  - Destroy VM but keep environment
#   make help     - Show this help message

.PHONY: all clean setup cache apply destroy configure test help

UBUNTU_IMAGE_URL := https://cloud-images.ubuntu.com/minimal/releases/jammy/release/ubuntu-22.04-minimal-cloudimg-amd64.img
CACHE_DIR := /tmp/ubuntu-images
CACHED_IMAGE := $(CACHE_DIR)/ubuntu-22.04-minimal-cloudimg-amd64.img
SSH_KEY_PATH ?= ~/.ssh/id_rsa.pub

# Default target - full deployment
all: cache setup apply

# Show help
help:
	@echo "Ubuntu VM Deployment Makefile"
	@echo ""
	@echo "Available targets:"
	@echo "  make          - Full deployment (cache + setup + apply)"
	@echo "  make test     - Full deployment + configuration"
	@echo "  make clean    - Remove Terraform state and libvirt resources"
	@echo "  make cache    - Download and cache Ubuntu cloud image"
	@echo "  make setup    - Set up libvirt environment"
	@echo "  make apply    - Deploy VM with Terraform"
	@echo "  make configure - Configure VM with Ansible"
	@echo "  make console  - View VM console output"
	@echo "  make destroy  - Destroy VM but keep environment"
	@echo "  make help     - Show this help"

# Clean up all Terraform state and libvirt resources
clean:
	@echo "=== Cleaning up ==="
	@rm -rf terraform/.terraform terraform/.terraform.lock.hcl terraform/terraform.tfstate*
	@sudo virsh destroy stakingfacilities-ubuntu 2>/dev/null || true
	@sudo virsh undefine stakingfacilities-ubuntu 2>/dev/null || true
	@sudo virsh vol-delete --pool stakingfacilities stakingfacilities-ubuntu.qcow2 2>/dev/null || true
	@sudo virsh vol-delete --pool stakingfacilities stakingfacilities-ubuntu-cloudinit.iso 2>/dev/null || true
	@sudo virsh pool-destroy stakingfacilities 2>/dev/null || true
	@sudo virsh pool-undefine stakingfacilities 2>/dev/null || true
	@echo "Cleanup complete"

# Download and cache Ubuntu cloud image
cache:
	@echo "=== Caching Ubuntu cloud image ==="
	@mkdir -p $(CACHE_DIR)
	@if [ ! -f $(CACHED_IMAGE) ]; then \
		echo "Downloading Ubuntu cloud image..."; \
		wget -O $(CACHED_IMAGE) $(UBUNTU_IMAGE_URL); \
		echo "Image cached at $(CACHED_IMAGE)"; \
	else \
		echo "Image already cached at $(CACHED_IMAGE)"; \
	fi

# Set up libvirt environment (network and bridge)
setup:
	@echo "=== Setting up libvirt environment ==="
	@sudo virsh net-start default 2>/dev/null || echo "Default network already started"
	@sudo virsh net-autostart default 2>/dev/null || true
	@sudo ip link add br-vlan150 type bridge 2>/dev/null || echo "Bridge already exists"
	@sudo ip link set br-vlan150 up
	@echo "Environment ready"

# Deploy VM with Terraform
apply: setup
	@echo "=== Deploying VM ==="
	@terraform -chdir=terraform init
	@if [ -f $(CACHED_IMAGE) ]; then \
		echo "Using cached image: $(CACHED_IMAGE)"; \
		terraform -chdir=terraform apply \
			-var "ssh_public_key=$$(cat $(SSH_KEY_PATH))" \
			-var "ubuntu_image_url=file://$(CACHED_IMAGE)" \
			-auto-approve; \
	else \
		echo "No cached image found, downloading from URL"; \
		terraform -chdir=terraform apply \
			-var "ssh_public_key=$$(cat $(SSH_KEY_PATH))" \
			-auto-approve; \
	fi
	@echo "VM deployed successfully"

# Destroy VM but keep environment
destroy:
	@echo "=== Destroying VM ==="
	@terraform -chdir=terraform destroy -var "ssh_public_key=$$(cat $(SSH_KEY_PATH))" -auto-approve

# Configure VM with Ansible
configure:
	@echo "=== Configuring VM with Ansible ==="
	@VM_IP=$$(virsh -c qemu:///system net-dhcp-leases default | grep "52:54:00:aa:bb:01" | awk '{print $$5}' | cut -d/ -f1); \
	if [ -n "$$VM_IP" ]; then \
		echo "Waiting for SSH to be ready on $$VM_IP..."; \
		for i in $$(seq 1 60); do \
			if ssh -o StrictHostKeyChecking=no -o ConnectTimeout=2 deployer@$$VM_IP echo "SSH ready" 2>/dev/null; then \
				echo "SSH is ready"; \
				break; \
			fi; \
			echo "Attempt $$i/60: SSH not ready yet, waiting..."; \
			sleep 3; \
		done; \
		echo "Waiting for cloud-init to complete..."; \
		ssh -o StrictHostKeyChecking=no deployer@$$VM_IP 'cloud-init status --wait' || echo "Cloud-init completed with errors (non-critical)"; \
		echo "Waiting for apt to be free..."; \
		ssh -o StrictHostKeyChecking=no deployer@$$VM_IP 'while sudo fuser /var/lib/dpkg/lock-frontend >/dev/null 2>&1; do sleep 2; done' || true; \
	fi
	@ansible-galaxy collection install -r ansible/requirements.yml
	@ansible-playbook -i ansible/inventory/terraform.yml ansible/site.yml

# Full test - deploy and configure
test: cache setup apply configure
	@echo "=== Deployment and configuration complete ==="

# View VM console (press Ctrl+] to exit)
console:
	@echo "Waiting for VM to be available..."
	@for i in $$(seq 1 30); do \
		if virsh -c qemu:///system dominfo stakingfacilities-ubuntu >/dev/null 2>&1; then \
			echo "VM found, connecting to console (press Ctrl+] to exit)..."; \
			virsh -c qemu:///system console stakingfacilities-ubuntu; \
			exit 0; \
		fi; \
		echo "Attempt $$i/30: VM not found yet, waiting..."; \
		sleep 2; \
	done; \
	echo "Error: VM not found after 60 seconds"; \
	exit 1
