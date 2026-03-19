terraform {
  required_version = ">= 1.5.0"

  required_providers {
    libvirt = {
      source  = "dmacvicar/libvirt"
      version = "~> 0.8"
    }
    template = {
      source  = "hashicorp/template"
      version = "~> 2.2"
    }
  }
}
