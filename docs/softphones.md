# Configurer les softphones

Les postes se connectent à Asterisk en **SIP sur TLS** (port 5061). Il faut :

- l'**adresse IP de la VM** (affichée au début de `site.yml`, ou `ip -4 addr show` sur la VM) ;
- le **numéro du poste** (dans `inventory/group_vars/all/postes.yml`) ;
- son **mot de passe SIP**, généré automatiquement sur la VM :

```bash
cat ~/.toip/postes/poste_1001
```

## Linphone (poste 1001)

1. Installer Linphone pour Windows : <https://www.linphone.org>.
   Sous Windows 11, le **Contrôle intelligent des applications** peut bloquer
   `linphone.exe` (éditeur non vérifié) : le désactiver dans *Sécurité Windows >
   Contrôle des applications et du navigateur*, ou utiliser un autre poste.
2. Au premier lancement, choisir **« Compte SIP tiers »** (et pas l'écran
   « Connexion », qui sert aux comptes linphone.org).
3. Renseigner :

| Champ | Valeur |
|---|---|
| Nom d'utilisateur | `1001` |
| Mot de passe | contenu de `~/.toip/postes/poste_1001` |
| Domaine | IP de la VM, par exemple `192.168.1.47` |
| Nom d'affichage | `Accueil` |
| Transport | **TLS** |

4. Laisser le **chiffrement des médias à « Aucun »** (le chiffrement de la voix,
   SRTP, fait partie des travaux complémentaires).

### Faire confiance à notre CA

Linphone vérifie le certificat du serveur avec sa propre liste d'autorités. Tant
que notre CA n'y est pas, l'enregistrement échoue (« Erreur durant la
connexion ») et son journal (`%LOCALAPPDATA%\linphone\logs\linphone1.log`)
indique `Found certificate depth=[1], flags=[not-trusted]` puis
`SSL handshake failed : X509 - Certificate verification failed`.

1. Copier le certificat de la CA dans le dossier de Linphone, depuis l'invite de
   commandes Windows (`cmd`) :

   ```bat
   scp ton_utilisateur@IP_DE_LA_VM:.toip/pki/ca.crt %LOCALAPPDATA%\linphone\toip-ca.crt
   ```

2. **Quitter complètement Linphone** (icône près de l'horloge > *Quitter*) et ne
   pas le relancer avant l'étape 3 : s'il tourne, il réécrit sa configuration et
   annule la modification.
3. Dans `%LOCALAPPDATA%\linphone\linphonerc`, section `[sip]`, **remplacer** la
   ligne `root_ca=` existante (qui pointe vers la liste fournie avec Linphone) par :

   ```ini
   root_ca=C:/Users/TON_NOM/AppData/Local/linphone/toip-ca.crt
   ```

4. Relancer Linphone et créer le compte : il passe au vert. La connexion est
   alors chiffrée **et** authentifiée : Linphone a vérifié que le certificat est
   signé par notre CA et qu'il contient bien l'adresse IP de la VM.

Si l'enregistrement échoue quand même avec une erreur TLS / certificat, on peut,
**pour un test en laboratoire seulement**, désactiver la vérification (même
section `[sip]`) :

```ini
verify_server_certs=0
```

(La communication reste chiffrée, mais Linphone ne vérifie plus qu'il parle bien
à notre serveur : à ne pas faire en production.)

## Second poste sur le même PC : MicroSIP (poste 1002)

Linphone ne lance qu'une seule instance. Pour un second poste sur le même PC,
utiliser **MicroSIP** (<https://www.microsip.org>) :
*Menu → Ajouter un compte* :

| Champ | Valeur |
|---|---|
| Serveur SIP | IP de la VM |
| Nom d'utilisateur | `1002` |
| Domaine | IP de la VM |
| Identifiant (login) | `1002` |
| Mot de passe | contenu de `~/.toip/postes/poste_1002` |
| Transport | **TLS** |
| Chiffrement des médias (SRTP) | désactivé |

Un smartphone fonctionne aussi, à deux conditions : être sur le **même réseau**
que la VM (même Wi-Fi, ou un VPN), et utiliser le **secours UDP** décrit plus bas,
car Linphone sur mobile n'utilise que sa propre liste d'autorités et ne permet pas
d'y ajouter notre CA.

## Vérifier

- Sur la VM : `docker exec ct-asterisk asterisk -rx "pjsip show contacts"` doit
  lister les postes enregistrés (état `Avail`).
- Composer **600** : test d'écho (on s'entend soi-même avec un léger décalage).
- Composer **1002** depuis 1001 : le second poste sonne.
- Après l'appel, la ligne apparaît dans la base des appels :

```bash
docker exec ct-db mariadb toip -e "SELECT calldate, src, dst, disposition, billsec FROM cdr ORDER BY id DESC LIMIT 5;"
```

## Secours sans TLS

Si aucun softphone n'accepte le TLS, on peut activer temporairement un transport
SIP non chiffré en UDP. Une seule variable, dans `inventory/group_vars/all/main.yml` :

```yaml
toip_sip_udp_enabled: true
```

puis relancer `site.yml` **en entier** : Docker publie le port `5060/udp`, le
pare-feu de CT-asterisk l'ouvre et Asterisk ajoute un transport UDP. Comme les
ports publiés changent, CT-asterisk est recréé et entièrement réinstallé par le
playbook. Dans le softphone, choisir alors le transport UDP.

C'est une solution de dépannage : la signalisation circule en clair (le mot de
passe, lui, reste protégé par le mécanisme « digest » de SIP).
