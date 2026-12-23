class_name ConfigArbolesOsm
extends Resource
## Árboles de OSM (parques, plazas, camellones) con el árbol realista
## (scripts/props/arboles_osm.gd). Recurso: recursos/props/reales/config_arboles_osm.tres.

## Malla del árbol (impostor de cuadros cruzados, la misma de los Mob_arbol de banqueta).
@export var malla: Mesh
## Alto (m) de la malla tal cual; se escala al alto de cada árbol del mapa.
@export var alto_malla: float = 6.0
## Multiplica el alto del mapa (los rombos medían su alto total con tronco).
@export var escala_alto: float = 1.0
## Ancho contra el de la foto (la jacaranda es 10 × 6 m: más ancha que alta;
## en parques con árboles cada 9 m se enciman demasiado).
@export var escala_ancho: float = 0.65
## Variación al azar del tamaño (± fracción) y del ancho contra el alto.
@export var variacion_tamano: float = 0.15
@export var variacion_ancho: float = 0.12
## Tinte por árbol (multiplica la foto): de `tinte_a` a `tinte_b` al azar.
@export var tinte_a: Color = Color(0.92, 1.0, 0.9)
@export var tinte_b: Color = Color(1.08, 1.04, 0.95)
## Distancia de dibujo (m) de la MultiMesh de árboles de cada cuadro (también la
## de los Mob_arbol de banqueta); Vista la multiplica por factor_mobiliario (0.6
## en el preset bajo). Godot la mide para toda la MultiMesh del cuadro de 250 m, no
## por árbol: con los 108 m de antes se apagaban árboles junto a la cámara. Con
## 350 × 0.6 = 210 m (> 177 m, del centro a la esquina de un cuadro) ya no.
## 0 = siempre que el cuadro esté cargado (más draw calls).
@export var distancia_visible: float = 350.0
@export var con_sombra: bool = true
## No plantar árboles (de OSM ni los de banqueta horneados) cuya base cae en el
## arroyo vehicular de una calle (ArroyoCalles; docs/arboles_calle.md). Para
## comparar en pruebas: --arboles-en-calle lo apaga.
@export var quitar_en_calle: bool = true
## También el mobiliario horneado (Mob_poste, semáforo, bote, banca, puesto) que
## cae en el arroyo: se esconde, y los puestos se mueven a la orilla de la
## banqueta (MobiliarioArroyo, docs/props_arroyo.md). `--props-en-calle` lo apaga.
@export var quitar_mobiliario_en_calle: bool = true
