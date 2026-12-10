#!/bin/sh
# Empêche apt de démarrer les services pendant l'installation des paquets :
# dans les conteneurs du projet, c'est supervisord qui lance les services.
exit 101
