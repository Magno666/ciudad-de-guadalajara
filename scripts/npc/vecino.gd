extends Node3D

@export var ciudad: Ciudad
@export var jugador: Node3D
@export var referencia_mapa: Vector3
@export var radio_banqueta_m: float = 35.0
@export var margen_esquina_m: float = 1.2
@export var radio_saludo_m: float = 4.5
@export var margen_reactivar_m: float = 0.65
@export var velocidad_giro: float = 5.0
@export var nombre_visible: String
@export var frases: PackedStringArray

## Avisa cuando ya quedó parado sobre la banqueta (lo usa scripts/streaming/).
signal colocado(posicion_global: Vector3)

@onready var _saludo: Label3D = $Saludo

## Última frase que dijo (la muestra la mecánica de streaming).
var ultima_frase := ""

var _cuadro: Vector2i
var _colocado := false
var _siguiente_frase := 0


func _ready() -> void:
	if ciudad == null or jugador == null:
		set_process(false)
		return
	hide()
	set_process(false)
	ciudad.cuadro_cargado.connect(_al_cargar_cuadro)
	ciudad.cuadro_descargado.connect(_al_descargar_cuadro)
	ciudad.origen_movido.connect(_al_recentrar)
	_ubicar.call_deferred()


func _ubicar() -> void:
	if _colocado:
		return
	var referencia := ciudad.a_escena(referencia_mapa)
	var mejor_distancia := radio_banqueta_m * radio_banqueta_m
	var mejor_punto := Vector3.ZERO
	var encontrado := false
	var cuadros := ciudad.cuadros_actuales()
	for clave: Vector2i in cuadros:
		var nodo: Node3D = cuadros[clave]
		var puntos: PackedVector3Array = nodo.get_meta("banquetas", PackedVector3Array())
		var referencia_local := nodo.to_local(referencia)
		for i in range(0, puntos.size() - 1, 2):
			var a := puntos[i]
			var tramo := puntos[i + 1] - a
			var largo := tramo.length()
			if largo <= margen_esquina_m * 2.0:
				continue
			var eje := tramo / largo
			var avance := clampf((referencia_local - a).dot(eje), margen_esquina_m, largo - margen_esquina_m)
			var punto := a + eje * avance
			var distancia := punto.distance_squared_to(referencia_local)
			if distancia < mejor_distancia:
				mejor_distancia = distancia
				mejor_punto = nodo.to_global(punto)
				_cuadro = clave
				encontrado = true
	if encontrado:
		mejor_punto.y = ciudad.altura_escena(mejor_punto) + 0.26  # banqueta sobre el relieve
		global_position = mejor_punto
		var hacia_jugador := jugador.global_position - global_position
		rotation.y = atan2(hacia_jugador.x, hacia_jugador.z)
		_colocado = true
		show()
		set_process(true)
		colocado.emit(global_position)


## Lo manda a otra posición REAL (Ciudad.a_real); se para en la banqueta más
## cercana a menos de `radio_m` en cuanto su cuadro esté cargado.
func mover_a(referencia_real: Vector3, radio_m: float) -> void:
	referencia_mapa = referencia_real
	radio_banqueta_m = radio_m
	_colocado = false
	_saludo.hide()
	hide()
	set_process(false)
	_ubicar.call_deferred()


func esta_colocado() -> bool:
	return _colocado


func _al_cargar_cuadro(_clave: Vector2i, _nodo: Node3D) -> void:
	if not _colocado:
		_ubicar.call_deferred()


func _al_descargar_cuadro(clave: Vector2i) -> void:
	if _colocado and clave == _cuadro:
		_colocado = false
		_saludo.hide()
		hide()
		set_process(false)
		_ubicar.call_deferred()


func _al_recentrar(desplazamiento: Vector3) -> void:
	if _colocado:
		global_position -= desplazamiento


func _process(delta: float) -> void:
	var hacia_jugador := jugador.global_position - global_position
	var distancia := hacia_jugador.length()
	if _saludo.visible:
		if distancia > radio_saludo_m + margen_reactivar_m:
			_saludo.hide()
	elif distancia <= radio_saludo_m and not frases.is_empty():
		ultima_frase = frases[_siguiente_frase]
		_saludo.text = "%s\n%s" % [nombre_visible, ultima_frase]
		_saludo.show()
		_siguiente_frase = (_siguiente_frase + 1) % frases.size()
	if distancia <= radio_saludo_m * 2.0:
		var angulo := atan2(hacia_jugador.x, hacia_jugador.z)
		rotation.y = lerp_angle(rotation.y, angulo, 1.0 - exp(-velocidad_giro * delta))
