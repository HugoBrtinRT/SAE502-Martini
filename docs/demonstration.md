# Scénario de démonstration (séance 2 : 6 minutes + 3 minutes de questions)

Objectif : prouver que le déploiement automatisé **fonctionne réellement**, de
façon **reproductible** et **vérifiable**, en suivant la chaîne de preuve
demandée : état initial → commande Ansible → déploiement → vérifications →
idempotence → question de diagnostic.

## Avant la séance (la veille)

- [ ] VM allumée, veille désactivée, PC accessible (Parsec testé depuis l'IUT)
- [ ] `ansible-playbook playbooks/site.yml -K` passe sans erreur, tests OK
- [ ] Softphones 1001 et 1002 enregistrés (`pjsip show contacts`)
- [ ] Au moins un appel 1001 → 1002 passé (une ligne en base)
- [ ] `ansible-playbook playbooks/backup.yml` lancé une fois (sauvegarde présente)
- [ ] Le temps d'un `site.yml` complet depuis `reset.yml` est mesuré (prévoir large)
- [ ] Terminal en grande police, deux onglets : un pour Ansible, un pour les vérifications

## Déroulé proposé

### 1. État initial (30 s)

Deux possibilités selon le temps :

- **Complet** (si `site.yml` depuis zéro prend moins de 3 min sur ta VM) :
  ```bash
  ansible-playbook playbooks/reset.yml -K -e confirmer=oui
  docker ps            # aucun conteneur
  ```
- **Ciblé** (plus sûr) : modifier volontairement un composant, par exemple
  arrêter Asterisk et ajouter un poste :
  ```bash
  docker exec ct-asterisk supervisorctl stop asterisk
  # ajouter le poste 1004 « Commercial » dans inventory/group_vars/all/postes.yml
  ```

### 2. Commande principale et déploiement (2 min)

```bash
ansible-playbook playbooks/site.yml -K
```

Pendant que ça tourne, commenter l'ordre des plays (docker → common → pki →
mariadb → asterisk/fail2ban → backup → tests) et montrer les tâches `changed`.

### 3. Vérifications objectives (2 min)

```bash
docker ps                                                     # 4 conteneurs « healthy »
docker exec ct-asterisk asterisk -rx "pjsip show endpoints"   # postes (dont 1004)
docker exec ct-asterisk asterisk -rx "pjsip show contacts"    # softphones enregistrés
```

- Passer un appel **1001 → 1002** avec les softphones, montrer
  `core show channels` pendant l'appel.
- Montrer la ligne de l'appel en base :
  ```bash
  docker exec ct-db mariadb toip -e "SELECT calldate,src,dst,disposition,billsec FROM cdr ORDER BY id DESC LIMIT 3;"
  ```
- La recette automatique affichée à la fin de `site.yml` (4 tests OK).
- Si le temps le permet : `ansible-playbook playbooks/test-fail2ban.yml`
  (bannissement puis levée) ou `playbooks/backup.yml` (archive sur CT-backup).

### 4. Idempotence (1 min)

```bash
ansible-playbook playbooks/site.yml -K
```

Le récapitulatif doit afficher **changed=0** sur toutes les machines : rien n'est
modifié si tout est déjà conforme.

Variante « mise à jour ciblée » : changer une variable (ex.
`asterisk_duree_sonnerie: 30`) et lancer `--tags asterisk` : seule la tâche du
plan de numérotation est `changed`, Asterisk est rechargé à chaud.

On peut d'abord montrer ce qui va changer, sans rien appliquer :

```bash
ansible-playbook playbooks/site.yml -K --tags asterisk --check --diff
# affiche :  -DUREE_SONNERIE=20   +DUREE_SONNERIE=30
```

### 5. Question de diagnostic (3 min de questions)

Être prêt à : changer une variable en direct, montrer une tâche dans le dépôt,
provoquer et expliquer un échec contrôlé (voir ci-dessous).

## Échecs contrôlés faciles à montrer

| Action | Ce qu'on observe | Explication |
|---|---|---|
| `docker stop ct-db` puis appel | L'appel passe, pas de ligne en base ; `odbc show toip` : 0 connexion ; la ligne est dans `Master.csv` | Asterisk ne dépend pas de la base pour téléphoner ; CSV de secours |
| `docker start ct-db` | Les CDR suivants reviennent en base | res_odbc se reconnecte |
| Mettre un numéro invalide (`"99"`) dans `postes.yml` puis `poste.yml` | Arrêt immédiat avec message clair | assertion du rôle asterisk |
| Mauvais mot de passe SIP (`test-fail2ban.yml`) | IP bannie (nftables) | fail2ban lit `security.log` |
| `docker exec ct-asterisk supervisorctl stop asterisk` puis `site.yml --tags asterisk` | Asterisk relancé | la tâche `started` remet l'état attendu |
| Modifier à la main `/etc/asterisk/pjsip.conf` dans CT-asterisk puis `site.yml --tags asterisk` | Une seule tâche `changed`, le fichier est remis en conformité | la configuration de référence est dans le dépôt (dérive corrigée) |
| `docker restart ct-db` | Le conteneur revient « healthy », MariaDB relancé par supervisord, pare-feu réappliqué | `restart: unless-stopped` + point d'entrée de l'image |
| Supprimer des appels en base puis `restore.yml` | Le nombre d'appels revient à celui de la dernière sauvegarde | sauvegarde/restauration |

## Questions probables et éléments de réponse

**Quel composant dépend de quel autre ? Que se passe-t-il si la dépendance n'est pas disponible ?**
Asterisk dépend de MariaDB seulement pour les CDR : sans base, les appels
marchent, les CDR vont dans le CSV de secours et la connexion revient seule.
Les sauvegardes dépendent de CT-backup. Tout dépend de VM-manager (point unique
de défaillance). Voir le tableau de [architecture.md](architecture.md).

**Pourquoi un rôle séparé pour fail2ban (ou backup, ou pki) ?**
Une responsabilité par rôle : on peut le relancer seul (`--tags fail2ban`), le
désactiver ou le réutiliser pour un autre service sans toucher à Asterisk.

**Quelle variable modifier pour changer le comportement sans toucher aux tâches ?**
`toip_postes` (postes), `asterisk_duree_sonnerie`, `asterisk_codecs`,
`fail2ban_maxretry`, `backup_retention_jours`, `toip_rtp_port_*`... (voir
[variables.md](variables.md)).

**Quelle information sensible protège Ansible Vault, et pourquoi ?**
Le mot de passe du compte SQL d'Asterisk et la phrase de passe de la clé de la
CA : ils doivent être versionnés avec le projet sans être lisibles sur GitHub.
Les mots de passe SIP, eux, sont générés et gardés dans `~/.toip`, hors Git.

**Quelle limite technique aujourd'hui ?**
Une seule VM (point unique de défaillance, sauvegardes sur le même disque),
voix non chiffrée (pas de SRTP), services installés dans les conteneurs (une
recréation impose de relancer `site.yml`). Voir [choix-et-limites.md](choix-et-limites.md).

**Montrez où se trouve la logique de sauvegarde / de test / de sécurité.**
- Sauvegarde : `roles/backup/` (script `templates/toip-backup.sh.j2`, cron, clé restreinte dans `tasks/client.yml`)
- Tests : `roles/tests/tasks/main.yml` et le scénario `roles/tests/files/appel-test.xml`
- Sécurité : `roles/common/templates/nftables.conf.j2` (pare-feu), `sshd-toip.conf.j2` (SSH),
  `roles/fail2ban/`, `roles/pki/`, `inventory/group_vars/all/vault.yml`

**Comment est garantie l'idempotence ?**
Modules déclaratifs (apt, template, user...) ; les commandes ont `changed_when`
ou `creates` ; la table cdr n'est créée que si elle manque ; les mots de passe
générés sont réutilisés ; l'image n'est reconstruite que si son contenu change.
Preuve : deuxième `site.yml` → `changed=0`.

**Comment ajoute-t-on un salarié sans couper les appels ?**
Deux lignes dans `postes.yml`, `poste.yml` regénère `pjsip_postes.conf` et
`extensions.conf`, puis le handler lance `core reload` : rechargement à chaud.
