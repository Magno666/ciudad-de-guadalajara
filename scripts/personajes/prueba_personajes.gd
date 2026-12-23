extends Node3D
## Prueba de los personajes esqueléticos (escenas/personajes/PruebaPersonajes.tscn).
## Con pantalla (xvfb):
##   godot --path . --rendering-driver opengl3 --resolution 960x540 res://escenas/personajes/PruebaPersonajes.tscn -- --salida=/carpeta/anim [--modo=hoja|medir] [--n=1,5,10,20]
## hoja: hace caminar → correr → brincar, combo de golpes, apuntar y disparar,
##   recibir golpe y caer, morir, subir/bajar de un carro (caja), pánico,
##   cubrirse y zombie; guarda fotos en secuencia y una hoja por fase
##   (<salida>_<fase>.png).
## retratos: [--variantes=a,b,…] (vacío = jugador + todos los p_*): en fila,
##   de frente y de espaldas, y de cerca cada uno (<salida>_frente.png,
##   _espalda.png, _cerca.png). El jugador sale con cuerpo_jugador.gd (moreno).
## caras: [--variantes=jugador,vecino,p_protagonista,p_hombre] cada uno de
##   cerca: de frente, de 3/4, de perfil y de lejos (6 y 15 m), de día
##   (<salida>_caras.png; una fila por variante; ver acné y lentes).
## hoja con --variantes=v: el de la hoja usa ese cuerpo (p. ej. vecino).
## medir: [--variantes=p_hombre,p_senora,…] (cuerpos de peatón con su config)
##   N personajes caminando en círculo: µs de AnimationTree por cuadro
##   (process manual medido), draw calls y ms del cuadro; con y sin LOD.

const PERSONAJE := preload("res://scripts/personajes/personaje.gd")

var _salida := ""
var _modo := "hoja"
var _ns: PackedInt32Array = [1, 5, 10, 20]
var _cam: Camera3D
var _cuerpo: CharacterBody3D
var _p: Personaje
var _fotos: Array[Image] = []
var _vel := Vector3.ZERO
var _salto := false
## --viejo=/ruta/cuerpo_jugador.gd: mide el muñeco de piezas de antes (comparar).
var _viejo: Script
var _variantes := PackedStringArray()


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--salida="):
			_salida = a.trim_prefix("--salida=")
		elif a.begins_with("--modo="):
			_modo = a.trim_prefix("--modo=")
		elif a.begins_with("--viejo="):
			_viejo = load(a.trim_prefix("--viejo="))
		elif a.begins_with("--variantes="):
			_variantes = a.trim_prefix("--variantes=").split(",")
		elif a.begins_with("--n="):
			_ns = PackedInt32Array(Array(a.trim_prefix("--n=").split(",")).map(func(x): return int(x)))
	_escenario()
	if _salida == "":
		_salida = OS.get_user_data_dir() + "/anim"
	match _modo:
		"hoja": _correr_hoja.call_deferred()
		"retratos": _correr_retratos.call_deferred()
		"caras": _correr_caras.call_deferred()
		_: _correr_medir.call_deferred()


func _escenario() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.58, 0.68, 0.78)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.62, 0.62, 0.66)
	env.environment = e
	add_child(env)
	var luz := DirectionalLight3D.new()
	luz.rotation = Vector3(-0.9, 0.7, 0)
	luz.shadow_enabled = true
	add_child(luz)
	var piso := StaticBody3D.new()
	var forma := CollisionShape3D.new()
	var caja := BoxShape3D.new()
	caja.size = Vector3(200, 1, 200)
	forma.shape = caja
	forma.position.y = -0.5
	piso.add_child(forma)
	var malla := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	malla.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.45, 0.43)
	malla.material_override = mat
	piso.add_child(malla)
	add_child(piso)
	_cam = Camera3D.new()
	_cam.fov = 55
	add_child(_cam)
	_cam.make_current()


func _nuevo(pos: Vector3, ropa: RopaPersonaje = null) -> CharacterBody3D:
	var c := CharacterBody3D.new()
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.33
	cap.height = 1.8
	col.shape = cap
	col.position.y = 0.9
	c.add_child(col)
	var p := Node3D.new()
	p.set_script(_viejo if _viejo else PERSONAJE)
	p.name = "Cuerpo"
	if ropa and not _viejo:
		p.ropa = ropa
	c.add_child(p)
	add_child(c)
	c.global_position = pos
	return c


func _physics_process(delta: float) -> void:
	if _cuerpo == null:
		return
	if not _cuerpo.is_on_floor():
		_cuerpo.velocity.y -= 9.8 * 1.6 * delta
	elif _salto:
		_cuerpo.velocity.y = 4.5
		_salto = false
	_cuerpo.velocity.x = _vel.x
	_cuerpo.velocity.z = _vel.z
	_cuerpo.move_and_slide()


func _esperar(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _seguir(lado := 1.0, dist := 2.4) -> void:
	var p := _cuerpo.global_position
	_cam.global_position = p + Vector3(lado * dist * 0.85, 1.3, dist * 0.55)
	_cam.look_at(p + Vector3.UP * 0.95)


func _foto() -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	_fotos.append(img)


## Graba `seg` segundos con una foto cada `cada` s (la cámara sigue).
func _grabar(seg: float, cada: float, lado := 1.0) -> void:
	var t := 0.0
	while t < seg:
		_seguir(lado)
		await _foto()
		await _esperar(cada)
		t += cada


func _hoja(nombre: String, w := 320) -> void:
	if _fotos.is_empty():
		return
	var h := int(320.0 * _fotos[0].get_height() / _fotos[0].get_width())
	var cols := mini(_fotos.size(), 6)
	var filas := ceili(float(_fotos.size()) / cols)
	var hoja := Image.create(w * cols, h * filas, false, Image.FORMAT_RGB8)
	for i in _fotos.size():
		var f := _fotos[i]
		f.resize(w, h)
		hoja.blit_rect(f, Rect2i(0, 0, w, h), Vector2i((i % cols) * w, (i / cols) * h))
	var ruta := "%s_%s.png" % [_salida, nombre]
	hoja.save_png(ruta)
	print("hoja: ", ruta, " (", _fotos.size(), " fotos)")
	_fotos.clear()


func _correr_hoja() -> void:
	_cuerpo = _nuevo(Vector3.ZERO)
	_p = _cuerpo.get_node("Cuerpo")
	if not _variantes.is_empty():  # (antes de _ready no se puede: se rearma)
		_cuerpo.remove_child(_p)
		_p.free()
		_p = PERSONAJE.new()
		_p.name = "Cuerpo"
		_p.variante = _variantes[0]
		_cuerpo.add_child(_p)
	await _esperar(0.5)
	# 1) caminar → correr → brinco
	_vel = Vector3(0, 0, 3.0)
	await _grabar(1.2, 0.2)
	_vel = Vector3(0, 0, 6.5)
	await _grabar(1.0, 0.17)
	_salto = true
	await _grabar(1.2, 0.1)
	_vel = Vector3.ZERO
	await _esperar(0.6)
	await _hoja("locomocion")
	# 2) combo de golpes (jab, jab, patada) con guardia, y batazo
	_p.guardia_objetivo = 1.0
	await _esperar(0.4)
	for g in [["cross", 0.38], ["jab", 0.38], ["patada", 0.38]]:
		_p.accion(g[0], g[1], 0.42)
		await _grabar(0.4, 0.08)
	_p.guardia_objetivo = 0.0
	_p.arma = Personaje.Arma.BATE
	_p.accion("batazo_b", 0.62, 0.42)
	await _grabar(0.62, 0.1)
	await _hoja("golpes")
	# 3) pistola: apuntar (frente, arriba) y disparar caminando
	_p.arma = Personaje.Arma.PISTOLA
	_p.apunta = 1.0
	await _esperar(0.3)
	await _grabar(0.2, 0.1, -1.0)
	_p.alza = 0.5
	await _grabar(0.2, 0.1, -1.0)
	_p.alza = 0.0
	_vel = Vector3(0, 0, 1.2)
	for i in 3:
		_p.accion("disparo", 0.22)
		await _grabar(0.3, 0.1, -1.0)
	_vel = Vector3.ZERO
	_p.apunta = 0.0
	_p.arma = Personaje.Arma.NADA
	await _hoja("pistola")
	# 4) recibir golpe y caer, levantarse
	_p.recibir_golpe(false)
	await _grabar(0.4, 0.1)
	_p.recibir_golpe(true)
	await _grabar(0.4, 0.1)
	_p.derribar()
	await _grabar(1.4, 0.14)
	_p.levantar()
	await _grabar(1.4, 0.2)
	await _hoja("caer")
	# 5) muerte
	_p.morir()
	await _grabar(2.4, 0.2)
	await _hoja("muerte")
	_p.revivir()
	await _esperar(0.5)
	# 6) carro (caja): subir y bajar
	var carro := MeshInstance3D.new()
	var cb := BoxMesh.new()
	cb.size = Vector3(1.8, 1.4, 4.2)
	carro.mesh = cb
	add_child(carro)
	carro.global_position = _cuerpo.global_position + Vector3(-1.4, 0.7, 0.5)
	_p.subir_carro()
	await _grabar(1.4, 0.15)
	_p.bajar_carro()
	await _grabar(1.0, 0.15)
	carro.queue_free()
	await _hoja("carro")
	# 7) pánico, cubrirse y zombie
	_p.modo_pie = "panico"
	_vel = Vector3(0, 0, 6.0)
	await _grabar(0.7, 0.12)
	_vel = Vector3.ZERO
	_p.modo_pie = "agachado"
	await _grabar(0.6, 0.2)
	_vel = Vector3(0, 0, 0.8)
	await _grabar(0.6, 0.2)
	_p.modo_pie = "zombie"
	_vel = Vector3(0, 0, 1.0)
	await _grabar(0.8, 0.2)
	_p.accion("zombie_ataque")
	await _grabar(1.0, 0.2)
	await _hoja("otros")
	get_tree().quit()


# ---------------------------------------------------------------- medir

func _correr_medir() -> void:
	_cam.global_position = Vector3(0, 6, 14)
	_cam.look_at(Vector3(0, 0.8, 0))
	var vistos: Array[CharacterBody3D] = []
	var ropas := [null, preload("res://recursos/personajes/ropa_policia.tres"), preload("res://recursos/personajes/ropa_pandilla_morada.tres")]
	for n in _ns:
		while vistos.size() < n:
			var i := vistos.size()
			var c := _nuevo(Vector3((i % 5) * 1.6 - 3.2, 0, -(i / 5) * 1.8), ropas[i % ropas.size()] if _variantes.is_empty() else null)
			if not _variantes.is_empty():
				# cuerpos de peatón (p_*) con la config de peatones realistas
				var q: Personaje = c.get_node("Cuerpo")
				c.remove_child(q)
				q.variante = _variantes[i % _variantes.size()]
				q.config = preload("res://recursos/peatones/config_personaje_peaton.tres")
				c.add_child(q)
			vistos.append(c)
		for c in vistos:
			c.velocity = Vector3(0, 0, 2.0 + float(vistos.find(c) % 3) * 2.0)  # el viejo lee la velocidad del cuerpo
			if not _viejo:
				var p: Personaje = c.get_node("Cuerpo")
				p.velocidad_manual = c.velocity.z
		await _esperar(1.0)
		var r := await _muestra(vistos, 90)
		print("VIEJO " if _viejo else "", "MEDIR n=%d  anim %.0f us/cuadro (%.0f us c/u)  dc %d  prim %dk  cuadro %.1f ms  proceso %.2f ms" % [n, r[0], r[0] / n, r[1], r[2] / 1000, r[3], r[4]])
	if _viejo:
		get_tree().quit()
		return
	# LOD: los mismos 20 lejos (30 m y 60 m)
	for d in [30.0, 60.0, 120.0]:
		_cam.global_position = Vector3(0, 6, d)
		_cam.look_at(Vector3(0, 0.8, 0))
		await _esperar(0.8)
		var r := await _muestra(vistos, 90)
		print("MEDIR LOD %d m (n=%d, lod=%d)  anim %.0f us/cuadro  dc %d  prim %dk  cuadro %.1f ms" % [d, vistos.size(), (vistos[0].get_node("Cuerpo") as Personaje).lod_actual(), r[0], r[1], r[2] / 1000, r[3]])
	get_tree().quit()


## [µs de animación por cuadro, draw calls, primitivas, ms de cuadro, ms de proceso].
## La animación se mide pasando todos los árboles a process manual y
## cronometrando advance() (incluye el blend de todas las capas; el skinning
## va en la GPU).
func _muestra(vistos: Array[CharacterBody3D], cuadros: int) -> Array:
	var anim_us := 0.0
	var dc := 0.0
	var prim := 0.0
	var ms := 0.0
	var proc := 0.0
	for c in vistos:
		var p: Node = c.get_node("Cuerpo")
		p.set_process(false)
		if not _viejo:
			p.arbol.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for k in cuadros:
		var t0 := Time.get_ticks_usec()
		var dt := get_process_delta_time()
		for c in vistos:
			var p = c.get_node("Cuerpo")
			p._process(dt)  # LOD y parámetros (como en el juego)
			if _viejo:
				continue
			p.arbol.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			if p.lod_actual() == 1:
				p.arbol.advance(dt)
		anim_us += Time.get_ticks_usec() - t0
		await get_tree().process_frame
		dc += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prim += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		ms += get_process_delta_time() * 1000.0
		proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	for i in vistos.size():
		var p = vistos[i].get_node("Cuerpo")
		p.set_process(true)
		if _viejo:
			continue
		p.arbol.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE if p.lod_actual() == 1 else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	return [anim_us / cuadros, dc / cuadros, prim / cuadros, ms / cuadros, proc / cuadros]


func _correr_retratos() -> void:
	if _variantes.is_empty():
		_variantes = PackedStringArray(["jugador"])
		for v in PeatonesRealistas.cuerpos_disponibles():
			_variantes.append(v)
	var gente: Array[Node3D] = []
	var paso := 0.9
	var x0 := -paso * (_variantes.size() - 1) * 0.5
	var azar := RandomNumberGenerator.new()
	azar.seed = 7
	for i in _variantes.size():
		var v := _variantes[i]
		var n := Node3D.new()
		if v == "jugador":
			n.set_script(preload("res://scripts/cuerpo_jugador.gd"))
		else:
			n.set_script(PERSONAJE)
			n.variante = v
		add_child(n)
		n.position = Vector3(x0 + i * paso, 0, 0)
		if v != "jugador":
			n.vestir(PeatonesRealistas.colores_muestra(v, azar))
			# estatura como en el juego (PeatonesRealistas: estatura_base × alto del tipo)
			var alto: float = n.get_node("CuerpoBase").get_meta("altura", 1.76)
			n.scale = Vector3.ONE * PeatonesRealistas.estatura_muestra(v) / alto
		n.velocidad_manual = 0.0
		gente.append(n)
	await _esperar(1.0)
	var ancho := paso * _variantes.size()
	var dist := maxf(ancho * 0.75, 3.0)
	for lado in [["frente", 1.0], ["espalda", -1.0]]:
		_cam.global_position = Vector3(0, 1.1, dist * lado[1])
		_cam.look_at(Vector3(0, 0.95, 0))
		await _foto()
		await _foto()
		_fotos[-1].save_png("%s_%s.png" % [_salida, lado[0]])
		print("retrato: %s_%s.png" % [_salida, lado[0]])
		_fotos.clear()
	# de cerca: cara y torso de cada uno, de 3/4
	for n in gente:
		var h: float = n.get_node("CuerpoBase").get_meta("altura", 1.76) * n.scale.y if n.has_node("CuerpoBase") else 1.76
		_cam.global_position = n.global_position + Vector3(0.5, h * 0.82, 1.5)
		_cam.look_at(n.global_position + Vector3(0, h * 0.68, 0))
		await _foto()
		var f := _fotos[-1]
		var lado := f.get_height()
		_fotos[-1] = f.get_region(Rect2i((f.get_width() - lado) / 2, 0, lado, lado))
	_hoja("cerca", 400)
	get_tree().quit()


# ---------------------------------------------------------------- caras

func _correr_caras() -> void:
	if _variantes.is_empty():
		_variantes = PackedStringArray(["jugador", "vecino", "p_protagonista", "p_hombre"])
	var tomas := [["frente", Vector3(0, 0.02, 0.55)], ["tres_cuartos", Vector3(0.42, 0.04, 0.42)],
		["perfil", Vector3(0.6, 0.02, 0.0)], ["lejos_6m", Vector3(1.5, 0.3, 6.0)],
		["lejos_15m", Vector3(4.0, 1.0, 15.0)]]
	var azar := RandomNumberGenerator.new()
	azar.seed = 7
	var filas: Array[Image] = []
	for v in _variantes:
		var n := Node3D.new()
		if v == "jugador":  # como en Modo libre (AplicarModo)
			n.set_script(preload("res://scripts/cuerpo_jugador.gd"))
			n.variante = "vecino"
		else:
			n.set_script(PERSONAJE)
			n.variante = v
		add_child(n)
		if v != "jugador":
			n.vestir(PeatonesRealistas.colores_muestra(v, azar))
		n.velocidad_manual = 0.0
		await _esperar(0.8)
		var esq: Skeleton3D = n.esqueleto
		var cabeza := esq.global_transform * esq.get_bone_global_pose(esq.find_bone("Head"))
		var ojo := cabeza.origin + Vector3(0, 0.05, 0.08)
		for t in tomas:
			var d: Vector3 = t[1]
			_cam.global_position = ojo + d
			_cam.look_at(ojo if d.length() < 2.0 else ojo + Vector3(0, -0.6, 0))
			await _foto()
			await _foto()
			var f := _fotos.pop_back() as Image
			_fotos.pop_back()  # la primera foto (antes de que la cámara se acomode)
			var lado := f.get_height()
			f = f.get_region(Rect2i((f.get_width() - lado) / 2, 0, lado, lado))
			f.convert(Image.FORMAT_RGB8)  # blit_rect pide el mismo formato que la hoja
			f.save_png("%s_%s_%s.png" % [_salida, v, t[0]])
			f.resize(360, 360)
			_fotos.append(f)
		n.queue_free()
		await _esperar(0.2)
	var cols := tomas.size()
	var hoja := Image.create(360 * cols, 360 * _variantes.size(), false, Image.FORMAT_RGB8)
	for i in _fotos.size():
		hoja.blit_rect(_fotos[i], Rect2i(0, 0, 360, 360), Vector2i((i % cols) * 360, (i / cols) * 360))
	hoja.save_png("%s_caras.png" % _salida)
	print("caras: %s_caras.png" % _salida)
	get_tree().quit()
