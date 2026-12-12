# VirtualCorp

VirtualCorp is a virtual networking lab for designing and deploying a branch office network. It uses MikroTik RouterOS CHR virtual machines on VirtualBox and automates their setup with shell scripts and Make.

Read the [full project statement](docs/statement.html) for the scenario, requirements, and detailed assignment.

## Getting started

### 1. Install prerequisites

Install GNU Make, VirtualBox with `VBoxManage`, `curl`, `unzip`, and the OpenSSH client. Make sure hardware virtualization is enabled on the host.

### 2. Adapt the environment

From the project root, create the local Make configuration and edit it for your machine:

```bash
cp .env.example .env
```

Update paths such as `PROJECT_ROOT`, `ARTIFACTS_DIR`, `CONFIGS_DIR`, and the SSH key directories as needed. The `.env` file uses GNU Make assignments and is ignored by Git.

### 3. Create the routers

Run `make` to display the available targets. Generate the SSH keys, then deploy the routers:

```bash
make ssh-keys
make deploy-routers
```

The deployment downloads the RouterOS CHR disk image when it is missing and creates `mikrotik0` through `mikrotik3` in VirtualBox.

### 4. Check the lab

Confirm that all four VMs appear in VirtualBox, under the `/VirtualCorp/Routers` group. Open each router's console and check that it can reach the other routers' transit addresses:

| Router | Transit address |
| --- | --- |
| `mikrotik0` | `10.17.0.225` |
| `mikrotik1` | `10.17.0.226` |
| `mikrotik2` | `10.17.0.230` |
| `mikrotik3` | `10.17.0.234` |

From each router, ping the other three addresses. For example:

```text
ping 10.17.0.226 count=4
```

Then check internet connectivity from each router:

```text
ping 1.1.1.1 count=4
```

The lab is ready when all four routers can reach one another and each can reach the internet.

## Actividad 1: routers MikroTik

Delegación 17, rango asignado `10.17.0.0/16`. Las evidencias de la validación están en `docs/evidencies/routers_validacio.txt`.

### Direccionamiento

En `infrastructure/bash/deploy_routers.sh` se sustituyeron las direcciones de ejemplo `10.1.x.x` por las de la delegación, manteniendo la estructura del diseño de red:

| Router | Interfaces | Puerta de enlace |
| --- | --- | --- |
| `mikrotik0` | `10.17.0.225/30` (tránsito con m1), `10.17.0.193/27` (DMZ), NAT de VirtualBox en ether1 | DHCP de VirtualBox |
| `mikrotik1` | `10.17.0.226/30`, `10.17.0.229/30`, `10.17.0.1/25` (planta 0) | `10.17.0.225` |
| `mikrotik2` | `10.17.0.230/30`, `10.17.0.233/30`, `10.17.1.1/24` (planta 1), `10.17.2.1/24` (planta 2) | `10.17.0.229` |
| `mikrotik3` | `10.17.0.234/30`, `10.17.3.1/25` (planta 3), `10.17.3.129/25` (dirección) | `10.17.0.233` |

Todas las redes caen dentro de `10.17.0.0/16` y no se solapan. Los routers intercambian rutas por RIP y salen a Internet por el NAT de `mikrotik0`.

### Acceso SSH

- `router_base.sh` crea los usuarios `sysadmin` (clave personal `vcorp_sysadmin.pub`) y `vcorp_auditor` (clave del profesor, `configs/ssh/vcorp_auditor.pub`), ambos en el grupo `full`, e importa cada clave pública con `/user ssh-keys import`.
- `mikrotik0` es accesible desde el anfitrión por `127.0.0.1:2200` (reenvío NAT de VirtualBox). Los otros tres routers solo tienen interfaces en redes internas.

### Problemas encontrados y solución

1. **La clave del profesor se sobrescribía.** `make ssh-keys` (`create_ssh_keys.sh`) generaba un par `vcorp_auditor` propio y reemplazaba `configs/ssh/vcorp_auditor.pub`, así que en los routers se instalaba una clave que no era la del profesor. Se restauró el fichero original desde `upstream/main`, se quitó la generación de esa clave del script y se volvieron a desplegar los routers. Se comprobó que la huella instalada (`SHA256:l4PBUaqvAae9BinLB1rAZ4xd+dEG+9AQNton9AzfICg`) coincide con la del fichero.
2. **Tabla de direcciones del README.** El apartado *Check the lab* tenía las direcciones de ejemplo `10.1.0.x`; se corrigieron a `10.17.0.x`.
3. **Resolución de nombres.** Solo `mikrotik0` resuelve nombres, porque recibe el DNS de VirtualBox (`10.0.2.3`) por DHCP. `mikrotik1` a `mikrotik3` no tienen servidor DNS configurado, pero salen a Internet por IP (ping a `1.1.1.1` correcto). El enunciado pide la prueba con nombre de dominio solo "si la configuración DNS lo permite", así que no se ha cambiado.

## Activitat 3: Ansible i VPN WireGuard

Tot el codi és a `automation/ansible/` (executeu les ordres des d'aquest directori). Cal `ansible`, `wireguard-tools` i les col·leccions `ansible.netcommon` i `community.routeros`.

```bash
ansible-playbook playbooks/start_routers.yml      # inicia mikrotik0..3 (idempotent)
ansible-playbook playbooks/stop_routers.yml       # atura els routers de manera ordenada
ansible-playbook playbooks/configure_wireguard.yml  # servidor WireGuard + fitxer del client
```

### Adreçament i variables (`inventories/group_vars/all.yml`)

| Variable | Valor |
| --- | --- |
| Túnel (`wg_tunnel_prefix`) | `10.17.10.0/24` |
| Servidor (`wg_server_address`) | `10.17.10.1/24` a `wg-vcorp` (mikrotik0) |
| Client `client1` | `10.17.10.2` |
| Port UDP (`wg_listen_port`) | `51820` |
| AllowedIPs del client | `10.17.0.0/22` (xarxes VirtualCorp) + `10.17.10.0/24` (túnel); túnel dividit, sense `0.0.0.0/0` |
| Endpoint (`wg_endpoint_host`) | `127.0.0.1` a la documentació (valor fictici; el real no es publica) |

Les claus i el fitxer del client es desen amb permisos restrictius a `artifacts/vpn/` (ignorat per Git); les tasques que les manegen porten `no_log: true`.

### Reenviament UDP de VirtualBox

Una regla NAT de la VM mikrotik0 (`wg-vcorp,udp,127.0.0.1,51820,,51820`) porta el port UDP 51820 del node de control al port 51820 de mikrotik0. Es crea amb `VBoxManage` en una tasca local, només si no existeix. L'adreça d'escolta `127.0.0.1` només permet clients al mateix ordinador.

### Regles de tallafoc afegides a mikrotik0

1. `input`: accept UDP 51820 (abans de qualsevol regla que descarti).
2. `forward`: accept `in-interface=wg-vcorp` cap a `10.17.0.0/22`.
3. `forward`: drop de la resta del trànsit que entra per `wg-vcorp`.

Sense NAT entre el túnel i les xarxes internes: els altres routers coneixen la ruta de retorn cap a `10.17.10.0/24` via RIP (mikrotik0 la redistribueix des de la interfície connectada).

### Proves realitzades

Evidències a `docs/evidencies/ansible_start_stop.txt` i `docs/evidencies/vpn_validacio.txt`: segona execució dels playbooks sense canvis, handshake del peer, ping al túnel i a cada xarxa autoritzada, SSH a `10.17.10.1` pel túnel, Internet directe (túnel dividit), desactivar/reactivar el túnel i persistència després de reiniciar mikrotik0.

## Activitat DNS: BIND9 a dns01

Desplegament complet: `make deploy_dns` (Terraform crea `dns01` i l'inventari; Ansible
actualitza les reserves Kea i configura BIND9). Detalls de Terraform a
`infrastructure/terraform/proxmox/README.md`.

### Flux i fitxers

| Element | Fitxer |
| --- | --- |
| Contenidor `dns01` (CT 202, IPv4 per DHCP, MAC `02:00:00:00:00:89`) | `infrastructure/terraform/proxmox/main.tf` |
| Inventari generat (grups `proxmox_lxc`, `terraform_services`, `kea_dhcp`, `bind_dns`) | `automation/ansible/inventories/proxmox_lxc.yml` (no versionat) |
| IP desitjada dels serveis DHCP (`dns01` → `10.17.0.137`) | `automation/ansible/inventories/group_vars/terraform_services.yml` |
| Pla d'adreçament i reserves Kea | `automation/ansible/inventories/group_vars/kea_dhcp.yml` |
| Dades DNS (zones i registres) | `automation/ansible/inventories/group_vars/bind_dns.yml` |
| Rol BIND9 | `automation/ansible/roles/bind_dns/` |
| Playbook | `automation/ansible/playbooks/configure_dhcp_dns.yml` (plays `kea_dhcp`, `routeros`, `bind_dns`) |

`ansible.cfg` carrega tot el directori `inventories/` (`lab.yml` + `proxmox_lxc.yml`).

1. `terraform apply` crea `dns01` i escriu l'inventari amb la MAC llegida del recurs.
2. El rol `kea_dhcp` llegeix el grup `terraform_services`: per a cada host pren la MAC i la
   xarxa, i l'adreça de `vcorp_ipv4_cidr` o, si no n'hi ha, de `terraform_service_ip_assignments`.
   Valida (assert) que hi ha MAC vàlida, xarxa existent i **una única** IP dins del subnet, i
   afegeix la reserva al subnet `privada` (fora del pool `.160-.190`). Kea només es reinicia si
   el fitxer canvia (handler), per això una segona execució dona `changed=0`.
   En arrencar `dhcp01`, Kea pot iniciar-se abans que `eth0` estigui activa: la configuració
   reintenta obrir els sockets (`service-sockets-max-retries`, 60 intents cada 2 s) i el rol
   comprova que Kea escolta realment a UDP 67, no només que el servei està actiu.
3. Si `dns01` va arrencar abans que existís la reserva, el playbook ho detecta (no respon a
   `10.17.0.137`) i el reinicia amb `pct reboot` perquè demani de nou el lease.
4. El rol `bind_dns` instal·la i configura BIND9.

### Disseny del rol `bind_dns`

```
roles/bind_dns/
  defaults/main.yml          paquets, rutes, valors SOA/TTL, forwarders
  tasks/main.yml             instal·lació, plantilles validades, servei
  tasks/addresses.yml        mapa nom -> IP a partir de les reserves Kea i de l'inventari Terraform
  tasks/firewall.yml         nftables (port 53 només per a xarxes de confiança)
  handlers/main.yml          recàrrega de named i de nftables
  templates/named.conf.options.j2   opcions globals (ACL, recursió, forwarders, logs)
  templates/named.conf.local.j2     declaració de les zones
  templates/db.zone.j2              una plantilla per a totes les zones
```

* **Separació opcions / zones / dades.** `named.conf.options` (global), `named.conf.local`
  (llista de zones) i `/etc/bind/zones/db.<zona>` (dades). Les dades són a
  `group_vars/bind_dns.yml`; un canvi de registre només reescriu aquell fitxer de zona.
* **Coherència amb DHCP.** Els registres no repeteixen IPs: `host: printer2` es resol amb la
  reserva de `kea_dhcp.yml`, i `dns01`/`dhcp01` amb l'inventari Terraform. Si es canvia una
  reserva, el registre DNS canvia a la mateixa execució. Només les passarel·les i `pve01`
  (infraestructura amb adreça fixa que arrenca abans de DHCP) porten `ip:` explícita.
  Si un registre apunta a un host sense adreça, el rol s'atura (assert).
* **Validació abans d'aplicar.** Cada zona es genera amb `validate: named-checkzone -k fail`,
  cada fitxer de configuració amb `validate: named-checkconf`, i després `named-checkconf -z`
  valida el conjunt. Si una validació falla, el fitxer en producció no es toca.
* **Recàrrega segura.** El handler fa `systemctl reload named` (equivalent a `rndc reload`):
  recarrega configuració i zones sense aturar el servei; només s'executa si hi ha canvis.
* **Permisos.** `/etc/bind/zones` `root:bind 0750`; zones `root:bind 0640` (named les llegeix,
  no les pot modificar).
* **Logs.** Canal syslog amb categories `default` i `security` (consultes denegades):
  `journalctl -u named`.
* **Bootstrap.** Kea anuncia `10.17.0.137` (el mateix `dns01`) com a DNS, i en la primera
  execució encara no hi ha BIND9: el rol posa temporalment el reenviador a `resolv.conf` per
  fer `apt` i, quan BIND9 funciona, torna a `127.0.0.1`.

### Zones i noms (delegació 17 = `adrianmunozfp23`)

| Zona | Registres A |
| --- | --- |
| `adrianmunozfp23.com` (DMZ) | `websrv`, `www` → 10.17.0.197 |
| `adrianmunozfp23.lan` | `dns01` .137, `dhcp01` .136, `pve01` .133, `dbsrv` .134, `infosrv` .135, `websrv` .197, `gw-dmz` .193, `gw-privada` .129 |
| `planta00.adrianmunozfp23.lan` | `gw` 10.17.0.1, `printer` 10.17.0.65, `expo1..4` 10.17.0.33-36 |
| `planta01.adrianmunozfp23.lan` | `gw` 10.17.1.1, `printer` 10.17.1.65 |
| `planta02.adrianmunozfp23.lan` | `gw` 10.17.2.1, `printer` 10.17.2.65 |
| `planta03.adrianmunozfp23.lan` | `gw` 10.17.3.1, `printer` 10.17.3.65, `gw-direccio` 10.17.3.129, `direccio1..3` 10.17.3.130-132 |

**Direcció** forma part de la planta 3: els seus equips es publiquen a la subzona `planta03`
com `direccio1`, `direccio2` i `direccio3`. Per tenir noms estables s'han afegit reserves Kea
(10.17.3.130-132, fora del pool `.150-.254`); la passarel·la de la seva xarxa és `gw-direccio`.
El servidor web de la DMZ es publica a `adrianmunozfp23.com` i també a la zona interna.

Les quatre subzones de planta són zones independents al mateix `dns01`; la zona pare
`adrianmunozfp23.lan` hi té registres `NS` de delegació perquè la jerarquia sigui coherent si
algun dia se serveixen des d'un altre servidor. Kea anuncia `adrianmunozfp23.lan` com a domini
de cerca.

### SOA i TTL

`$TTL 3600` (1 h): els canvis es propaguen en poc temps sense multiplicar les consultes.
SOA: `refresh 3600`, `retry 900`, `expire 1209600` (2 setmanes, valor habitual) i TTL negatiu
`300` (un nom que encara no existeix no queda en memòria cau gaire temps). El serial té format
`AAAAMMDDNN` i és una dada de `bind_dns.yml`: s'ha d'incrementar quan canvien els registres.
No es genera amb la data de cada execució perquè el rol deixaria de ser idempotent.

### Seguretat i resolució externa

* `acl vcorp_trusted { localhost; 10.17.0.0/16; }`: plantes, DMZ, xarxa privada i túnel VPN.
* `allow-query`, `allow-query-cache` i `allow-recursion` limitats a aquesta ACL: no és un
  resolvedor obert. Escolta UDP i TCP 53 a `10.17.0.137` i `127.0.0.1`; IPv6 desactivat.
* Dominis externs: `forwarders { 8.8.8.8; }; forward only;`. Els clients només consulten
  `10.17.0.137`; és BIND9 qui reenvia. `dnssec-validation auto`.
* Transferències de zona: `allow-transfer { none; }` (no hi ha secundaris) i `allow-update
  { none; }`. Si s'afegís un secundari, s'autoritzaria per clau TSIG, no per IP.
* `version none` i `hostname none`: no es revela la versió de BIND.
* Tallafoc (defensa en profunditat): nftables al contenidor descarta el port 53 UDP/TCP que no
  ve de `10.17.0.0/16` ni de loopback, i tot el DNS per IPv6. Fitxer validat amb `nft -c`.

**Funció autoritativa i recursiva al mateix servidor.** La pràctica recomanada és separar-les
(un autoritatiu sense recursió i un resolvedor intern). Aquí `dns01` només és accessible des
de les xarxes internes i les zones són privades, de manera que el risc de servir-les juntes
(enverinament de memòria cau de zones pròpies, resolvedor obert) queda cobert per l'ACL i el
tallafoc. Si `adrianmunozfp23.com` s'hagués de publicar a Internet, caldria un autoritatiu a la
DMZ sense recursió (o una `view` externa) separat del resolvedor intern.

### Proves realitzades

Evidències a `docs/evidencies/dns_validacio.txt`:

* Terraform: `dns01` i `local_file` a l'estat; inventari amb la MAC del recurs.
* Kea: reserva `02:00:00:00:00:89` → `10.17.0.137`, lease i renovació (reinici del CT)
  conservant l'adreça; segona execució `changed=0`.
* `named-checkconf -z` carrega les 6 zones; `named` actiu i habilitat.
* SOA i NS de cada zona amb flag `aa`; registres A de servidors, impressores i Direcció.
* `example.com` resolt pel reenviador (sense `aa`, `SERVER: 10.17.0.137`); AXFR denegat.
* Recursió tancada: des d'una IP fora de `10.17.0.0/16` el tallafoc descarta la consulta i,
  sense tallafoc, BIND9 respon `REFUSED`.
* Un client per segment (planta 0-3, Direcció, DMZ, privada) rep `nameserver 10.17.0.137` i
  resol un servidor intern, la impressora de la seva planta, `websrv` de la DMZ i un domini
  extern.
* Reinici de `dns01`: BIND9 torna a arrencar i respon.
* Segona execució: `terraform plan` sense canvis i playbook amb `changed=0`.
