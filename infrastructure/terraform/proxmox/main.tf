terraform {
  required_version = ">= 1.6"

  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.112.0"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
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

# Contenidor LXC del servidor BIND9. L'adreça la lliura Kea per reserva (MAC fixa).
resource "proxmox_virtual_environment_container" "dns01" {
  node_name     = var.proxmox_node
  vm_id         = var.dns01.vm_id
  description   = "BIND9 DNS - gestionat per Terraform (IPv4 per reserva DHCP)"
  unprivileged  = true
  start_on_boot = true
  started       = true

  features {
    nesting = true
  }

  operating_system {
    template_file_id = var.lxc_template
    type             = "debian"
  }

  cpu {
    cores = var.dns01.cores
  }

  memory {
    dedicated = var.dns01.memory
    swap      = 0
  }

  disk {
    datastore_id = var.dns01.datastore
    size         = var.dns01.disk_gb
  }

  network_interface {
    name        = "eth0"
    bridge      = var.dns01.bridge
    mac_address = var.dns01.mac
  }

  initialization {
    hostname = var.dns01.hostname

    ip_config {
      ipv4 {
        address = "dhcp"
      }
    }

    # Resolvedor provisional per instal·lar paquets abans que BIND9 funcioni
    dns {
      servers = [var.dns01.dns]
    }

    user_account {
      keys = [for f in var.ssh_public_keys : trimspace(file(f))]
    }
  }
}

# Inventari Ansible dels serveis gestionats per Terraform.
# Les MAC surten dels recursos; IP i ansible_host només si Terraform fixa l'adreça.
locals {
  terraform_services = {
    dhcp01 = {
      hostname          = var.dhcp01.hostname
      vcorp_vmid        = var.dhcp01.vm_id
      vcorp_mac_address = upper(proxmox_virtual_environment_container.dhcp01.network_interface[0].mac_address)
      vcorp_network     = "privada"
      vcorp_ipv4_cidr   = var.dhcp01.address
      ansible_host      = split("/", var.dhcp01.address)[0]
    }
    dns01 = {
      hostname          = var.dns01.hostname
      vcorp_vmid        = var.dns01.vm_id
      vcorp_mac_address = upper(proxmox_virtual_environment_container.dns01.network_interface[0].mac_address)
      vcorp_network     = "privada"
    }
  }

  ansible_inventory = {
    all = {
      children = {
        proxmox_lxc = {
          children = {
            terraform_services = { hosts = local.terraform_services }
            kea_dhcp           = { hosts = { (var.dhcp01.hostname) = {} } }
            bind_dns           = { hosts = { (var.dns01.hostname) = {} } }
          }
        }
      }
    }
  }
}

resource "local_file" "ansible_inventory" {
  filename        = "${path.module}/${var.ansible_inventory_path}"
  content         = yamlencode(local.ansible_inventory)
  file_permission = "0644"

  depends_on = [
    proxmox_virtual_environment_container.dhcp01,
    proxmox_virtual_environment_container.dns01,
  ]
}

output "dhcp01_address" {
  value = var.dhcp01.address
}

output "dns01_mac_address" {
  value = proxmox_virtual_environment_container.dns01.network_interface[0].mac_address
}
