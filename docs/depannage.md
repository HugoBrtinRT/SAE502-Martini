# Dépannage

Méthode générale : lire le message d'erreur d'Ansible (nom de la tâche, hôte,
message), puis regarder les journaux du service concerné. Relancer avec `-v`
(ou `-vvv`) pour plus de détails.

## Déploiement (site.yml)

| Symptôme | Cause probable | Solution |
|---|---|---|
| `Secrets absents : lancer d'abord « bash scripts/bootstrap.sh »` | `vault.yml` n'existe pas | `bash scripts/bootstrap.sh` |
| `The vault password file ... was not found` | `~/.toip/vault_pass` absent | relancer `bash scripts/bootstrap.sh` (même mot de passe Vault qu'avant si `vault.yml` existe déjà) |
| `Missing sudo password` | `-K` oublié | `ansible-playbook playbooks/site.yml -K` |
| `Adresse IP de la VM introuvable` | pas de route par défaut sur la VM | renseigner `toip_external_ip` dans `group_vars/all/main.yml` |
| `UNREACHABLE` sur un conteneur | conteneur arrêté ou SSH pas encore prêt | `docker ps`, puis relancer `site.yml` (le rôle docker redémarre les conteneurs) |
| `Permission denied (publickey)` vers un conteneur | clé SSH de `~/.toip/ssh` régénérée | relancer `site.yml` complet (le rôle docker remet la bonne clé) |
| Erreur apt `Could not resolve` / `Temporary failure` | pas d'accès Internet depuis la VM ou les conteneurs | vérifier le réseau de la VM (`ping -c1 deb.debian.org`) et des conteneurs (`docker exec ct-db ping -c1 archive.ubuntu.com`) |
| `bash: ./scripts/bootstrap.sh: Permission denied` | fichier copié sans le droit d'exécution | lancer `bash scripts/bootstrap.sh` |
| `$'\r': command not found` dans un script | fichier enregistré avec des fins de ligne Windows (CRLF) | `sed -i 's/\r$//' scripts/bootstrap.sh` ; le fichier `.gitattributes` force les fins de ligne Linux |
| `ansible.cfg` ignoré (« world writable directory ») | dépôt dans un dossier partagé VirtualBox | cloner le dépôt dans le dossier personnel de la VM |

## Téléphonie

| Symptôme | Où regarder | Solution |
|---|---|---|
| Le softphone ne s'enregistre pas | `docker exec ct-asterisk tail -50 /var/log/asterisk/messages.log` | vérifier IP de la VM, numéro, mot de passe (`~/.toip/postes/`), transport **TLS** |
| Erreur TLS / certificat dans le softphone | `openssl s_client -connect IP_VM:5061` depuis la VM | importer `ca.crt` (voir softphones.md) ; si l'IP de la VM a changé : relancer `site.yml` |
| « Failed to authenticate » dans les journaux | mauvais mot de passe | `cat ~/.toip/postes/poste_XXXX` et le recopier |
| Plus aucune connexion depuis une IP | IP bannie par fail2ban | `docker exec ct-asterisk fail2ban-client status asterisk` puis `... set asterisk unbanip IP` |
| L'appel sonne mais pas de son | voix bloquée (RTP) | vérifier `toip_external_ip`, les ports 10000-10100/udp publiés (`docker port ct-asterisk`), le pare-feu Windows du softphone |
| Son dans un seul sens | NAT : mauvaise adresse annoncée | `docker exec ct-asterisk asterisk -rx "pjsip show transport transport-tls"` : vérifier `external_media_address` |
| Le poste ajouté n'existe pas | `poste.yml` pas lancé ou erreur de format | `ansible-playbook playbooks/poste.yml` (les erreurs de `postes.yml` sont signalées clairement) |
| `SSL_ERROR_ZERO_RETURN` dans `messages.log` | message normal : un client TLS (par exemple le test `openssl` du rôle tests) a fermé sa connexion | rien à faire |
| Les appels ne sont plus en base | CT-db arrêté ou connexion ODBC perdue | `docker exec ct-asterisk asterisk -rx "odbc show toip"` ; les CDR sont gardés dans `/var/log/asterisk/cdr-csv/Master.csv` |

## Services dans les conteneurs

```bash
docker ps                                        # « unhealthy » = un service est arrêté
docker exec ct-asterisk supervisorctl status     # quel service ?
docker logs ct-asterisk --tail 50                # pourquoi ?
docker exec ct-asterisk supervisorctl restart asterisk
```

## Sauvegardes

| Symptôme | Où regarder | Solution |
|---|---|---|
| `backup.yml` échoue sur `rsync` | `docker exec ct-db cat /var/log/toip-backup.log` | CT-backup arrêté ou recréé : relancer `site.yml --tags backup` |
| `Host key verification failed` | CT-backup recréé (nouvelle clé d'hôte) | `site.yml --tags backup` met à jour la clé connue |
| Restauration : « Aucune sauvegarde » | aucune archive sur CT-backup | lancer `playbooks/backup.yml` d'abord |

## Tout recommencer proprement

```bash
ansible-playbook playbooks/reset.yml -K -e confirmer=oui                # conteneurs supprimés
ansible-playbook playbooks/reset.yml -K -e confirmer=oui -e supprimer_donnees=true   # + données
ansible-playbook playbooks/site.yml -K
```
