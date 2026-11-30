terraform {
  required_version = ">= 1.6"

  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.112.0"
    }
  }
}

provider "proxmox" {
  endpoint  = var.proxmox_endpoint
  api_token = var.proxmox_api_token
  insecure  = var.proxmox_insecure
}

# Contenidor LXC del servidor Kea DHCP
resource "proxmox_virtual_environment_container" "dhcp01" {
  node_name     = var.proxmox_node
  vm_id         = var.dhcp01.vm_id
  description   = "Kea DHCPv4 - gestionat per Terraform"
  unprivileged  = true
  start_on_boot = true
  started       = true

  # Debian 13 amb systemd necessita nesting en un contenidor sense privilegis
  features {
    nesting = true
  }

  operating_system {
    template_file_id = var.lxc_template
    type             = "debian"
  }

  cpu {
    cores = var.dhcp01.cores
  }

  memory {
    dedicated = var.dhcp01.memory
    swap      = 0
  }

  disk {
    datastore_id = var.dhcp01.datastore
    size         = var.dhcp01.disk_gb
  }

  network_interface {
    name   = "eth0"
    bridge = var.dhcp01.bridge
  }

  initialization {
    hostname = var.dhcp01.hostname

    ip_config {
      ipv4 {
        address = var.dhcp01.address
        gateway = var.dhcp01.gateway
      }
    }

    dns {
      servers = [var.dhcp01.dns]
    }

    user_account {
      keys = [for f in var.ssh_public_keys : trimspace(file(f))]
    }
  }
}

output "dhcp01_address" {
  value = var.dhcp01.address
}
