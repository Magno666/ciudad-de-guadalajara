class_name GiroTienda
extends Resource
## Un tipo de tienda de la economía y qué fachadas del mapa lo venden
## (nombres de `locales.nombres` en mapa/config_mapa.json).

## "agencia", "taller", "ropa", "gimnasio", "fonda".
@export var tipo: String = ""
## Lo que dice el aviso: «E · Entrar: <nombre>». Genérico, sin marcas.
@export var nombre: String = ""
@export var giros: PackedStringArray = PackedStringArray()
@export var color: Color = Color(0.3, 0.8, 0.4)
@export var a_pie: bool = true
@export var en_carro: bool = false
## Texto del aviso si llegas de la forma que no se puede («Trae un carro»).
@export var texto_no_se_puede: String = ""
