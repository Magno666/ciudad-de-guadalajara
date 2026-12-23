class_name LugaresStreaming
extends Resource
## Lugares PÚBLICOS donde Vecino puede "abrir directo" (plazas, parques,
## filas de locales, esquinas de avenida y unos curados del Centro).
## Lo genera scripts/streaming/generar_lugares.py a partir del mapa; las
## posiciones son REALES (metros, origen = Catedral; usar Ciudad.a_escena()).
## Regla: solo lugares públicos, nada de casas/domicilios de nadie.

@export var posiciones: PackedVector3Array
@export var tipos: PackedStringArray      ## parque | plaza | locales | esquina
@export var pistas: PackedStringArray     ## texto de la pista (inventado)
@export var calles: PackedStringArray     ## nombre de la calle cercana ("" si no hay)


func cantidad() -> int:
	return posiciones.size()
