extends Node3D
## Desfile de los tipos de peatón (escenas/pruebas/PeatonesTipos.tscn): una
## fila por variante, una columna por tipo, todos caminando en su lugar con el
## mismo sistema que peatones.gd (VestuarioPeatones: 9 MultiMesh del cuerpo +
## 2 de accesorios, paleta por persona). Toma una foto, imprime triángulos por
## tipo y los draw calls del cuadro. Argumentos (después de --):
##   --salida=/ruta/foto.png   --filas=2   --de_lado (cámara de 3/4 por detrás)

const M := preload("res://scripts/npc/modelo_vecino.gd")

var config: ConfigPeatones = preload("res://escenas/npc/config_peatones.tres")
var vestuario: VestuarioPeatones
var multis: Array[MultiMesh] = []
var personas: Array[Dictionary] = []
var poses: Array[Transform3D] = []


func _ready() -> void:
	var salida := "user://peatones_tipos.png"
	var n_filas := 2
	var atras := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--salida="):
			salida = arg.trim_prefix("--salida=")
		elif arg.begins_with("--filas="):
			n_filas = int(arg.trim_prefix("--filas="))
		elif arg == "--de_lado":
			atras = true
	poses.resize(M.NUM_PIEZAS)
	vestuario = VestuarioPeatones.new(config)
	var gen := M.new()
	gen.resolucion = config.resolucion_modelo
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--resolucion="):
			gen.resolucion = float(arg.trim_prefix("--resolucion="))
	var piezas := gen.construir_piezas()
	gen.free()
	var extra := AccesoriosPeaton.new()
	var acc: Dictionary = extra.construir_accesorios()
	extra.free()
	var azar := RandomNumberGenerator.new()
	azar.seed = 7
	var tipos := config.tipos.size()
	for f in n_filas:
		for t in tipos:
			var p := {}
			# el tipo t a la fuerza (vestir elige al azar por pesos): se reintenta
			for intento in 200:
				vestuario.vestir(p, azar)
				if p.tipo == t:
					break
			p.pos = Vector3((t - (tipos - 1) * 0.5) * 0.95, 0, -f * 1.6)
			p.fase = azar.randf() * TAU
			personas.append(p)
	_triangulos(piezas, acc)
	for malla in piezas:
		multis.append(_multi(malla))
	multis.append(_multi(acc["torso"]))
	multis.append(_multi(acc["mano"]))
	_escenario(atras, tipos, n_filas)
	# referencia: el modelo completo con su material de color de vértice (como antes)
	var ref := MeshInstance3D.new()
	var g2 := M.new()
	ref.mesh = g2.construir_completo()
	g2.free()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.88
	ref.material_override = mat
	ref.position = Vector3(-(tipos + 1) * 0.5 * 0.95, 0, 0)
	add_child(ref)
	_posar()
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(salida)
	print("desfile: %d tipos x %d filas, draw_calls=%d primitivas=%d objetos=%d -> %s" % [tipos, n_filas,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), salida])
	get_tree().quit()


func _multi(malla: ArrayMesh) -> MultiMesh:
	malla.surface_set_material(0, vestuario.material)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = malla
	mm.instance_count = personas.size()
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	add_child(n)
	return mm


func _posar() -> void:
	var cuantos := [0, 0]
	for i in personas.size():
		var p: Dictionary = personas[i]
		Andar.pose(config.andar, p.fase, config.velocidad, 0.0, 0.0, poses)
		var raiz := Transform3D(Basis.from_scale(p.escala), p.pos)
		for k in M.NUM_PIEZAS:
			multis[k].set_instance_transform(i, raiz * poses[k])
			multis[k].set_instance_custom_data(i, Color(p.fila, 0, 0, 0))
		for g in 2:
			var mascara: int = p.acc_torso if g == 0 else p.acc_mano
			if mascara == 0:
				continue
			var mm := multis[M.NUM_PIEZAS + g]
			var pieza := M.Pieza.TORSO if g == 0 else M.Pieza.ANTEBRAZO_DER
			mm.set_instance_transform(cuantos[g], raiz * poses[pieza])
			mm.set_instance_custom_data(cuantos[g], Color(p.fila, mascara, 0, 0))
			cuantos[g] += 1
	for g in 2:
		multis[M.NUM_PIEZAS + g].visible_instance_count = cuantos[g]


## Triángulos del cuerpo y de cada accesorio (los vértices con UV2.x = bit+1).
func _triangulos(piezas: Array[ArrayMesh], acc: Dictionary) -> void:
	var cuerpo := 0
	for m in piezas:
		cuerpo += _tris(m, -1)
	var por_acc := {}
	for g in ["torso", "mano"]:
		var nombres: Array = AccesoriosPeaton.TORSO if g == "torso" else AccesoriosPeaton.MANO
		for b in nombres.size():
			por_acc[nombres[b]] = _tris(acc[g], b + 1)
	print("triangulos: cuerpo=%d accesorios=%s" % [cuerpo, por_acc])
	for t in config.tipos:
		var extra := 0
		for a in t.accesorios:
			extra += por_acc.get(a, 0)
		print("  tipo %-15s cuerpo+fijos=%d (+%s al azar)" % [t.nombre, cuerpo + extra, t.accesorios_azar])


func _tris(m: ArrayMesh, bit: int) -> int:
	var arr := m.surface_get_arrays(0)
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	if bit < 0:
		return idx.size() / 3
	var uv2: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV2]
	var n := 0
	for i in range(0, idx.size(), 3):
		if int(uv2[idx[i]].x + 0.5) == bit:
			n += 1
	return n


func _escenario(atras: bool, tipos: int, filas: int) -> void:
	var suelo := MeshInstance3D.new()
	var plano := PlaneMesh.new()
	plano.size = Vector2(tipos + 4, filas * 1.6 + 4)
	suelo.mesh = plano
	suelo.position.z = -filas * 0.8
	var mat_suelo := StandardMaterial3D.new()
	mat_suelo.albedo_color = Color("8f8b80")
	suelo.material_override = mat_suelo
	add_child(suelo)
	var entorno := WorldEnvironment.new()
	entorno.environment = Environment.new()
	entorno.environment.background_mode = Environment.BG_COLOR
	entorno.environment.background_color = Color("aebfc8")
	entorno.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	entorno.environment.ambient_light_color = Color.WHITE
	entorno.environment.ambient_light_energy = 0.6
	add_child(entorno)
	var luz := DirectionalLight3D.new()
	luz.rotation_degrees = Vector3(-45, -30, 0)
	add_child(luz)
	var camara := Camera3D.new()
	add_child(camara)
	camara.fov = 40
	if atras:
		camara.position = Vector3(0, 1.7, -(filas - 1) * 1.6 - tipos * 0.62)
		camara.look_at(Vector3(0, 0.75, -(filas - 1) * 1.1))
	else:
		camara.position = Vector3(0, 1.7, tipos * 0.62)
		camara.look_at(Vector3(0, 0.75, -filas * 0.5))
	camara.current = true
