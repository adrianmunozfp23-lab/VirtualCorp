# Accés a l'API de Proxmox (pve01) a través del túnel WireGuard
variable "proxmox_endpoint" {
  description = "URL de l'API de Proxmox VE"
  type        = string
  default     = "https://10.17.0.133:8006/"
}

variable "proxmox_insecure" {
  description = "Acceptar el certificat autosignat de pve01"
  type        = bool
  default     = true
}

variable "proxmox_api_token" {
  description = "Token API en format usuari@realm!id=secret (no es versiona)"
  type        = string
  sensitive   = true
}

variable "proxmox_node" {
  description = "Nom del node Proxmox"
  type        = string
  default     = "pve01"
}

variable "ssh_public_keys" {
  description = "Fitxers de claus públiques d'administració (vcorp_auditor i sysadmin)"
  type        = list(string)
  default = [
    "../../../configs/ssh/vcorp_auditor.pub",
    "../../../configs/ssh/vcorp_sysadmin.pub",
  ]
}

variable "lxc_template" {
  description = "Plantilla Debian 13 descarregada al node (pveam download local ...)"
  type        = string
  default     = "local:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst"
}

# Pla d'adreçament i recursos del contenidor dhcp01
variable "dhcp01" {
  description = "Paràmetres del contenidor dhcp01"
  type = object({
    vm_id     = number
    hostname  = string
    address   = string
    gateway   = string
    dns       = string
    bridge    = string
    cores     = number
    memory    = number
    disk_gb   = number
    datastore = string
  })
  default = {
    vm_id     = 201
    hostname  = "dhcp01"
    address   = "10.17.0.136/26"
    gateway   = "10.17.0.129"
    dns       = "8.8.8.8"
    bridge    = "vmbr0"
    cores     = 1
    memory    = 512
    disk_gb   = 6
    datastore = "local-lvm"
  }
}

# Contenidor dns01: IPv4 per DHCP (reserva Kea 10.17.0.137), sense adreça estàtica
variable "dns01" {
  description = "Paràmetres del contenidor dns01"
  type = object({
    vm_id     = number
    hostname  = string
    mac       = string
    dns       = string
    bridge    = string
    cores     = number
    memory    = number
    disk_gb   = number
    datastore = string
  })
  default = {
    vm_id    = 202
    hostname = "dns01"
    # MAC local i fixa: 02 = bit U/L actiu (administrada localment), unicast; 0x89 = 137
    mac       = "02:00:00:00:00:89"
    dns       = "8.8.8.8"
    bridge    = "vmbr0"
    cores     = 1
    memory    = 512
    disk_gb   = 6
    datastore = "local-lvm"
  }
}

variable "ansible_inventory_path" {
  description = "Inventari Ansible generat per Terraform (artefacte local, ignorat per Git)"
  type        = string
  default     = "../../../automation/ansible/inventories/proxmox_lxc.yml"
}
