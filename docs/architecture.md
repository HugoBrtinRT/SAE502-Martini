# Architecture, flux et dépendances

## Vue d'ensemble

```
  PC Windows (hôte)                     VM-manager : Debian 13 (VirtualBox, accès par pont)
 ┌───────────────────┐  SIP-TLS 5061   ┌──────────────────────────────────────────────────┐
 │ Softphone 1001    │ ──────────────► │ Ansible + Docker      réseau infra_toip          │
 │ Softphone 1002    │  RTP 10000-10100│                       172.20.52.0/24             │
 └───────────────────┘ ◄─────────────► │                                                  │
                                       │  CT-asterisk .11 ── 3306 (CDR) ──► CT-db .12     │
                                       │  Asterisk, fail2ban                MariaDB       │
                                       │        │                              │          │
                                       │        └── rsync/SSH ──► CT-backup .13 ◄┘         │
                                       │                          (sauvegardes)            │
                                       │  CT-test .14 ── SIP-TLS ──► CT-asterisk (tests)  │
                                       │  VM (.1) ── SSH 22 (Ansible) ──► les 4 conteneurs │
                                       └──────────────────────────────────────────────────┘
```

- **VM-manager** (Debian 13, 2 vCPU, 4 Go, 30 Go) : exécute Ansible et Docker.
  Elle est la passerelle (`172.20.52.1`) du réseau Docker `infra_toip`.
- Les **4 conteneurs** partent de la même image (`toip/node:1.0`, Ubuntu 24.04 +
  SSH + Python + supervisord) construite par Ansible. Les services y sont
  installés et configurés par les rôles, comme sur de petites machines.
- Dans chaque conteneur, **supervisord** (processus principal) lance et
  surveille les services : sshd, puis asterisk, mariadb, fail2ban, cron selon le conteneur.

## Flux réseau

| Source | Destination | Port | Protocole | Rôle du flux |
|---|---|---|---|---|
| Softphones (LAN) | VM → CT-asterisk | 5061/tcp | SIP over TLS | Enregistrement et signalisation des appels |
| Softphones (LAN) | VM → CT-asterisk | 10000-10100/udp | RTP | Voix |
| CT-test | CT-asterisk | 5061/tcp | SIP over TLS | Appel de test automatique (SIPp) |
| CT-asterisk | CT-db | 3306/tcp | MariaDB (ODBC) | Écriture des CDR |
| CT-asterisk, CT-db | CT-backup | 22/tcp | rsync sur SSH | Dépôt des sauvegardes |
| VM-manager (172.20.52.1) | les 4 conteneurs | 22/tcp | SSH | Administration par Ansible |

Seuls **5061/tcp** et **10000-10100/udp** sont publiés par Docker sur l'IP de la
VM. MariaDB, CT-backup et CT-test ne sont joignables que depuis le réseau Docker.

Chaque conteneur a son **pare-feu nftables** (politique « tout refuser ») qui
n'autorise que les flux ci-dessus : par exemple CT-db n'accepte le port 3306
que de `172.20.52.11`. Les règles sont générées depuis
`inventory/group_vars/<groupe>.yml` (variable `common_firewall_rules`).

### Pourquoi Asterisk annonce l'IP de la VM

Asterisk est dans un conteneur, derrière le NAT de Docker. Dans ses messages SIP
(en-têtes Contact/Via) et dans le SDP (adresse où envoyer la voix), il
annoncerait sinon son adresse interne `172.20.52.11`, injoignable depuis le PC
Windows. Le transport TLS de `pjsip.conf` contient donc :

- `local_net=172.20.52.0/24` : les adresses « internes » ;
- `external_signaling_address` / `external_media_address` : l'IP de la VM,
  utilisée pour tout client situé hors de `local_net`.

## Ordre de déploiement (site.yml)

| # | Rôle | Cible | Pourquoi à cette place |
|---|---|---|---|
| 1 | `docker` | VM-manager | Il faut d'abord Docker, l'image et les conteneurs |
| 2 | `common` | 4 conteneurs | Socle commun (paquets, SSH durci, pare-feu) avant les services |
| 3 | `pki` | VM-manager | Les certificats doivent exister avant de configurer TLS dans Asterisk et SIPp |
| 4 | `mariadb` | CT-db | La base doit exister avant qu'Asterisk s'y connecte |
| 5 | `asterisk` | CT-asterisk | Le service principal |
| 5 | `fail2ban` | CT-asterisk | Surveille le journal de sécurité créé par Asterisk |
| 6 | `backup` | CT-backup puis CT-asterisk, CT-db | Le serveur de sauvegarde doit être prêt avant d'y déposer les clés |
| 7 | `tests` | CT-test | Vérifie l'ensemble, donc en dernier |

## Dépendances et comportement en cas de panne

| Si ce composant est indisponible... | ...que se passe-t-il ? |
|---|---|
| **CT-db** (MariaDB) | Les appels fonctionnent toujours. Les CDR ne vont plus en base mais restent dans `/var/log/asterisk/cdr-csv/Master.csv` (secours). Asterisk se reconnecte seul quand la base revient. Le test 4 et la sauvegarde de la base échouent. |
| **CT-asterisk** | Plus d'appels, les softphones se désenregistrent. Si Asterisk plante, supervisord le relance ; si le conteneur s'arrête, Docker le redémarre (`restart: unless-stopped`). |
| **CT-backup** | Les sauvegardes échouent (erreur dans `/var/log/toip-backup.log` des sources) ; la téléphonie n'est pas touchée. |
| **CT-test** | Aucun impact sur le service : seuls les tests automatiques ne peuvent pas tourner. |
| **VM-manager** | Tout s'arrête : c'est le point unique de défaillance de cette maquette (voir les limites). |
| **Certificat expiré** | Les softphones refusent la connexion TLS. Relancer `site.yml --tags pki,asterisk` régénère et recharge. |

## Données persistantes

| Volume Docker | Monté dans | Contenu |
|---|---|---|
| `db_data` | CT-db `/var/lib/mysql` | Base des appels |
| `backup_data` | CT-backup `/srv/backups` | Archives de sauvegarde |

Le reste (paquets, configuration) est recréé par Ansible : si un conteneur est
recréé, il suffit de relancer `site.yml`.

Sur VM-manager, hors du dépôt Git, `~/.toip/` contient :

| Chemin | Contenu |
|---|---|
| `~/.toip/vault_pass` | mot de passe Ansible Vault |
| `~/.toip/ssh/` | clé SSH d'Ansible vers les conteneurs |
| `~/.toip/pki/` | CA (clé chiffrée), certificats d'Asterisk et de SIPp |
| `~/.toip/postes/` | mots de passe SIP générés (un fichier par poste) |
