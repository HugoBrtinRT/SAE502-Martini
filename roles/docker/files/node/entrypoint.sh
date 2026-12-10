#!/bin/sh
# Point d'entrée des conteneurs du projet ToIP.
set -eu

# Clés d'hôte SSH propres à chaque conteneur, créées au premier démarrage
# (elles ne sont pas dans l'image : sinon tous les conteneurs auraient les mêmes).
ssh-keygen -A
mkdir -p /run/sshd

# Pare-feu : si Ansible l'a déjà déployé, on le réapplique à chaque démarrage
# (les règles nftables ne survivent pas à un redémarrage du conteneur).
if [ -f /etc/nftables.conf ]; then
    nft -f /etc/nftables.conf || echo "ATTENTION : règles nftables non appliquées" >&2
fi

# supervisord devient le processus principal et lance les services.
exec /usr/bin/supervisord -n -c /etc/supervisor/supervisord.conf
