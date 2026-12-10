# Choix techniques, écarts et limites

## Choix techniques

| Choix | Pourquoi |
|---|---|
| **Asterisk** avec **PJSIP** | Logiciel libre de référence pour la téléphonie d'entreprise ; PJSIP est le pilote SIP actuel (chan_sip est obsolète et désactivé ici). |
| **SIP over TLS** (5061) | La signalisation (numéros appelés, enregistrements) est chiffrée sur le réseau. |
| **CA interne** (rôle `pki`) | Certificats sans dépendre d'un service externe ; la clé de la CA est chiffrée (phrase de passe dans Vault). |
| **Docker + Docker Compose** | Isoler chaque composant dans son conteneur, tout décrire dans un fichier, recréer à l'identique. Compose est demandé dans les outils de la SAÉ. |
| **Conteneurs gérés par Ansible en SSH** | Comme en TD/TP : chaque conteneur est un nœud de l'inventaire, configuré par des rôles. On voit et on peut expliquer chaque étape. |
| **Une image commune** (`toip/node`) | Une seule image simple (SSH + Python + supervisord) ; les services sont installés par les rôles. Moins d'images à maintenir. |
| **supervisord** dans les conteneurs | Pas de systemd dans un conteneur : supervisord lance plusieurs services (sshd + service métier + cron), les relance s'ils plantent, et sert au healthcheck Docker. |
| **Rôles séparés** | Chaque rôle a une seule responsabilité (fail2ban à part d'Asterisk, sauvegarde à part de MariaDB...) : on peut les tester, les relancer (`--tags`) et les réutiliser séparément. |
| **Postes générés par template Jinja2** | La liste `toip_postes` est la seule source : ajouter un salarié ne touche jamais aux fichiers d'Asterisk. |
| **Mots de passe SIP générés** (lookup `password`) | Un mot de passe aléatoire et unique par poste, créé au premier passage, réutilisé ensuite (idempotent), stocké hors Git. |
| **Rechargement à chaud** (`core reload`) | Ajouter un poste ne coupe pas les appels en cours. Le redémarrage n'est utilisé que pour les changements qui l'exigent (modules, TLS). |
| **MariaDB via ODBC** (`cdr_adaptive_odbc`) | Méthode standard d'Asterisk pour écrire les CDR dans une base SQL. |
| **CDR aussi en CSV** | Secours si la base est injoignable : aucun appel n'est perdu. |
| **Pare-feu nftables par conteneur** | Filtrage au plus près de chaque service, politique « tout refuser ». |
| **fail2ban** | Les serveurs SIP exposés subissent des attaques par force brute ; bannissement automatique via nftables. |
| **rsync sur SSH + rrsync** | Transfert chiffré et incrémental ; la clé de sauvegarde ne peut que déposer des fichiers dans son dossier. |
| **Comptes à privilèges minimaux** | Asterisk sans root, compte SQL d'Asterisk limité à la table cdr, compte SQL de sauvegarde en lecture seule sans mot de passe (unix_socket). |
| **SIPp** pour les tests | Outil de référence pour générer de vrais appels SIP et vérifier les réponses. Il est compilé depuis ses sources officielles (somme SHA-256 vérifiée) car le paquet d'Ubuntu 24.04, compilé avec wolfSSL, échoue à établir la connexion TLS. |
| **Ansible installé par pip** (versions figées) | Même version d'Ansible et des collections à chaque installation. |

## Écarts avec le cahier des charges

| Prévu | Réalisé | Raison |
|---|---|---|
| Conteneurs Debian 13 | Conteneurs **Ubuntu 24.04** | Asterisk n'est pas disponible dans les paquets de Debian 13. Ubuntu 24.04 le fournit : pas de compilation (≈ 20 min, nombreuses dépendances), mises à jour par apt. La VM reste en Debian 13. |
| Asterisk 22 LTS | **Asterisk 20 LTS** (paquet Ubuntu) | Version disponible en paquet ; même configuration PJSIP. |
| MariaDB 11.8 | **MariaDB 10.11 LTS** | Version d'Ubuntu 24.04. |
| SIPp (CT-test) | **SIPp 3.7.3 compilé** par Ansible | Le paquet d'Ubuntu ne fonctionne pas en TLS (testé : la poignée de main TLS échoue). |
| Test SIPp « entre deux postes » | Appel automatique vers un **numéro de test** avec un **compte de test dédié** | Un test qui s'enregistrerait avec un vrai poste déconnecterait le softphone du salarié (un seul enregistrement par poste). L'appel entre deux postes se vérifie avec les softphones. Le compte de test n'est utilisable que depuis CT-test et ne peut appeler que le numéro 601. |
| GitLab | **GitHub** | Plateforme utilisée pour le dépôt. |
| Restauration non prévue dans le socle | **`restore.yml` ajouté** | Une sauvegarde n'a de valeur que si on sait la restaurer. |
| — | `test-fail2ban.yml`, `reset.yml` | Démontrer la sécurité et repartir d'un état propre. |

Travaux complémentaires (hors socle, non réalisés) : chiffrement de la voix
(SRTP), messagerie vocale et accueil vocal, appels vers l'extérieur (trunk SIP),
interface web de consultation des appels, veille FreeSWITCH / Kamailio.

## Limites connues

- **Point unique de défaillance** : tout tourne sur une seule VM. Les sauvegardes
  sont sur la même machine (autre conteneur, autre volume) : elles protègent
  contre une erreur ou une suppression, pas contre la perte du disque.
- **Conteneurs « comme des VM »** : les services sont installés dans les
  conteneurs par Ansible, pas dans l'image. Si un conteneur est recréé, il faut
  relancer `site.yml` pour le réinstaller (quelques minutes). Une version
  « production » construirait une image par service.
- **Clés d'hôte SSH des conteneurs non vérifiées par Ansible** : elles changent à
  chaque recréation. Acceptable car le réseau n'existe qu'à l'intérieur de la VM.
- **Voix non chiffrée** : seule la signalisation est en TLS ; SRTP fait partie des
  travaux complémentaires.
- **Asterisk 20.6 du paquet Ubuntu** : ce n'est pas la dernière version
  corrective d'Asterisk 20 ; en production il faudrait suivre les mises à jour
  de sécurité de près.
- **Certificat lié à l'IP de la VM** : si l'IP change, relancer `site.yml`
  (le certificat et la configuration sont regénérés automatiquement).
- **Groupe docker** : l'administrateur est ajouté au groupe docker pour la
  démonstration, ce qui équivaut à des droits root sur la VM.
- **Mot de passe Vault dans un fichier** (`~/.toip/vault_pass`, droits 600) :
  pratique, mais toute personne root sur la VM peut le lire.
