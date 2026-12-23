class_name ConfigHorneadoCarros
extends Resource
## Parámetros del horneado de modelos de carro (scripts/herramientas/hornear_carros.gd).
## El recurso del proyecto es recursos/vehiculos/horneado_carros.tres.

## Modelos a hornear: <dir_fuente>/<nombre>.tscn → <dir_destino>/<nombre>.tscn
@export var modelos: PackedStringArray = ["compacto", "sedan", "taxi", "pickup", "patrulla", "combi"]
@export_dir var dir_fuente: String = "res://escenas/vehiculos/modelos/fuente"
@export_dir var dir_destino: String = "res://escenas/vehiculos/modelos"
## Shader del material único (pintura por uniforme, colores por vértice, calcas).
@export var shader: Shader

@export_group("Distancias (m)")
## Hasta aquí: carrocería completa + 4 llantas que giran (5 draw calls).
@export var distancia_medio: float = 30.0
## De distancia_medio a aquí: carrocería con llantas fijas (1 draw call).
## Más lejos: versión simple, sin piezas chicas (1 draw call, pocas primitivas).
@export var distancia_lejos: float = 70.0
## Más lejos que esto el carro no se dibuja (0 = siempre).
@export var distancia_fin: float = 300.0
## Histéresis al cruzar cada distancia (sin parpadeo al ir y venir).
@export var margen: float = 2.0

@export_group("Versión lejana y sombra")
## Piezas (grupos de triángulos conectados) cuya cara más grande mide menos
## que esto (m²) no van en la versión lejana: letras, espejos, postes (los
## faros y calaveras sí quedan: de lejos se notan).
@export var area_minima_pieza: float = 0.04
## Lados de las llantas de la versión lejana.
@export var lados_llanta_lejos: int = 8
## La sombra la proyecta una malla aparte (la versión lejana, solo sombra):
## 1 draw call por división de sombra en vez de 5.
@export var sombra_aparte: bool = true
