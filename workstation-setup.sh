#!/bin/bash
# Workstation-specific setup for this machine
# Run this once on your workstation before using make

set -e

echo "=== Workstation-specific setup ==="

# 1. Configure libvirt security driver (required for Terraform-created volumes)
if ! sudo grep -q '^security_driver = "none"' /etc/libvirt/qemu.conf 2>/dev/null; then
    echo "Configuring libvirt security driver..."
    echo 'security_driver = "none"' | sudo tee -a /etc/libvirt/qemu.conf
    sudo systemctl restart libvirtd
    echo "Waiting for libvirtd to be ready..."
    sleep 3
    echo "✓ Security driver configured"
else
    echo "✓ Security driver already configured"
fi

# 2. Add user to libvirt group (if not already)
if ! groups | grep -q libvirt; then
    echo "Adding user to libvirt group..."
    sudo usermod -aG libvirt $USER
    echo "⚠ You need to log out and back in for group membership to take effect"
else
    echo "✓ User already in libvirt group"
fi

echo ""
echo "=== Setup complete ==="
echo "You can now run: make test"
