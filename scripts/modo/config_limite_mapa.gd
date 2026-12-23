class_name ConfigLimiteMapa
extends Resource
## Límite del mapa de la VERSIÓN PÚBLICA (feature "publico"):
## recursos/modos/limite_publico.tres. Ver scripts/modo/limite_mapa.gd.

## Centro (coordenadas reales del mapa, m: x = este, z = sur). La Catedral.
@export var centro_xz := Vector2(-14.3, -30.6)
## Radio jugable (m). Ciudad no pide cuadros que queden todos fuera.
@export var radio_m := 8000.0
## A cuántos metros del borde empieza el aviso.
@export var margen_aviso_m := 150.0
## Cuánto se le regresa hacia adentro al tocar el borde (m).
@export var rebote_m := 4.0
@export var texto_aviso := "Te acercas al fin del mapa público"
@export var texto_fin := "FIN DEL MAPA PÚBLICO"
@export var detalle_tren := "Fuera del mapa público"
@export var color := Color(1, 0.55, 0.3)
@export var letra := 0.034
