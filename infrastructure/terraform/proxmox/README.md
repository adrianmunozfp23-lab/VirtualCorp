# Terraform – Proxmox (pve01)

Crea i gestiona els contenidors LXC `dhcp01` (Kea DHCPv4) i `dns01` (BIND9) a `pve01` amb
el proveïdor `bpg/proxmox` (sèrie `0.112.x`), i genera l'inventari Ansible dels serveis
amb `hashicorp/local` (sèrie `2.5.x`). Versió de Terraform utilitzada: **1.17.2** (cal >= 1.6).

| Fitxer | Contingut | Git |
| --- | --- | --- |
| `main.tf` | Proveïdors, contenidors `dhcp01` i `dns01`, `locals` i `local_file` de l'inventari, sortides | sí |
| `variables.tf` | Endpoint, node, token, claus SSH, plantilla, paràmetres de `dhcp01` i `dns01` | sí |
| `../../../automation/ansible/inventories/proxmox_lxc.yml` | Inventari generat per Terraform (artefacte local) | no |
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

## Paràmetres de dns01 (variable `dns01`)

| Paràmetre | Valor |
| --- | --- |
| VM ID | `202` |
| Hostname | `dns01` |
| IPv4 | `dhcp` (sense adreça ni passarel·la estàtiques) |
| MAC | `02:00:00:00:00:89` (fixa) → Kea li lliura la reserva `10.17.0.137` |
| DNS provisional | `8.8.8.8` (Proxmox l'escriu en crear el CT; el client DHCP el substitueix) |
| Bridge, plantilla, recursos | Igual que `dhcp01`: `vmbr0`, Debian 13, 1 core, 512 MB, 6 GB, sense privilegis, `nesting=1`, arrencada automàtica |

**MAC fixa.** 137 en decimal = 8·16 + 9 = `0x89`, per això el darrer octet és `89`.
El primer octet `02` = `0000 0010`: el bit I/G (bit 0) a 0 indica *unicast* i el bit U/L
(bit 1) a 1 indica adreça **administrada localment**, que mai assigna cap fabricant.
Abans de crear-la es va comprovar que no la feia servir cap equip: les NIC de VirtualBox
són `08:00:27:…`, el veth de `dhcp01` és `BC:24:11:…` (prefix de Proxmox) i
`ip -br link` / `/proc/net/arp` a pve01 no la mostraven.

## Inventari Ansible generat (`local_file.ansible_inventory`)

`local.ansible_inventory` es serialitza amb `yamlencode` a
`automation/ansible/inventories/proxmox_lxc.yml` (permisos `0644`, ignorat per Git, no s'edita
a mà). Grups: `proxmox_lxc` → `terraform_services` (tots els serveis), `kea_dhcp` (`dhcp01`)
i `bind_dns` (`dns01`). Per a cada servei: `hostname`, `vcorp_mac_address` (llegida de
`network_interface[0].mac_address` del recurs), `vcorp_network` i `vcorp_vmid`. Només `dhcp01`,
que té adreça estàtica a Terraform, porta `vcorp_ipv4_cidr` i `ansible_host`. La IP de `dns01`
no és a Terraform: és a `terraform_service_ip_assignments`
(`automation/ansible/inventories/group_vars/terraform_services.yml`). Com que el contingut
referencia les MAC dels recursos, Terraform reescriu el fitxer si en canvia alguna.

```bash
cd automation/ansible
ansible-inventory --graph
ansible-inventory --host dns01
```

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

`make deploy_dns` executa `init`, `plan -out` i `apply` del pla desat, i després el mateix
playbook, que ara també configura BIND9 a `dns01`.

En afegir `dns01`, el pla va ser `2 to add, 0 to change, 0 to destroy` (`dns01` i
`local_file.ansible_inventory`): `dhcp01` no es modifica ni es recrea.

## Verificació

```bash
ssh root@pve01 pct status 201          # status: running
ssh root@pve01 pct status 202          # status: running (dns01)
ssh -i ~/.ssh/vcorp_sysadmin root@10.17.0.136 hostname   # dhcp01
terraform plan -var-file=terraform.local.tfvars          # No changes.
```

No executeu `terraform destroy` sense revisar-ne el pla.
