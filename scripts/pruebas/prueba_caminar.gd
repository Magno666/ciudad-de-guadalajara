extends Node3D
## Banco de prueba de la animación de caminar (escenas/pruebas/Caminar.tscn).
## Fila de figuras caminando en su lugar (fases distintas) + una corriendo +
## una parada + una cayendo + el modelo completo original de referencia.
## Guarda N cuadros a lo largo de un ciclo y mide el costo de pose+buffer
## para 30 y 60 peatones. Argumentos (después de --):
##   --salida=/carpeta   (default: user://)   --cuadros=6   --cerca (cámara al hombro/cadera)

const M := preload("res://scripts/npc/modelo_vecino.gd")
const FASES := [0.0, 0.25, 0.5, 0.75, 1.0]  ## × PI, de las 5 que caminan

var config: ConfigAndar = preload("res://recursos/config_andar.tres")
var config_peatones: ConfigPeatones = preload("res://escenas/npc/config_peatones.tres")
var figuras: Array = []  ## [ [MeshInstance3D x NUM_PIEZAS], fase0, vel, modo ]
var poses: Array[Transform3D] = []


func _ready() -> void:
	poses.resize(M.NUM_PIEZAS)
	var salida := "user://"
	var cuadros := 6
	var cerca := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--salida="):
			salida = arg.trim_prefix("--salida=")
		elif arg.begins_with("--cuadros="):
			cuadros = int(arg.trim_prefix("--cuadros="))
		elif arg == "--cerca":
			cerca = true
	_escenario(cerca)
	var generador := M.new()
	var piezas := generador.construir_piezas()
	var completo := generador.construir_completo()
	generador.free()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.88
	var vel_caminar := config_peatones.velocidad
	var x := -2.9
	for f: float in FASES:
		figuras.append(_figura(piezas, mat, Vector3(x, 0, 0), f * PI, vel_caminar, "camina"))
		x += 0.85
	figuras.append(_figura(piezas, mat, Vector3(x, 0, 0), 0.0, config_peatones.velocidad_esquivar, "corre"))
	x += 1.0
	figuras.append(_figura(piezas, mat, Vector3(x, 0, 0), 0.0, 0.0, "parado"))
	x += 0.9
	figuras.append(_figura(piezas, mat, Vector3(x + 0.2, 0, 0), 0.0, 0.0, "cae"))
	var ref := MeshInstance3D.new()
	ref.mesh = completo
	ref.material_override = mat
	ref.position = Vector3(-3.9, 0, 0)
	ref.rotation.y = PI * 0.5
	add_child(ref)

	_medir()
	# ciclo de caminar: un ciclo = zancada / velocidad segundos
	var ciclo := config.zancada_caminar / vel_caminar
	for j in cuadros:
		var t := ciclo * j / cuadros
		_posar(t, float(j) / maxf(cuadros - 1, 1))
		await get_tree().process_frame
		await get_tree().process_frame
		RenderingServer.force_draw()
		var ruta := salida.path_join(("cerca_%d.png" if cerca else "cam_%d.png") % j)
		get_viewport().get_texture().get_image().save_png(ruta)
		print("guardado ", ruta)
	get_tree().quit()


func _figura(piezas: Array[ArrayMesh], mat: Material, pos: Vector3, fase: float, vel: float, modo: String) -> Array:
	var raiz := Node3D.new()
	raiz.position = pos
	raiz.rotation.y = PI * 0.5  # caminan hacia +X (de perfil a la cámara)
	add_child(raiz)
	var nodos: Array = []
	for malla in piezas:
		var n := MeshInstance3D.new()
		n.mesh = malla
		n.material_override = mat
		raiz.add_child(n)
		nodos.append(n)
	return [nodos, fase, vel, modo, raiz]


## t: segundos desde el inicio; avance: 0..1 a lo largo de la serie de fotos.
func _posar(t: float, avance: float) -> void:
	for f: Array in figuras:
		var vel: float = f[2]
		var fase: float = f[1]
		var tumbado := 0.0
		if vel > 0.0:
			var zancada := lerpf(config.zancada_caminar, config.zancada_correr,
				clampf((vel - config.velocidad_paso) / (config.velocidad_trote - config.velocidad_paso), 0, 1))
			fase += TAU * vel / zancada * t
		if f[3] == "cae":
			tumbado = smoothstep(0.0, 1.0, avance)
			var raiz: Node3D = f[4]
			# como en peatones.gd: de espaldas, pivote en los pies
			raiz.basis = Basis(Vector3.FORWARD, -tumbado * PI * 0.5) * Basis(Vector3.UP, PI * 0.5)
			raiz.position.y = config_peatones.alto_tumbado * tumbado
		Andar.pose(config, fase, vel, tumbado, t * 4.0, poses)
		var nodos: Array = f[0]
		for k in nodos.size():
			(nodos[k] as MeshInstance3D).transform = poses[k]


## Costo de pose + escribir buffers (lo mismo que peatones._dibujar) para 30 y 60.
func _medir() -> void:
	for n: int in [30, 60]:
		var bloque := n * 12
		var mejores := INF
		for intento in 20:
			var t0 := Time.get_ticks_usec()
			var buf := PackedFloat32Array()
			buf.resize(bloque * M.NUM_PIEZAS)
			for i in n:
				var fase := float(i) * 0.7 + intento * 0.1
				Andar.pose(config, fase, 1.3, 0.0, 0.0, poses)
				var raiz := Transform3D(Basis(Vector3.UP, i * 0.3), Vector3(i, 0, 0))
				var o := i * 12
				for k in poses.size():
					var tr := raiz * poses[k]
					var b := tr.basis
					buf[o] = b.x.x; buf[o + 1] = b.y.x; buf[o + 2] = b.z.x; buf[o + 3] = tr.origin.x
					buf[o + 4] = b.x.y; buf[o + 5] = b.y.y; buf[o + 6] = b.z.y; buf[o + 7] = tr.origin.y
					buf[o + 8] = b.x.z; buf[o + 9] = b.y.z; buf[o + 10] = b.z.z; buf[o + 11] = tr.origin.z
					o += bloque
			for k in M.NUM_PIEZAS:
				var _parte := buf.slice(k * bloque, (k + 1) * bloque)
			mejores = minf(mejores, Time.get_ticks_usec() - t0)
		print("medicion: %d peatones -> pose+buffer %.0f us (mejor de 20)" % [n, mejores])


func _escenario(cerca: bool) -> void:
	var suelo := MeshInstance3D.new()
	var plano := PlaneMesh.new()
	plano.size = Vector2(20, 6)
	suelo.mesh = plano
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
	luz.shadow_enabled = true
	add_child(luz)
	var camara := Camera3D.new()
	add_child(camara)
	if cerca:
		# de 3/4 por delante, a las primeras que caminan (hombros y cadera)
		camara.position = Vector3(-0.6, 1.5, 2.2)
		camara.look_at(Vector3(-1.9, 0.85, 0))
		camara.fov = 55
	else:
		camara.projection = Camera3D.PROJECTION_ORTHOGONAL
		camara.size = 4.3
		camara.position = Vector3(0.75, 2.6, 9.0)
		camara.look_at(Vector3(0.75, 0.9, 0))
	camara.current = true
