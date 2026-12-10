#!/usr/bin/env bash
# ==========================================================================
#  Préparation de VM-manager (à lancer une seule fois, depuis le dépôt) :
#      bash scripts/bootstrap.sh
#
#  1. installe les paquets système nécessaires à Ansible
#  2. installe Ansible (versions figées de requirements.txt) dans ~/.venvs/toip
#  3. crée ~/.toip (secrets locaux, hors Git) et le mot de passe Ansible Vault
#  4. crée inventory/group_vars/all/vault.yml (mots de passe aléatoires, chiffré)
#
#  Le script peut être relancé : il ne refait que ce qui manque.
# ==========================================================================
set -euo pipefail

DEPOT="$(cd "$(dirname "$0")/.." && pwd)"
VENV="$HOME/.venvs/toip"
LOCAL="$HOME/.toip"
VAULT_PASS="$LOCAL/vault_pass"
VAULT_FILE="$DEPOT/inventory/group_vars/all/vault.yml"

if [ "$(id -u)" -eq 0 ]; then
    echo "Lancer ce script avec ton utilisateur normal (pas root, pas sudo)." >&2
    exit 1
fi

echo "==> 1/4 Paquets système (sudo demandera ton mot de passe)"
sudo apt-get update -q
sudo apt-get install -y -q python3-venv python3-apt python3-debian \
    python3-cryptography git openssl openssh-client

echo "==> 2/4 Ansible dans $VENV"
if [ ! -x "$VENV/bin/python" ]; then
    python3 -m venv "$VENV"
fi
"$VENV/bin/pip" install -q --upgrade pip
"$VENV/bin/pip" install -q -r "$DEPOT/requirements.txt"
if ! grep -q "$VENV/bin/activate" "$HOME/.bashrc" 2>/dev/null; then
    echo "source $VENV/bin/activate" >> "$HOME/.bashrc"
fi

echo "==> 3/4 Dossier local $LOCAL et mot de passe Ansible Vault"
install -d -m 700 "$LOCAL"
if [ ! -s "$VAULT_PASS" ]; then
    read -r -s -p "Choisis le mot de passe Ansible Vault (à retenir !) : " MDP; echo
    read -r -s -p "Confirme-le : " MDP2; echo
    if [ -z "$MDP" ] || [ "$MDP" != "$MDP2" ]; then
        echo "Mots de passe vides ou différents : recommence." >&2
        exit 1
    fi
    ( umask 077; printf '%s\n' "$MDP" > "$VAULT_PASS" )
fi

echo "==> 4/4 Fichier des secrets chiffré ($VAULT_FILE)"
if [ ! -f "$VAULT_FILE" ]; then
    ( umask 077
      cat > "$VAULT_FILE" <<EOF
---
# Secrets du projet ToIP - fichier chiffré par Ansible Vault
# Lecture : ansible-vault view inventory/group_vars/all/vault.yml
# Édition : ansible-vault edit inventory/group_vars/all/vault.yml
vault_db_asterisk_password: "$(openssl rand -hex 24)"
vault_pki_ca_passphrase: "$(openssl rand -hex 24)"
EOF
    )
    (cd "$DEPOT" && "$VENV/bin/ansible-vault" encrypt "$VAULT_FILE")
else
    echo "    déjà présent : conservé"
fi

cat <<EOF

Préparation terminée.
Ouvre un nouveau terminal (ou tape : source $VENV/bin/activate), puis :
    cd $DEPOT
    ansible-playbook playbooks/site.yml -K
EOF
