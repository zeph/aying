provider "libvirt" {
  uri = "qemu:///system"
}

resource "libvirt_pool" "pool" {
  name = "stakingfacilities"
  type = "dir"
  target = {
    path = "/var/lib/libvirt/images/stakingfacilities"
  }
}

resource "libvirt_volume" "ubuntu" {
  name = "${var.vm_name}.qcow2"
  pool = libvirt_pool.pool.name

  target = {
    format = {
      type = "qcow2"
    }
  }

  create = {
    content = {
      url = var.ubuntu_image_url
    }
  }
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
  name = "${var.vm_name}-cloudinit"
  user_data = data.template_file.user_data.rendered
  meta_data = yamlencode({
    instance-id    = var.vm_name
    local-hostname = var.vm_name
  })
  network_config = data.template_file.network_config.rendered
}

resource "libvirt_volume" "cloudinit_vol" {
  name = "${var.vm_name}-cloudinit.iso"
  pool = libvirt_pool.pool.name
  target = {
    format = {
      type = "raw"
    }
  }
  create = {
    content = {
      url = libvirt_cloudinit_disk.cloudinit.path
    }
  }
}

resource "libvirt_domain" "vm" {
  name   = var.vm_name
  memory = 2048
  vcpu   = 2
  type   = "kvm"

  os = {
    type      = "hvm"
    type_arch = "x86_64"
    boot_devices = [
      {
        dev = "hd"
      }
    ]
  }

  devices = {
    disks = [
      {
        source = {
          volume = {
            pool   = libvirt_pool.pool.name
            volume = libvirt_volume.ubuntu.name
          }
        }
        target = {
          dev = "vda"
          bus = "virtio"
        }
      },
      {
        source = {
          volume = {
            pool   = libvirt_pool.pool.name
            volume = libvirt_volume.cloudinit_vol.name
          }
        }
        target = {
          dev = "vdb"
          bus = "virtio"
        }
      }
    ]

    interfaces = [
      {
        mac = {
          address = local.external_mac
        }
        model = {
          type = "virtio"
        }
        source = {
          network = {
            network = var.external_network_name
          }
        }
        wait_for_ip = {
          timeout = 300
        }
      },
      {
        mac = {
          address = local.internal_mac
        }
        model = {
          type = "virtio"
        }
        source = {
          bridge = {
            bridge = var.internal_bridge_name
          }
        }
      }
    ]

    consoles = [
      {
        target = {
          type = "serial"
          port = 0
        }
      }
    ]

    graphics = [
      {
        spice = {
          listen_type = "none"
        }
      }
    ]
  }
}
