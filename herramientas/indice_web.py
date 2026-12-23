#!/usr/bin/env python3
"""Arma mapa/web/indice.json: el índice reducido que lleva el .pck de la WEB.

La web no lleva los cuadros (los baja por HTTP, ver docs/mapa_web.md), solo
este índice: qué cuadros existen, cuáles tienen intermedio, los parámetros del
relieve y una "version" (huella de los índices originales) que va en la URL de
cada descarga para que la caché del navegador no mezcle mapas.
Lo llama herramientas/publicar_web.sh. Solo LEE mapa/cuadros, relieve,
intermedio y silueta; escribe mapa/web/indice.json (ignorado en git).
"""
import hashlib
import json
import os
import sys

raiz = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
mapa = os.path.join(raiz, "mapa")


def leer(rel):
    with open(os.path.join(mapa, rel), "rb") as f:
        return f.read()


huella = hashlib.md5()
for rel in ("cuadros/indice.json", "relieve/indice.json", "intermedio/indice.json", "silueta/indice.json"):
    huella.update(hashlib.md5(leer(rel)).digest())

cuadros = json.loads(leer("cuadros/indice.json"))
relieve = json.loads(leer("relieve/indice.json"))
intermedio = json.loads(leer("intermedio/indice.json"))


def plano(pares):
    lista = []
    for p in pares:
        lista += [int(p[0]), int(p[1])]
    return lista


salida = {
    "_nota": "Índice reducido de la web (herramientas/indice_web.py). cuadros/intermedio = [i0, j0, i1, j1, ...]",
    "version": huella.hexdigest()[:12],
    "aparicion": cuadros["aparicion"],
    "tamano_cuadro_m": cuadros["tamano_cuadro_m"],
    "cuadros": plano(cuadros["cuadros"]),
    "intermedio": plano(intermedio["cuadros"]),
    "relieve": {k: v for k, v in relieve.items() if k != "cuadros"},
}
os.makedirs(os.path.join(mapa, "web"), exist_ok=True)
destino = os.path.join(mapa, "web", "indice.json")
with open(destino + ".tmp", "w") as f:
    json.dump(salida, f, separators=(",", ":"), ensure_ascii=False)
os.replace(destino + ".tmp", destino)
print("mapa/web/indice.json: versión %s, %d cuadros, %d con intermedio, %.0f KB" % (
    salida["version"], len(salida["cuadros"]) // 2, len(salida["intermedio"]) // 2,
    os.path.getsize(destino) / 1024))
