output "external_ip" {
  value       = try(libvirt_domain.vm.network_interface[0].addresses[0], "Waiting for DHCP lease...")
  description = "The external IP address of the VM."
}

output "internal_ip" {
  value       = var.internal_ip
  description = "The internal IP address of the VM."
}

output "ssh_username" {
  value       = var.ssh_username
  description = "The SSH username for the VM."
}

output "vm_name" {
  value       = libvirt_domain.vm.name
  description = "The name of the VM."
}

output "vm_id" {
  value       = libvirt_domain.vm.id
  description = "The ID of the VM."
}
