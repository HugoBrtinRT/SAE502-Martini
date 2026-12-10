# SAÉ 5.02 - Téléphonie IP automatisée avec Ansible

Déploiement automatisé d'une téléphonie IP (ToIP) pour une petite entreprise
d'une vingtaine de postes : un serveur **Asterisk** en SIP chiffré (TLS),
l'historique des appels dans **MariaDB**, une protection **fail2ban**, des
**sauvegardes** quotidiennes et des **tests** automatiques. Tout est installé et
configuré par **Ansible** dans des conteneurs **Docker**, à partir d'une seule
commande.

Ajouter un salarié = ajouter deux lignes dans un fichier, puis relancer un playbook.

## Le besoin

Monter un Asterisk à la main est long et source d'erreurs, et chaque nouvel
employé oblige à modifier plusieurs fichiers de configuration. Le projet rend le
déploiement **reproductible** (toujours le même résultat), **rapide** et
**sécurisé**, et l'ajout d'un poste se fait sans toucher à la configuration
d'Asterisk.

## Architecture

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

| Machine / conteneur | IP | Rôle | Services |
|---|---|---|---|
| VM-manager | IP du réseau local | Pilote tout, héberge Docker | Ansible, Docker, Docker Compose |
| CT-asterisk | 172.20.52.11 | Serveur de téléphonie | Asterisk (PJSIP, TLS), fail2ban, cron |
| CT-db | 172.20.52.12 | Historique des appels (CDR) | MariaDB, cron |
| CT-backup | 172.20.52.13 | Stockage des sauvegardes | SSH (rsync), cron |
| CT-test | 172.20.52.14 | Tests automatiques | SIPp, openssl |

**Inventaire** : 1 VM, 4 conteneurs, 8 rôles Ansible (`docker`, `common`, `pki`,
`mariadb`, `asterisk`, `fail2ban`, `backup`, `tests`), 6 playbooks.

Détail des flux, des ports et des dépendances : [docs/architecture.md](docs/architecture.md).

## Arborescence du dépôt

```
ansible.cfg                  configuration d'Ansible pour ce dépôt
requirements.txt             versions figées d'Ansible
scripts/bootstrap.sh         préparation de VM-manager (une seule fois)
inventory/
  hosts.ini                  machines et conteneurs
  group_vars/all/main.yml    variables générales (réseau, ports, chemins)
  group_vars/all/postes.yml  LISTE DES POSTES (le fichier à modifier)
  group_vars/all/vault.yml   secrets chiffrés (créé par bootstrap.sh)
  group_vars/<groupe>.yml    pare-feu propre à chaque conteneur
playbooks/
  site.yml                   déploiement complet
  poste.yml                  ajout / suppression de postes
  backup.yml                 sauvegarde à la demande
  restore.yml                restauration de la base des appels
  test-fail2ban.yml          démonstration de fail2ban
  reset.yml                  retour à l'état initial
roles/                       les 8 rôles (tasks, handlers, templates, defaults...)
docs/                        documentation détaillée (Markdown, générable avec Sphinx)
```

## Installation

Prérequis : une VM Debian 13 avec un utilisateur qui a les droits sudo et un
accès Internet. La création de la VM est expliquée pas à pas dans
[docs/installation-vm.md](docs/installation-vm.md).

```bash
git clone git@github.com:HugoBrtinRT/SAE502-Martini.git    # dépôt privé : clé SSH, voir installation-vm.md
cd SAE502-Martini
bash scripts/bootstrap.sh       # une seule fois : Ansible, mot de passe Vault, secrets
source ~/.venvs/toip/bin/activate
ansible-playbook playbooks/site.yml -K
```

`-K` demande le mot de passe sudo de la VM (installation de Docker). Le premier
déploiement prend quelques minutes (téléchargement des paquets) ; les suivants
ne changent rien si rien n'a été modifié (idempotence).

À la fin, le rôle `tests` affiche le résultat de la recette (4 tests).

## Utilisation

| Je veux... | Commande |
|---|---|
| Tout déployer / remettre en conformité | `ansible-playbook playbooks/site.yml -K` |
| Redéployer une seule partie | `ansible-playbook playbooks/site.yml -K --tags asterisk` |
| Ajouter ou supprimer un poste | modifier `postes.yml` puis `ansible-playbook playbooks/poste.yml` |
| Connaître le mot de passe SIP d'un poste | `cat ~/.toip/postes/poste_1001` |
| Relancer seulement les tests | `ansible-playbook playbooks/site.yml -K --tags tests` |
| Sauvegarder maintenant | `ansible-playbook playbooks/backup.yml` |
| Restaurer la base des appels | `ansible-playbook playbooks/restore.yml` |
| Montrer fail2ban en action | `ansible-playbook playbooks/test-fail2ban.yml` |
| Revenir à l'état initial | `ansible-playbook playbooks/reset.yml -K -e confirmer=oui` |

Tags disponibles : `docker`, `common`, `pki`, `mariadb`, `asterisk`, `fail2ban`,
`backup`, `tests`.

Commandes utiles pour vérifier à la main : [docs/exploitation.md](docs/exploitation.md).

### Ajouter un salarié

Dans `inventory/group_vars/all/postes.yml` :

```yaml
toip_postes:
  - numero: "1001"
    nom: "Accueil"
  - numero: "1004"          # nouveau poste
    nom: "Commercial"
```

puis `ansible-playbook playbooks/poste.yml`. Le compte SIP, son mot de passe
(généré automatiquement) et son numéro sont créés, et Asterisk recharge sa
configuration **sans couper les appels en cours**.

### Configurer un softphone

Voir [docs/softphones.md](docs/softphones.md) : identifiant = numéro du poste,
domaine = IP de la VM, transport **TLS**, mot de passe dans `~/.toip/postes/`.

## Variables principales

| Variable | Fichier | Effet |
|---|---|---|
| `toip_postes` | `group_vars/all/postes.yml` | Liste des postes (numéro, nom) |
| `toip_external_ip` | `group_vars/all/main.yml` | IP annoncée aux softphones (auto-détectée) |
| `toip_sip_tls_port` | `group_vars/all/main.yml` | Port SIP chiffré (5061) |
| `toip_rtp_port_start` / `_end` | `group_vars/all/main.yml` | Plage de ports de la voix |
| `asterisk_codecs` | `roles/asterisk/defaults/main.yml` | Codecs proposés aux postes |
| `asterisk_duree_sonnerie` | `roles/asterisk/defaults/main.yml` | Durée de sonnerie (s) |
| `fail2ban_maxretry` / `fail2ban_bantime` | `roles/fail2ban/defaults/main.yml` | Seuil et durée de bannissement |
| `backup_retention_jours` / `backup_heure` | `roles/backup/defaults/main.yml` | Conservation et heure des sauvegardes |

Liste complète et exemples : [docs/variables.md](docs/variables.md).

## Sécurité

- **Aucun secret en clair dans Git** : mots de passe dans Ansible Vault
  (`vault.yml` chiffré), mots de passe SIP, clés et certificats dans `~/.toip`
  sur la VM, hors du dépôt.
- **SIP chiffré en TLS** avec une autorité de certification interne (clé de la CA
  chiffrée par une phrase de passe stockée dans Vault).
- **Pare-feu nftables dans chaque conteneur** : tout est refusé sauf les flux
  nécessaires (ex. MariaDB n'accepte que CT-asterisk).
- **fail2ban** bannit les IP qui échouent trop souvent à s'authentifier en SIP.
- **Moindre privilège** : Asterisk tourne sans root ; le compte SQL d'Asterisk ne
  peut qu'ajouter/lire des CDR ; la sauvegarde utilise un compte SQL en lecture
  seule sans mot de passe ; la clé SSH de sauvegarde ne peut que déposer des
  fichiers (rrsync), depuis une seule IP.
- **SSH** : connexion par clé uniquement, root interdit, comptes autorisés listés.

## Qualité et vérifications

- **Idempotence** : un second `site.yml` affiche `changed=0` sur toutes les machines.
- **Recette automatique** à chaque déploiement (rôle `tests`) : postes déclarés,
  certificat TLS valide, vrai appel SIP chiffré décroché, appel présent en base.
- **Mode simulation** : `ansible-playbook playbooks/site.yml -K --check --diff`
  montre ce qui changerait sans rien modifier.
- **ansible-lint** (profil `production`, le plus strict) : aucune erreur
  (`pip install ansible-lint` puis `ansible-lint`).

## Documentation

- [Installation de la VM](docs/installation-vm.md)
- [Architecture, flux et dépendances](docs/architecture.md)
- [Variables](docs/variables.md)
- [Exploitation au quotidien](docs/exploitation.md)
- [Configuration des softphones](docs/softphones.md)
- [Dépannage](docs/depannage.md)
- [Choix techniques, écarts et limites](docs/choix-et-limites.md)
- [Scénario de démonstration](docs/demonstration.md)

Version HTML (Sphinx) : `pip install -r docs/requirements.txt` puis
`sphinx-build -b html docs docs/_build/html`.

## Écarts avec le cahier des charges

- **Conteneurs sous Ubuntu 24.04 au lieu de Debian 13** et **Asterisk 20 LTS au
  lieu de 22** : Asterisk n'est pas disponible dans les paquets de Debian 13.
  Ubuntu 24.04 le fournit en paquet, ce qui évite de le compiler (≈ 20 min et
  beaucoup de dépendances). La VM reste en Debian 13.
- **MariaDB 10.11** (version d'Ubuntu 24.04) au lieu de 11.8.
- **SIPp compilé depuis ses sources** par le rôle `tests` : le paquet SIPp
  d'Ubuntu 24.04 n'arrive pas à établir de connexion TLS.
- **Test automatique avec un compte dédié** (numéro 601) plutôt qu'entre deux
  vrais postes, pour ne pas déconnecter les softphones des salariés. L'appel
  entre deux postes se montre avec les softphones.
- **Ajouts** : restauration (`restore.yml`), démonstration fail2ban
  (`test-fail2ban.yml`), retour à l'état initial (`reset.yml`).
- Dépôt sur **GitHub** au lieu de GitLab.

Détails et justifications : [docs/choix-et-limites.md](docs/choix-et-limites.md).

## Utilisation d'outils d'IA

Le code et la documentation de ce dépôt ont été en grande partie générés avec
un assistant IA (Claude), à partir de mon cahier des charges.

*À compléter par moi : ce que j'ai fait moi-même (création et configuration de
la VM, déploiement et tests sur ma machine, configuration des softphones...),
ce que j'ai modifié ou corrigé, et ce que j'ai appris en le faisant.*
