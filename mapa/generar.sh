#!/usr/bin/env bash
# Genera el mapa de la ZMG desde OpenStreetMap, por anillos alrededor del Centro.
# Uso: mapa/generar.sh [radio_km] [opciones de importar_osm.py]
#   mapa/generar.sh 12                                    círculo de 12 km
#   mapa/generar.sh 25 --poligono mapa/zmg_limite.json    25 km recortado a la ZMG
#   mapa/generar.sh --poligono mapa/zmg_limite.json       toda la ZMG (10 municipios)
# Lo bajado de OSM queda en mapa/osm/ (caché); crecer el radio solo baja lo nuevo.
# Los sectores que no cambiaron se reusan del intermedio anterior.
set -euo pipefail
cd "$(dirname "$0")/.."
if [ $# -eq 0 ]; then
  set -- --radio-km 1.5
elif [[ "$1" =~ ^[0-9.]+$ ]]; then
  set -- --radio-km "$@"
fi
python3 mapa/importar_osm.py "$@"
# Plazas mapeadas como relación en OSM (Overpass solo bajó ways): Plaza Tapatía,
# Liberación, Armas… (ver el script).
python3 -I mapa/plazas_relaciones.py
# Vías en túnel bajo una losa de monumento (la Calzada Independencia bajo la
# Plaza Tapatía): van al intermedio como calles (ver el script).
python3 -I mapa/tunel_losa.py
# Relieve real (Copernicus GLO-30) por cuadro en mapa/relieve/ (ver docs/relieve.md).
if [ -f mapa/zmg_limite.json ]; then
  python3 -I mapa/importar_relieve.py --limite mapa/zmg_limite.json
else
  python3 -I mapa/importar_relieve.py
fi
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
# Con renderizador real (no --headless): el servidor "dummy" descarta los
# datos de los MultiMesh del mobiliario al guardar. Sin pantalla, usa xvfb.
if [ -n "${DISPLAY:-}" ]; then
  godot --path . --rendering-driver opengl3 --script res://scripts/herramientas/generar_cuadros.gd
else
  xvfb-run -a -s "-screen 0 640x480x24" godot --path . --rendering-driver opengl3 --script res://scripts/herramientas/generar_cuadros.gd
fi
# Silueta lejana de la ciudad (mapa/silueta/), a partir de los cuadros generados.
godot --headless --path . --script res://scripts/herramientas/generar_silueta.gd
