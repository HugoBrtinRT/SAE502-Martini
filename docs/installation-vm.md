# Installation de VM-manager

VM-manager est la seule machine à créer à la main. Elle exécute Ansible et Docker ;
tout le reste (conteneurs, services, configuration) est créé par les playbooks.

## 1. Créer la VM dans VirtualBox

1. Télécharger l'image d'installation **Debian 13 « netinst » amd64** sur
   <https://www.debian.org/distrib/netinst>.
2. VirtualBox → **Nouvelle** :
   - Nom : `VM-manager`, Type : Linux, Version : Debian (64-bit)
   - Image ISO : l'image Debian téléchargée
   - Cocher **« Skip Unattended Installation »** (on fait l'installation nous-mêmes)
3. Matériel : **4096 Mo** de mémoire, **2 processeurs** (4 si possible, c'est plus rapide)
4. Disque dur : **30 Go**, dynamiquement alloué
5. Avant de démarrer : **Configuration → Réseau → Carte 1 → Mode d'accès réseau :
   Accès par pont**, sur la carte réseau réelle du PC (Ethernet ou Wi-Fi).

   La VM obtient ainsi une adresse IP sur le réseau de la maison (par exemple
   `192.168.1.42`), joignable directement par les softphones du PC Windows.

## 2. Installer Debian

Choix importants pendant l'installation :

| Étape | Choix |
|---|---|
| Langue / pays / clavier | Français / France / Français |
| Nom de machine | `vm-manager` (domaine : laisser vide) |
| **Mot de passe root** | **laisser vide** : sudo est alors installé et ton compte peut l'utiliser |
| Utilisateur | ton prénom, avec un mot de passe (ce sera le mot de passe sudo) |
| Partitionnement | assisté, disque entier, tout dans une seule partition |
| Logiciels | **décocher** les environnements de bureau, **cocher** « serveur SSH » et « utilitaires usuels du système » |
| GRUB | oui, sur le disque `/dev/sda` |

Après le redémarrage, se connecter puis noter l'adresse IP de la VM :

```bash
ip -4 addr show
```

Conseil : depuis Windows, il est plus confortable de travailler en SSH (copier-coller) :
`ssh ton_utilisateur@IP_DE_LA_VM` dans PowerShell.

Pour que l'IP ne change pas d'un jour à l'autre, réserver cette adresse dans la
box (bail DHCP fixe) si possible. Si elle change, il suffit de relancer
`site.yml` : le certificat TLS et la configuration d'Asterisk sont regénérés.

## 3. Récupérer le dépôt

Le dépôt GitHub est privé : la VM a besoin d'une clé SSH autorisée sur GitHub.

```bash
sudo apt install -y git
ssh-keygen -t ed25519 -C "vm-manager"        # Entrée à chaque question
cat ~/.ssh/id_ed25519.pub
```

Copier la ligne affichée dans GitHub → *Settings* → *SSH and GPG keys* → *New SSH key*, puis :

```bash
git clone git@github.com:HugoBrtinRT/SAE502-Martini.git
cd SAE502-Martini
```

Cloner le dépôt **dans le dossier personnel** de la VM (pas dans un dossier
partagé VirtualBox) : Ansible ignore `ansible.cfg` dans un dossier accessible en
écriture à tous.

## 4. Préparer Ansible (une seule fois)

```bash
bash scripts/bootstrap.sh
```

Le script installe Ansible (versions figées), demande de **choisir le mot de
passe Ansible Vault** (à retenir) et crée le fichier de secrets chiffré
`inventory/group_vars/all/vault.yml`. Ce fichier peut être commité : il est chiffré.

Ouvrir ensuite un nouveau terminal (ou `source ~/.venvs/toip/bin/activate`).

## 5. Déployer

```bash
ansible-playbook playbooks/site.yml -K
```

`-K` demande le mot de passe sudo de la VM. Le premier déploiement installe
Docker et télécharge les paquets : compter quelques minutes. À la fin, le rôle
`tests` affiche 4 tests réussis.

Pour utiliser `docker` sans `sudo` ensuite, se déconnecter puis se reconnecter
une fois (ajout au groupe `docker`).

## Variante : VM en NAT + réseau privé hôte

Si l'accès par pont ne fonctionne pas (certains réseaux Wi-Fi), configurer
deux cartes : **Carte 1 en NAT** (Internet) et **Carte 2 en « Réseau privé
hôte »** (adresse `192.168.56.x` joignable depuis Windows). L'adresse par défaut
de la VM serait alors celle du NAT (`10.0.2.15`), injoignable depuis Windows :
il faut indiquer l'adresse du réseau privé hôte dans
`inventory/group_vars/all/main.yml` :

```yaml
toip_external_ip: 192.168.56.10   # adresse de la carte 2 (ip -4 addr show)
```
