variable "vm_name" {
  type    = string
  default = "stakingfacilities-ubuntu"
}

variable "external_network_name" {
  type    = string
  default = "default"
}

variable "internal_bridge_name" {
  type    = string
  default = "br-vlan150"
}

variable "internal_cidr" {
  type    = string
  default = "10.200.16.96/29"
}

variable "internal_ip" {
  type    = string
  default = "10.200.16.101"
}

variable "internal_prefix" {
  type    = number
  default = 29
}

variable "ssh_username" {
  type    = string
  default = "deployer"
}

variable "ssh_public_key" {
  type = string
}

variable "ubuntu_image_url" {
  type        = string
  default     = "https://cloud-images.ubuntu.com/minimal/releases/jammy/release/ubuntu-22.04-minimal-cloudimg-amd64.img"
  description = "URL or local file path to Ubuntu cloud image"
}

variable "storage_pool_path" {
  type        = string
  default     = "/var/lib/libvirt/images"
  description = "Path for libvirt storage pool"
}
