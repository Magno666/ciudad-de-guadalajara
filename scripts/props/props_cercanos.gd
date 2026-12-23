class_name PropsCercanos
extends Node3D
## Mobiliario realista (docs/modelos_reales.md).
## - En cada cuadro que carga, la malla low-poly de las MultiMesh Mob_<tipo> se
##   cambia por la versión lejana reducida del modelo realista (mismo atlas).
## - Cerca de la cámara arma, por tipo, una MultiMesh con el modelo realista
##   completo (de cerca) con las instancias de los cuadros a menos de
##   radio + 1.5 × paso. Se rearma solo al moverse la cámara `paso` metros.
## - El cambio entre una y otra lo hace el shader por instancia (props_real.gdshader):
##   la de cerca se aplasta fuera del radio y la lejana dentro. Aquí solo se le
##   pone `centro` (la cámara) a los materiales cada cuadro.
## Parámetros en recursos/props/reales/config_props_cercanos.tres.

@export var ciudad: Ciudad
@export var config: ConfigPropsCercanos

var _cuadros := {}      # Vector2i -> {tipo: MultiMeshInstance3D}
var _cerca := {}        # tipo -> MultiMeshInstance3D (coordenadas globales)
var _ultimo := Vector3(INF, INF, INF)
var _sucio := true
var instancias_cerca := 0   ## medición


func _ready() -> void:
	if ciudad == null or config == null:
		set_process(false)
		return
	for tipo: String in config.mallas:
		if not config.mallas_lejos.has(tipo):
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = config.mallas[tipo]
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Cerca_" + tipo
		mmi.top_level = true
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if tipo in config.con_sombra \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		_cerca[tipo] = mmi
	for mat in config.materiales:
		if mat:
			mat.set_shader_parameter("radio", config.radio)
	add_to_group("preparar_cuadros_ajenos")
	ciudad.cuadro_cargado.connect(_al_cargar)
	ciudad.cuadro_descargado.connect(_al_descargar)
	ciudad.origen_movido.connect(func(_d: Vector3) -> void: _sucio = true)
	var actuales := ciudad.cuadros_actuales()
	for k: Vector2i in actuales:
		_al_cargar(k, actuales[k])


## Cuadros de otro mundo (la ventanita EN VIVO de Streaming arma su propio mini
## mundo con los mismos .scn): sin esto sus Mob_* se quedan con la malla low-poly
## del generador (árboles de rombo, postes de caja). Solo se cambia la malla a la
## lejana; ahí no hay versión de cerca. Lo llama streaming.gd por el grupo
## "preparar_cuadros_ajenos".
func preparar_ajeno(_k: Vector2i, nodo: Node3D) -> void:
	for hijo in nodo.get_children():
		if hijo is MultiMeshInstance3D and hijo.name.begins_with("Mob_"):
			var tipo := String(hijo.name).substr(4)
			if config.mallas_lejos.has(tipo):
				(hijo as MultiMeshInstance3D).multimesh.mesh = config.mallas_lejos[tipo]


func _al_cargar(k: Vector2i, nodo: Node3D) -> void:
	var tipos := {}
	for hijo in nodo.get_children():
		if hijo is MultiMeshInstance3D and hijo.name.begins_with("Mob_"):
			var tipo := String(hijo.name).substr(4)
			if not config.mallas_lejos.has(tipo):
				continue
			var mmi := hijo as MultiMeshInstance3D
			# La MultiMesh viene de la escena del cuadro en caché: cambiarle la
			# malla es idempotente y no hace falta devolverla.
			mmi.multimesh.mesh = config.mallas_lejos[tipo]
			tipos[tipo] = mmi
	_cuadros[k] = tipos
	_sucio = true


func _al_descargar(k: Vector2i) -> void:
	_cuadros.erase(k)
	_sucio = true


## Volver a armar las de cerca en el siguiente cuadro (ColisionesCercanas tumbó
## un mueble y escondió su instancia en la MultiMesh del cuadro).
func refrescar() -> void:
	_sucio = true


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := cam.global_position
	for mat in config.materiales:
		if mat:
			mat.set_shader_parameter("centro", p)
	if _sucio or Vector2(p.x - _ultimo.x, p.z - _ultimo.z).length() > config.paso:
		_rearmar(p)


func _rearmar(p: Vector3) -> void:
	_ultimo = p
	_sucio = false
	var alcance := config.radio + config.paso * 1.5
	var alcance2 := alcance * alcance
	var listas := {}
	for tipo: String in _cerca:
		listas[tipo] = []
	for k: Vector2i in _cuadros:
		var tipos: Dictionary = _cuadros[k]
		for tipo: String in tipos:
			if not listas.has(tipo):
				continue
			var mmi: MultiMeshInstance3D = tipos[tipo]
			if not is_instance_valid(mmi):
				continue
			var xf := mmi.global_transform
			# Descarte rápido por la caja de la MultiMesh (el cuadro entero).
			var caja := xf * mmi.multimesh.get_aabb()
			var cerca_caja := Vector2(clampf(p.x, caja.position.x, caja.end.x), clampf(p.z, caja.position.z, caja.end.z))
			if cerca_caja.distance_squared_to(Vector2(p.x, p.z)) > alcance2:
				continue
			var mm := mmi.multimesh
			var lista: Array = listas[tipo]
			for i in mm.instance_count:
				var t := xf * mm.get_instance_transform(i)
				var dx := t.origin.x - p.x
				var dz := t.origin.z - p.z
				if dx * dx + dz * dz <= alcance2:
					lista.append(t)
	instancias_cerca = 0
	for tipo: String in _cerca:
		var lista: Array = listas[tipo]
		var mm: MultiMesh = _cerca[tipo].multimesh
		mm.instance_count = lista.size()
		for i in lista.size():
			mm.set_instance_transform(i, lista[i])
		instancias_cerca += lista.size()
