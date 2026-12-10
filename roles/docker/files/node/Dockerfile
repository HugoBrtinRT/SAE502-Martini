# Image de base des 4 conteneurs du projet (CT-asterisk, CT-db, CT-backup, CT-test)
#
# Elle ne contient que le strict nécessaire pour qu'Ansible puisse les gérer :
# SSH, Python, sudo et supervisord (qui lance les services dans le conteneur).
# Les services (Asterisk, MariaDB, fail2ban...) sont installés ensuite par les
# rôles Ansible, pas dans l'image.
#
# Construite automatiquement par le rôle docker (module docker_image_build).
FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive \
    LANG=C.UTF-8

# apt ne doit démarrer aucun service pendant les installations :
# dans un conteneur, c'est supervisord qui lance les services.
COPY policy-rc.d /usr/sbin/policy-rc.d

RUN chmod 0755 /usr/sbin/policy-rc.d \
 && apt-get update \
 && apt-get install -y --no-install-recommends \
      openssh-server python3 python3-apt sudo supervisor nftables \
      ca-certificates tzdata iproute2 iputils-ping procps less \
 && rm -rf /var/lib/apt/lists/* \
 && rm -f /etc/nftables.conf /etc/ssh/ssh_host_*

# Compte « ansible » : connexion SSH par clé uniquement (aucun mot de passe),
# droits d'administration via sudo pour les tâches « become ».
# La clé publique autorisée est montée en lecture seule par Docker Compose.
RUN useradd --create-home --shell /bin/bash ansible \
 && echo 'ansible ALL=(ALL) NOPASSWD: ALL' > /etc/sudoers.d/ansible \
 && chmod 0440 /etc/sudoers.d/ansible \
 && sed -ri 's/^session\s+required\s+pam_loginuid\.so/session optional pam_loginuid.so/' /etc/pam.d/sshd

COPY sshd-image.conf /etc/ssh/sshd_config.d/00-image.conf
COPY supervisord.conf /etc/supervisor/supervisord.conf
COPY sshd-supervisor.conf /etc/supervisor/conf.d/sshd.conf
COPY entrypoint.sh /usr/local/sbin/entrypoint.sh
RUN chmod 0755 /usr/local/sbin/entrypoint.sh

EXPOSE 22

# Conteneur « sain » si tous les programmes lancés par supervisord tournent
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
  CMD supervisorctl status > /dev/null || exit 1

ENTRYPOINT ["/usr/local/sbin/entrypoint.sh"]
