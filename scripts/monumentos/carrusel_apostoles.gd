extends MeshInstance3D
## Carrusel de los 12 apóstoles del reloj del Templo Expiatorio (pieza móvil que
## hornea scripts/herramientas/hornear_monumentos.gd desde el modelo
## scripts/monumentos/modelos/expiatorio.gd). Las figuras van en un anillo cuyo
## centro está en la cara de la torre: la mitad de atrás queda dentro del muro y
## la de enfrente asoma en el balcón bajo la carátula, así que al girar salen por
## un lado y entran por el otro, como el de verdad.
## Gira una vuelta completa al dar la hora en punto con el reloj del juego (nodo
## Cielo, grupo "cielo"); sin Cielo usa el reloj de la compu.

## Horas en que sale el carrusel (vacío = todas). El reloj real: 9, 12 y 18.
@export var horas: PackedInt32Array = []
## Minutos del juego que dura la vuelta.
@export var minutos_vuelta := 6.0

var _cielo: Node
var _buscado := false
var _base := Basis.IDENTITY


func _ready() -> void:
	_base = basis


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	if not _buscado:
		_buscado = true
		_cielo = get_tree().get_first_node_in_group("cielo")
	var h: float
	if is_instance_valid(_cielo):
		h = float(_cielo.get("hora"))
	else:
		var t := Time.get_time_dict_from_system()
		h = t["hour"] + t["minute"] / 60.0 + t["second"] / 3600.0
	var entera := int(floor(h))
	var minutos := (h - entera) * 60.0
	var giro := 0.0
	if minutos < minutos_vuelta and (horas.is_empty() or horas.has(entera)):
		giro = smoothstep(0.0, 1.0, minutos / minutos_vuelta) * TAU
	basis = _base * Basis(Vector3.UP, giro)
