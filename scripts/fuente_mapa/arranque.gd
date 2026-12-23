extends Control
## Escena de arranque de la WEB y del demo de escritorio con mapa por HTTP
## (project.godot: run/main_scene.web y run/main_scene.mapa_http).
## Con el mapa remoto (FuenteMapa) baja primero los cuadros alrededor de la
## aparición (escena + relieve + intermedio) y después abre Mundo.tscn, así
## todo lo que en Mundo pregunta la altura del piso al arrancar ya la tiene.
## Con el mapa local (escritorio) pasa directo a Mundo.

const MUNDO := "res://escenas/Mundo.tscn"

@onready var _texto: Label = $Texto
@onready var _barra: ProgressBar = $Barra

var _archivos: Array[String] = []
var _prioridad := {}   # ruta -> prioridad (distancia en cuadros)
var _t0 := 0


func _ready() -> void:
	SubidorPruebas.instalar(self)  # solo en /pruebas/<token>/ (docs/pruebas_web.md)
	if not FuenteMapa.remota():
		get_tree().change_scene_to_file.call_deferred(MUNDO)
		return
	_t0 = Time.get_ticks_msec()
	var ind: Dictionary = FuenteMapa.leer_indice("res://mapa/cuadros/indice.json")
	var tam := float(ind["tamano_cuadro_m"])
	var centro := Vector2i(floori(float(ind["aparicion"][0]) / tam), floori(float(ind["aparicion"][1]) / tam))
	var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://mapa/config_mapa.json"))
	var radio := int(cfg["streaming"]["radio_carga_cuadros"])
	if PerfilCelular.activo():  # el cel abre con 3×3 (su vista carga radio 1)
		radio = mini(radio, PerfilCelular.config().radio_arranque)
	var existen := {}
	for par in ind["cuadros"]:
		var k := Vector2i(int(par[0]), int(par[1]))
		if maxi(absi(k.x - centro.x), absi(k.y - centro.y)) <= radio:
			existen[k] = true
	for k: Vector2i in existen:
		var d := maxi(absi(k.x - centro.x), absi(k.y - centro.y))
		for r in FuenteMapa.archivos_cuadro(k):
			_archivos.append(r)
			_prioridad[r] = float(d)
	_barra.max_value = maxi(1, _archivos.size())


func _process(_delta: float) -> void:
	if _archivos.is_empty():
		return
	var listos := 0
	for r in _archivos:
		if FuenteMapa.pedir(r, _prioridad[r]) != FuenteMapa.BAJANDO:
			listos += 1
	_barra.value = listos
	_texto.text = "Cargando la ciudad…  %d / %d  (%.1f MB)" % [listos, _archivos.size(),
		FuenteMapa.bytes_bajados / 1048576.0]
	if listos == _archivos.size():
		print("Arranque: %d archivos del mapa en %d ms (%.2f MB)" % [listos,
			Time.get_ticks_msec() - _t0, FuenteMapa.bytes_bajados / 1048576.0])
		if FuenteMapa.cifrado():
			print("Arranque: " + FuenteMapa.resumen_descifrado())
		_archivos.clear()
		get_tree().change_scene_to_file.call_deferred(MUNDO)
