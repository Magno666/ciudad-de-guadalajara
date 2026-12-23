class_name ConfigHorneadoReales
extends Resource
## Parámetros de scripts/herramientas/hornear_carros_reales.gd (carros realistas).
## El recurso del proyecto es recursos/vehiculos/reales/horneado_reales.tres.

## Un ConfigCarroReal por tipo de carro.
@export var modelos: Array[ConfigCarroReal] = []
## Carpeta con los GLB descargados (fuera del repo; ver recursos/vehiculos/reales/LEEME.md).
@export var dir_fuentes: String = ""
## Aquí van <tipo>.tscn, <tipo>_atlas.png y <tipo>_material.tres.
@export_dir var dir_destino: String = "res://escenas/vehiculos/modelos/reales"
@export_dir var dir_texturas: String = "res://recursos/vehiculos/reales"
@export var shader: Shader
## Placa genérica (sin letras de un estado real) para tapar las del modelo.
@export_file("*.png") var placa: String = ""

@export_group("Atlas")
@export var tam_atlas: int = 1024
## Lado máximo de cada textura del modelo dentro del atlas.
@export var tam_textura: int = 512
@export var borde_px: int = 4

@export_group("Material por papel")
@export var rugosidad_pintura: float = 0.28
@export var rugosidad_vidrio: float = 0.06
@export var rugosidad_cromo: float = 0.18
@export var rugosidad_otro: float = 0.7
@export var color_vidrio: Color = Color(0.07, 0.09, 0.1)
@export var color_cromo: Color = Color(0.72, 0.73, 0.74)
@export var color_oscuro: Color = Color(0.04, 0.04, 0.04)

@export_group("LOD (triángulos y distancias)")
## Aviso si la carrocería + llantas de cerca pasa de esto.
@export var tris_cerca_max: int = 16000
## La versión media (llantas fijas) se reduce a esto o menos.
@export var tris_medio_max: int = 3000
## Error máximo permitido al reducir (fracción del tamaño del modelo).
@export var error_medio: float = 0.5
## Rebanadas a lo largo de la versión lejana (≈14 triángulos por rebanada).
@export var rebanadas_lejos: int = 16
@export var lados_llanta_lejos: int = 6
## Lados de las llantas fijas de la versión media.
@export var lados_llanta_medio: int = 14
## Las rebanadas empiezan y acaban a esto (m) de las puntas.
@export var orilla_lejos: float = 0.12
@export var distancia_medio: float = 30.0
@export var distancia_lejos: float = 70.0
@export var distancia_fin: float = 300.0
@export var margen: float = 2.0
