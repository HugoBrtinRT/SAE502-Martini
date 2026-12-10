# SAÉ 5.02 - Téléphonie IP automatisée

Documentation du déploiement automatisé d'une téléphonie IP (Asterisk, MariaDB,
fail2ban, sauvegardes, tests) avec Ansible et Docker.

Pour démarrer : [installation de la VM](installation-vm.md), puis
`bash scripts/bootstrap.sh` et `ansible-playbook playbooks/site.yml -K`.

```{toctree}
:maxdepth: 2
:caption: Sommaire

installation-vm
architecture
variables
exploitation
softphones
depannage
choix-et-limites
demonstration
```
