# Configuration Sphinx de la documentation du projet ToIP.
# Génération :  pip install -r docs/requirements.txt
#               sphinx-build -b html docs docs/_build/html
project = "SAÉ 5.02 - Téléphonie IP automatisée"
author = "Hugo Bertin"
language = "fr"

# Les pages sont écrites en Markdown (lisibles aussi directement sur GitHub)
extensions = ["myst_parser"]
source_suffix = {".md": "markdown"}
myst_heading_anchors = 3

exclude_patterns = ["_build"]
html_theme = "alabaster"
html_title = project
