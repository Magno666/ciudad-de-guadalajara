class_name ConfigPropsReales
extends Resource
## Parámetros de scripts/herramientas/hornear_props_reales.gd (mobiliario realista).
## El recurso del proyecto es recursos/props/reales/props_reales.tres.

@export var props: Array[ConfigPropReal] = []
## Carpeta con los glTF de Poly Haven (fuera del repo; ver recursos/props/reales/LEEME.md).
@export var dir_fuentes: String = ""
## Aquí van <tipo>.res, props_atlas.png y props_material.tres.
@export_dir var dir_destino: String = "res://recursos/props/reales"
@export var shader: Shader
@export var shader_arbol: Shader
## Tira de fotos del árbol (scripts/herramientas/hornear_arbol_impostor.gd).
@export_file("*.png") var impostor_arbol: String = "res://recursos/props/reales/arbol_impostor.png"
## Vistas en la tira (= cuadros cruzados del impostor).
@export var vistas_arbol: int = 4

@export_group("Atlas")
@export var tam_atlas: int = 2048
@export var tam_textura: int = 512
@export var borde_px: int = 4
@export var error_reduccion: float = 0.5
@export var rugosidad: float = 0.8
@export var rugosidad_metal: float = 0.45
