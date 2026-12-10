# Variables

Toutes les valeurs modifiables sont des variables : on change le comportement du
déploiement **sans toucher aux tâches**. Après modification, relancer
`site.yml` (ou seulement le tag concerné).

## Variables globales : `inventory/group_vars/all/`

| Variable | Valeur par défaut | Effet |
|---|---|---|
| `toip_postes` (`postes.yml`) | 1001, 1002, 1003 | Liste des postes : chaque bloc crée un compte SIP, son mot de passe et son numéro |
| `toip_network_subnet` | `172.20.52.0/24` | Réseau Docker des conteneurs |
| `toip_network_gateway` | `172.20.52.1` | Adresse de la VM sur ce réseau (source d'Ansible) |
| `toip_external_ip` | IP principale de la VM | Adresse annoncée aux softphones et écrite dans le certificat TLS |
| `toip_sip_tls_port` | `5061` | Port SIP chiffré (publié par Docker, ouvert dans le pare-feu, écouté par Asterisk) |
| `toip_sip_udp_enabled` | `false` | Secours : ajoute SIP non chiffré en UDP (Docker + pare-feu + Asterisk) |
| `toip_rtp_port_start` / `toip_rtp_port_end` | `10000` / `10100` | Ports de la voix (Docker, pare-feu, rtp.conf) |
| `toip_timezone` | `Europe/Paris` | Fuseau horaire des conteneurs (dates des journaux et des CDR) |
| `toip_echo_extension` | `600` | Numéro du test d'écho |
| `toip_test_extension` | `601` | Numéro réservé au test automatique |
| `toip_db_name` | `toip` | Nom de la base des appels |
| `toip_local_dir` | `~/.toip` | Dossier des secrets locaux de la VM (hors Git) |

Secrets (dans `vault.yml`, chiffré) :

| Variable | Utilisée pour |
|---|---|
| `vault_db_asterisk_password` | mot de passe du compte SQL d'Asterisk (CT-asterisk → CT-db) |
| `vault_pki_ca_passphrase` | phrase de passe qui chiffre la clé privée de la CA |

## Variables par groupe : `inventory/group_vars/<groupe>.yml`

| Variable | Groupe | Effet |
|---|---|---|
| `common_firewall_rules` | asterisk, db, backup, test | Ouvertures du pare-feu nftables du conteneur |
| `common_ssh_extra_users` | backup | Comptes SSH autorisés en plus d'`ansible` |
| `ansible_user`, `ansible_ssh_private_key_file` | conteneurs | Connexion d'Ansible aux conteneurs |

## Variables des rôles : `roles/<rôle>/defaults/main.yml`

Valeurs par défaut, à surcharger de préférence dans `inventory/group_vars/`.

| Rôle | Variable | Défaut | Effet |
|---|---|---|---|
| docker | `docker_manage_engine` | `true` | Installer Docker (mettre `false` si déjà installé) |
| docker | `docker_project_dir` | `/opt/toip` | Dossier du projet Docker Compose sur la VM |
| docker | `docker_node_image` / `_tag` | `toip/node` / `1.0` | Nom de l'image des nœuds |
| pki | `pki_ca_validite` / `pki_certificat_validite` | `+3650d` / `+825d` | Durées de validité |
| mariadb | `mariadb_uid` | `950` | UID fixe de mysql (fichiers du volume lisibles après recréation) |
| mariadb | `mariadb_asterisk_privileges` | `toip.cdr:INSERT,SELECT` | Droits SQL du compte d'Asterisk |
| asterisk | `asterisk_codecs` | `g722, alaw, ulaw` | Codecs proposés, par ordre de préférence |
| asterisk | `asterisk_duree_sonnerie` | `20` | Secondes de sonnerie avant abandon |
| asterisk | `asterisk_tls_method` | `tlsv1_2` | Version TLS minimale |
| asterisk | `asterisk_modules_desactives` | liste | Modules Asterisk non chargés |
| fail2ban | `fail2ban_maxretry` | `5` | Échecs tolérés pendant `fail2ban_findtime` |
| fail2ban | `fail2ban_findtime` / `fail2ban_bantime` | `10m` / `1h` | Fenêtre d'observation / durée du bannissement |
| backup | `backup_retention_jours` | `7` | Conservation des archives sur CT-backup |
| backup | `backup_heure` / `backup_minute` | `2` / `30` | Heure de la sauvegarde automatique |
| tests | `tests_sipp_timeout` | `30` | Durée maximale de l'appel de test (s) |

## Exemples de modifications en direct

Allonger la sonnerie à 30 s (rechargement à chaud, sans coupure) :

```bash
# dans inventory/group_vars/asterisk.yml
asterisk_duree_sonnerie: 30
ansible-playbook playbooks/site.yml -K --tags asterisk
docker exec ct-asterisk grep DUREE /etc/asterisk/extensions.conf
```

Bannir plus vite (3 échecs) :

```bash
# dans inventory/group_vars/asterisk.yml
fail2ban_maxretry: 3
ansible-playbook playbooks/site.yml -K --tags fail2ban
docker exec ct-asterisk fail2ban-client get asterisk maxretry
```

Ajouter un poste : voir le README (`postes.yml` puis `playbooks/poste.yml`).
