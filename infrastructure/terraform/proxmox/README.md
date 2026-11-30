# Terraform – Proxmox (pve01)

Crea i gestiona el contenidor LXC `dhcp01` (Kea DHCPv4) a `pve01` amb el proveïdor
`bpg/proxmox` (sèrie `0.112.x`). Versió de Terraform utilitzada: **1.17.2** (cal >= 1.6).

| Fitxer | Contingut | Git |
| --- | --- | --- |
| `main.tf` | Proveïdor, recurs `proxmox_virtual_environment_container.dhcp01` i sortida | sí |
| `variables.tf` | Endpoint, node, token, claus SSH, plantilla i paràmetres de `dhcp01` | sí |
| `.terraform.lock.hcl` | Versions i sumes del proveïdor | sí |
| `.terraform/` | Proveïdors descarregats | no |
| `terraform.tfstate*` | Estat local (pot contenir dades sensibles) | no |
| `terraform.local.tfvars` | Token API (permisos `600`) | no |

## Paràmetres de dhcp01 (variable `dhcp01`)

| Paràmetre | Valor |
| --- | --- |
| VM ID | `201` |
| Hostname | `dhcp01` |
| Adreça / passarel·la | `10.17.0.136/26` / `10.17.0.129` |
| DNS provisional | `8.8.8.8` |
| Bridge | `vmbr0` (xarxa privada) |
| Plantilla | `local:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst` |
| Recursos | 1 core, 512 MB RAM, 6 GB a `local-lvm` |
| Tipus | sense privilegis, `nesting=1` (necessari per a systemd de Debian 13), arrencada automàtica |
| Claus SSH | `configs/ssh/vcorp_auditor.pub` i `configs/ssh/vcorp_sysadmin.pub` (usuari `root`) |

## Accés a Proxmox

Cal el túnel WireGuard actiu (`sudo wg-quick up vcorp`) per arribar a `https://10.17.0.133:8006/`.

A pve01 (shell del node), usuari de servei i token amb privilegis mínims:

```bash
pveum role add TerraformLXC -privs "Sys.Audit Datastore.Audit Datastore.AllocateSpace Datastore.AllocateTemplate VM.Audit VM.Allocate VM.Config.CPU VM.Config.Memory VM.Config.Disk VM.Config.Network VM.Config.Options VM.PowerMgmt SDN.Use"
pveum user add terraform@pve
pveum aclmod / -user terraform@pve -role TerraformLXC
pveum user token add terraform@pve tf --privsep 0   # anoteu el secret: només es mostra un cop
```

Plantilla Debian 13:

```bash
pveam update
pveam available --section system | grep debian-13
pveam download local debian-13-standard_13.6-1_amd64.tar.zst
```

Al node de control, el token va en un fitxer local ignorat per Git:

```bash
cat > terraform.local.tfvars <<'EOF'
proxmox_api_token = "terraform@pve!tf=SECRET"
EOF
chmod 600 terraform.local.tfvars
```

(Alternativa: `export TF_VAR_proxmox_api_token='terraform@pve!tf=SECRET'`.)

## Cicle de treball

```bash
cd infrastructure/terraform/proxmox
terraform init
terraform fmt -recursive
terraform validate
terraform plan  -var-file=terraform.local.tfvars
terraform apply -var-file=terraform.local.tfvars
```

`make deploy_dhcp` (a l'arrel) executa `init` + `apply` i després el playbook Ansible
`configure_dhcp_dns.yml` (Kea a dhcp01 i relays a mikrotik0..3).

## Verificació

```bash
ssh root@pve01 pct status 201          # status: running
ssh -i ~/.ssh/vcorp_sysadmin root@10.17.0.136 hostname   # dhcp01
terraform plan -var-file=terraform.local.tfvars          # No changes.
```

No executeu `terraform destroy` sense revisar-ne el pla.
