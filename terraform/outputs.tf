output "vm_name" {
  value = libvirt_domain.vm.name
}

output "internal_ip" {
  value = var.internal_ip
}

output "ssh_username" {
  value = var.ssh_username
}

output "vm_id" {
  value = libvirt_domain.vm.id
  description = "Domain ID for querying IP via virsh or libvirt commands"
}
