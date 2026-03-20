provider "libvirt" {
  uri = "qemu:///system"
}

resource "libvirt_pool" "pool" {
  name = "stakingfacilities"
  type = "dir"
  path = var.storage_pool_path
}

resource "libvirt_volume" "ubuntu_base" {
  name   = "ubuntu-base.qcow2"
  pool   = libvirt_pool.pool.name
  source = var.ubuntu_image_url
  format = "qcow2"
}

resource "libvirt_volume" "ubuntu" {
  name           = "${var.vm_name}.qcow2"
  pool           = libvirt_pool.pool.name
  base_volume_id = libvirt_volume.ubuntu_base.id
  size           = 10737418240  # 10GB
}

locals {
  external_mac = "52:54:00:aa:bb:01"
  internal_mac = "52:54:00:aa:bb:02"
}

data "template_file" "user_data" {
  template = file("${path.module}/cloudinit/user-data.yaml")

  vars = {
    ssh_username   = var.ssh_username
    ssh_public_key = var.ssh_public_key
  }
}

data "template_file" "network_config" {
  template = file("${path.module}/cloudinit/network-config.yaml")

  vars = {
    external_mac    = local.external_mac
    internal_mac    = local.internal_mac
    internal_ip     = var.internal_ip
    internal_prefix = var.internal_prefix
  }
}

resource "libvirt_cloudinit_disk" "cloudinit" {
  name           = "${var.vm_name}-cloudinit.iso"
  pool           = libvirt_pool.pool.name
  user_data      = data.template_file.user_data.rendered
  network_config = data.template_file.network_config.rendered
  meta_data = yamlencode({
    instance-id    = var.vm_name
    local-hostname = var.vm_name
  })
}

resource "libvirt_domain" "vm" {
  name   = var.vm_name
  memory = "2048"
  vcpu   = 2

  cloudinit = libvirt_cloudinit_disk.cloudinit.id

  network_interface {
    network_name   = var.external_network_name
    mac            = local.external_mac
    wait_for_lease = true
  }

  network_interface {
    bridge = var.internal_bridge_name
    mac    = local.internal_mac
  }

  disk {
    volume_id = libvirt_volume.ubuntu.id
  }

  console {
    type        = "pty"
    target_type = "serial"
    target_port = "0"
  }

  graphics {
    type        = "spice"
    listen_type = "none"
  }
}
