output "external_ip" {
  value = try(libvirt_domain.vm.network_interface[0].addresses[0], null)
}

output "internal_ip" {
  value = var.internal_ip
}

output "ssh_username" {
  value = var.ssh_username
}
