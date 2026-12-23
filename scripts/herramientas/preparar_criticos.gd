extends SceneTree
## Animaciones de las CRÍTICOS (propuesta, ver docs/criticos.md), hechas aquí sobre
## la Universal Animation Library de Quaternius (CC0, ya reasignada en
## recursos/personajes/animaciones.res) con poses por código:
##   critico_caminar / critico_parada / critico_correr: encorvada, cabeza gacha, arrastrando los
##     pies (base: zombie), el brazo derecho sostiene el celular grabando
##     (palma hacia la cara) y el izquierdo colgando.
##   molesto_gatear / molesto_parada: a gatas como bicho (base: caminar
##     agachado), torso casi horizontal, manos al piso en diagonal con las
##     piernas, codos afuera, cabeza levantada mirando al frente.
##   inquisidora_caminar / inquisidora_acusar: rígida y lenta (base:
##     Walk_Formal_Loop de la UAL1, columna amortiguada), brazo derecho
##     estirado con el índice acusador.
## Las rotaciones se calculan en el espacio del esqueleto de CADA cuerpo
## (cuerpo_<v>.scn), con IK de dos huesos para los brazos.
## Correr (después de preparar_personajes.gd --solo=critico,molesto,critico_mayor):
##   godot --headless --path . --script res://scripts/herramientas/preparar_criticos.gd

const D := "res://recursos/personajes/"
const SALIDA := "res://recursos/npc/criticos/animaciones_criticos.res"
const FPS := 30.0
const PELVIS_BIBLIOTECA := 0.89015144109726

var base_lib: AnimationLibrary
var ual_sk: Skeleton3D     ## UAL1: rotaciones de reposo de los dedos (mano abierta)
var ual_formal: Animation  ## Walk_Formal_Loop, limpia

# --- datos del cuerpo en curso
var nombres: PackedStringArray
var padre: PackedInt32Array
var origen: Array[Vector3] = []
var rot_rest: Array[Quaternion] = []
var k_var := 1.0           ## escala del Esqueleto (variante → biblioteca)
var palma_local := {}      ## hueso de la mano → normal de la palma (local)
var idx := {}


func _init() -> void:
	base_lib = load(D + "animaciones.res")
	var doc := GLTFDocument.new()
	var est := GLTFState.new()
	doc.append_from_file(ProjectSettings.globalize_path(D + "fuente/UAL1_Standard.glb"), est)
	var ual := doc.generate_scene(est)
	ual_sk = ual.find_children("*", "Skeleton3D", true, false)[0]
	var ap: AnimationPlayer = ual.find_children("*", "AnimationPlayer", true, false)[0]
	ual_formal = _limpiar(ap.get_animation("Walk_Formal_Loop"))
	var lib := AnimationLibrary.new()
	_cuerpo("critico")
	lib.add_animation("critico_caminar", _critico(base_lib.get_animation("zombie_caminar"), true))
	lib.add_animation("critico_parada", _critico(base_lib.get_animation("zombie_parado"), false))
	# corriendo (cuando la mueven rápido: misiones), con el celular igual
	lib.add_animation("critico_correr", _critico(base_lib.get_animation("trotar"), true))
	_cuerpo("molesto")
	lib.add_animation("molesto_gatear", _molesto(base_lib.get_animation("agachado_caminar"), true))
	lib.add_animation("molesto_parada", _molesto(base_lib.get_animation("agachado"), false))
	_cuerpo("critico_mayor")
	lib.add_animation("inquisidora_caminar", _inquisidora(ual_formal, true))
	lib.add_animation("inquisidora_acusar", _inquisidora(base_lib.get_animation("parado"), false))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SALIDA.get_base_dir()))
	for n in lib.get_animation_list():
		print("  ", n, ": ", snappedf(lib.get_animation(n).length, 0.01), " s, ", lib.get_animation(n).get_track_count(), " pistas")
	print("guardado: ", ResourceSaver.save(lib, SALIDA, ResourceSaver.FLAG_COMPRESS))
	ual.free()
	quit()


## Copia de una animación de la UAL con pistas "Esqueleto:<hueso>" (solo
## rotaciones y la posición de la pelvis, escalada a la biblioteca).
func _limpiar(a: Animation) -> Animation:
	var b := Animation.new()
	b.length = a.length
	b.loop_mode = Animation.LOOP_LINEAR
	var esc := PELVIS_BIBLIOTECA / ual_sk.get_bone_rest(1).origin.length()
	for t in a.get_track_count():
		var hueso := String(a.track_get_path(t).get_concatenated_subnames())
		var tipo := a.track_get_type(t)
		if hueso == "root" or ual_sk.find_bone(hueso) < 0 or _es_dedo(hueso):
			continue
		if not (tipo == Animation.TYPE_ROTATION_3D or (tipo == Animation.TYPE_POSITION_3D and hueso == "pelvis")):
			continue
		var nt := b.add_track(tipo)
		b.track_set_path(nt, NodePath("Esqueleto:" + hueso))
		for k in a.track_get_key_count(t):
			var val: Variant = a.track_get_key_value(t, k)
			if tipo == Animation.TYPE_POSITION_3D:
				val = (val as Vector3) * esc
			b.track_insert_key(nt, a.track_get_key_time(t, k), val)
	return b


static func _es_dedo(h: String) -> bool:
	for d in ["index", "middle", "ring", "pinky", "thumb"]:
		if h.begins_with(d):
			return true
	return false


func _cuerpo(v: String) -> void:
	var esc: Node3D = (load(D + "cuerpo_%s.scn" % v) as PackedScene).instantiate()
	var sk: Skeleton3D = esc.get_node("Esqueleto")
	var mi: MeshInstance3D = sk.get_node("Malla")
	k_var = sk.scale.x
	nombres = PackedStringArray()
	padre = PackedInt32Array()
	origen.clear()
	rot_rest.clear()
	idx.clear()
	for b in sk.get_bone_count():
		nombres.append(sk.get_bone_name(b))
		padre.append(sk.get_bone_parent(b))
		origen.append(sk.get_bone_rest(b).origin)
		rot_rest.append(sk.get_bone_rest(b).basis.get_rotation_quaternion())
		idx[sk.get_bone_name(b)] = b
	# normal de la palma en el espacio de cada mano: en la pose A de MakeHuman
	# las palmas ven al muslo (±X); el bind del skin es la inversa de esa pose
	var skin: Skin = mi.skin
	for i in skin.get_bind_count():
		var n := String(skin.get_bind_name(i))
		if n == "hand_r" or n == "hand_l":
			var g_a := skin.get_bind_pose(i).affine_inverse()
			var hacia_muslo := Vector3(1, 0, 0) if n == "hand_r" else Vector3(-1, 0, 0)
			palma_local[n] = (g_a.basis.inverse() * hacia_muslo).normalized()
	print(v, ": escala ", k_var, ", palma ", palma_local)
	esc.free()


# ------------------------------------------------------------ pose y huesos
## Pose de `a` en t: {"rot": Array[Quaternion] locales, "pelvis": Vector3}.
func _pose(a: Animation, t: float) -> Dictionary:
	var rot: Array[Quaternion] = rot_rest.duplicate()
	var pelvis: Vector3 = origen[idx["pelvis"]]
	for i in a.get_track_count():
		var h := String(a.track_get_path(i).get_concatenated_subnames())
		if not idx.has(h):
			continue
		if a.track_get_type(i) == Animation.TYPE_ROTATION_3D:
			rot[idx[h]] = a.rotation_track_interpolate(i, t)
		elif a.track_get_type(i) == Animation.TYPE_POSITION_3D:
			# la biblioteca va a la escala de la primera variante: aquí al
			# espacio de este esqueleto (que luego se escala por k_var)
			pelvis = a.position_track_interpolate(i, t) / k_var
	return {"rot": rot, "pelvis": pelvis}


func _globales(p: Dictionary) -> Array[Transform3D]:
	var g: Array[Transform3D] = []
	g.resize(nombres.size())
	for b in nombres.size():
		var o: Vector3 = p["pelvis"] if nombres[b] == "pelvis" else origen[b]
		var loc := Transform3D(Basis(p["rot"][b] as Quaternion), o)
		g[b] = loc if padre[b] < 0 else g[padre[b]] * loc
	return g


## Pone la rotación GLOBAL del hueso b (sus hijos la siguen).
func _poner_global(p: Dictionary, b: int, q: Quaternion) -> void:
	var gp := Quaternion.IDENTITY
	if padre[b] >= 0:
		gp = _globales(p)[padre[b]].basis.get_rotation_quaternion()
	p["rot"][b] = (gp.inverse() * q).normalized()


## Gira el hueso b en el espacio del modelo (eje global, rad).
func _girar(p: Dictionary, h: String, eje: Vector3, ang: float) -> void:
	var b: int = idx[h]
	var g := _globales(p)[b].basis.get_rotation_quaternion()
	_poner_global(p, b, Quaternion(eje.normalized(), ang) * g)


## Rotación global de reposo (pose T) del hueso b.
func _rest_global(b: int) -> Quaternion:
	var q := Quaternion.IDENTITY
	while b >= 0:
		q = rot_rest[b] * q
		b = padre[b]
	return q


## Cuello y cabeza a una orientación fija en el espacio del modelo: la de
## reposo inclinada `ang` rad (+ = viendo hacia abajo) y girada `giro` rad.
## El cuello hace `parte_cuello` del camino.
func _cabeza(p: Dictionary, ang: float, giro := 0.0, parte_cuello := 0.5) -> void:
	var meta := Quaternion(Vector3.UP, giro) * Quaternion(Vector3.RIGHT, ang)
	var bn: int = idx["neck_01"]
	var gn := _globales(p)[bn].basis.get_rotation_quaternion()
	var quiero_n := meta * _rest_global(bn)
	_poner_global(p, bn, gn.slerp(quiero_n, parte_cuello))
	_poner_global(p, idx["Head"], meta * _rest_global(idx["Head"]))


## Primer hijo (dirección del hueso en su espacio local).
func _dir_local(b: int) -> Vector3:
	for h in nombres.size():
		if padre[h] == b and not _es_dedo(nombres[h]):
			return origen[h].normalized()
	for h in nombres.size():
		if padre[h] == b:
			return origen[h].normalized()
	return Vector3.UP


## Apunta el hueso h hacia el punto `objetivo` (espacio del esqueleto) con el
## giro mínimo.
func _apuntar(p: Dictionary, h: String, objetivo: Vector3) -> void:
	var b: int = idx[h]
	var g := _globales(p)[b]
	var q := g.basis.get_rotation_quaternion()
	var ahora := (q * _dir_local(b)).normalized()
	var quiero := (objetivo - g.origin).normalized()
	if ahora.dot(quiero) < 0.99999:
		q = Quaternion(ahora, quiero) * q
	_poner_global(p, b, q)


## IK de dos huesos del brazo `lado` ("l"/"r"): la muñeca a `muneca`, el codo
## hacia `polo` (dirección).
func _ik_brazo(p: Dictionary, lado: String, muneca: Vector3, polo: Vector3) -> void:
	var g := _globales(p)
	var hom: Vector3 = g[idx["upperarm_" + lado]].origin
	var codo: Vector3 = g[idx["lowerarm_" + lado]].origin
	var mu: Vector3 = g[idx["hand_" + lado]].origin
	var la := hom.distance_to(codo)
	var lb := codo.distance_to(mu)
	var d := clampf(hom.distance_to(muneca), absf(la - lb) + 0.001, la + lb - 0.001)
	var eje := (muneca - hom).normalized()
	var x := (la * la - lb * lb + d * d) / (2.0 * d)
	var y := sqrt(maxf(la * la - x * x, 0.0))
	var pol := (polo - eje * polo.dot(eje)).normalized()
	var nuevo_codo := hom + eje * x + pol * y
	_apuntar(p, "upperarm_" + lado, nuevo_codo)
	_apuntar(p, "lowerarm_" + lado, hom + eje * d)


## Orienta la mano: dedos hacia `dedos`, palma viendo hacia `palma`.
func _mano(p: Dictionary, lado: String, dedos: Vector3, palma: Vector3) -> void:
	var b: int = idx["hand_" + lado]
	var dl := _dir_local(b)
	var pl: Vector3 = palma_local["hand_" + lado]
	pl = (pl - dl * pl.dot(dl)).normalized()
	var bl := Basis(dl, pl, dl.cross(pl))
	var dw := dedos.normalized()
	var pw := (palma - dw * palma.dot(dw)).normalized()
	var bw := Basis(dw, pw, dw.cross(pw))
	_poner_global(p, b, (bw * bl.inverse()).get_rotation_quaternion())


## Dedo estirado (reposo de la UAL: mano abierta).
func _dedo_abierto(p: Dictionary, dedo: String, lado: String) -> void:
	for i in [1, 2, 3]:
		var h := "%s_0%d_%s" % [dedo, i, lado]
		if idx.has(h) and ual_sk.find_bone(h) >= 0:
			p["rot"][idx[h]] = ual_sk.get_bone_rest(ual_sk.find_bone(h)).basis.get_rotation_quaternion()


## Hornea la animación: f(pose, t, fase 0..1) modifica la pose de `base`.
func _hornear(base: Animation, largo: float, f: Callable, huesos_extra: PackedStringArray = [], vel := 1.0) -> Animation:
	var a := Animation.new()
	a.length = largo
	a.loop_mode = Animation.LOOP_LINEAR
	var pistas := {}
	var usar := PackedStringArray()
	for b in nombres.size():
		if not _es_dedo(nombres[b]) or nombres[b] in huesos_extra:
			usar.append(nombres[b])
	for h in usar:
		if h == "root":
			continue
		var t := a.add_track(Animation.TYPE_ROTATION_3D)
		a.track_set_path(t, NodePath("Esqueleto:" + h))
		a.track_set_interpolation_loop_wrap(t, true)
		pistas[h] = t
	var tp := a.add_track(Animation.TYPE_POSITION_3D)
	a.track_set_path(tp, NodePath("Esqueleto:pelvis"))
	var n := maxi(1, int(round(largo * FPS)))
	for i in n + 1:
		var t := largo * i / n
		var p := _pose(base, fmod(t * vel, base.length) if base.length > 0.0 else 0.0)
		f.call(p, t, float(i) / n)
		for h in pistas:
			a.track_insert_key(pistas[h], t, p["rot"][idx[h]])
		a.track_insert_key(tp, t, p["pelvis"])
	return a


# ------------------------------------------------------------------ critico
func _critico(base: Animation, camina: bool) -> Animation:
	var largo := base.length if camina else 4.0
	var f := func(p: Dictionary, t: float, fase: float) -> void:
		var resp := sin(TAU * t / 4.0)
		# encorvada: la columna hacia adelante y la cabeza gacha
		# (la base de zombie viene muy doblada: la columna se queda con 35 %
		# de su movimiento y se encorva solo la espalda alta)
		for h in ["pelvis", "spine_01", "spine_02", "spine_03"]:
			p["rot"][idx[h]] = rot_rest[idx[h]].slerp(p["rot"][idx[h]], 0.35 if h != "pelvis" else 0.6)
		_girar(p, "spine_02", Vector3.RIGHT, deg_to_rad(8.0))
		_girar(p, "spine_03", Vector3.RIGHT, deg_to_rad(16.0 + resp * 1.5))
		# viendo el celular, la cabeza un poco ladeada
		_cabeza(p, deg_to_rad(24.0), deg_to_rad(-6.0), 0.4)
		_girar(p, "Head", Vector3.FORWARD, deg_to_rad(7.0))
		var g := _globales(p)
		var cuello: Vector3 = g[idx["neck_01"]].origin
		var cabeza: Vector3 = g[idx["Head"]].origin
		# celular: frente a la cara, abajo de la barbilla, palma (pantalla) a la cara
		var muneca := cuello + Vector3(-0.07, -0.16 + resp * 0.006, 0.3)
		_ik_brazo(p, "r", muneca, Vector3(-0.6, -1.0, -0.2))
		var ojo := cabeza + Vector3(0, 0.08, 0.08)
		var hacia_cara := (ojo - muneca).normalized()
		_mano(p, "r", Vector3(0.05, 1.0, 0.25), hacia_cara)
		# izquierdo colgando, apenas se mece
		g = _globales(p)
		var hom: Vector3 = g[idx["upperarm_l"]].origin
		var meces := sin(TAU * fase) * (0.06 if camina else 0.0)
		_ik_brazo(p, "l", hom + Vector3(0.06, -0.5, 0.1 + meces), Vector3(0.3, 0.0, -1.0))
	return _hornear(base, largo, f)


# ---------------------------------------------------------------- molesto
func _molesto(base: Animation, camina: bool) -> Animation:
	var largo := base.length if camina else 3.0
	# fase de las piernas: cuándo va adelante el muslo izquierdo
	var f := func(p: Dictionary, t: float, fase: float) -> void:
		var g0 := _globales(p)
		var pie_l: Vector3 = g0[idx["foot_l"]].origin
		var pie_r: Vector3 = g0[idx["foot_r"]].origin
		var adelanta := clampf((pie_l.z - pie_r.z) / 0.5, -1.0, 1.0) if camina else 0.0
		var tiembla := sin(TAU * t * 3.0) * 0.5 + sin(TAU * t * 7.3) * 0.5
		# torso casi horizontal (de la pelvis para arriba), cabeza arriba
		_girar(p, "spine_01", Vector3.RIGHT, deg_to_rad(20.0))
		_girar(p, "spine_02", Vector3.RIGHT, deg_to_rad(16.0))
		_girar(p, "spine_03", Vector3.RIGHT, deg_to_rad(10.0 + tiembla * 1.0))
		_girar(p, "spine_03", Vector3.FORWARD, deg_to_rad(adelanta * 6.0))
		# la cabeza ve al frente (casi horizontal), se mueve a tirones
		_cabeza(p, deg_to_rad(-8.0 + tiembla * 2.5), deg_to_rad(sin(TAU * t / 1.7) * 10.0), 0.6)
		_girar(p, "Head", Vector3.FORWARD, deg_to_rad(12.0))
		var g := _globales(p)
		# manos al piso, en diagonal con las piernas (izq. con pierna der.)
		for lado in ["l", "r"]:
			var s := 1.0 if lado == "l" else -1.0
			var hom: Vector3 = g[idx["upperarm_" + lado]].origin
			var paso := -adelanta * s * 0.22
			var alza := maxf(0.0, -paso * 0.6) if camina else 0.0
			var piso := Vector3(hom.x + s * 0.2, 0.07 / k_var + alza * 0.3, hom.z + 0.22 + paso)
			_ik_brazo(p, lado, piso, Vector3(s * 1.0, 0.6, -0.4))
			_mano(p, lado, Vector3(s * 0.4, -0.15, 1.0), Vector3(0, -1, 0))
	return _hornear(base, largo, f)


# ------------------------------------------------------- critico inquisidora
func _inquisidora(base: Animation, camina: bool) -> Animation:
	var largo := base.length / 0.8 if camina else 4.0
	var f := func(p: Dictionary, t: float, fase: float) -> void:
		# rígida: la columna se mueve la mitad que en la animación
		for h in ["spine_01", "spine_02", "spine_03", "neck_01", "Head"]:
			p["rot"][idx[h]] = rot_rest[idx[h]].slerp(p["rot"][idx[h]], 0.4)
		_girar(p, "spine_03", Vector3.RIGHT, deg_to_rad(-3.0))
		_girar(p, "neck_01", Vector3.RIGHT, deg_to_rad(12.0))
		_girar(p, "Head", Vector3.RIGHT, deg_to_rad(6.0))
		var g := _globales(p)
		var hom: Vector3 = g[idx["upperarm_r"]].origin
		# brazo derecho estirado, acusando (un poco abajo, hacia el frente)
		var tiembla := sin(TAU * t * 0.5) * 0.01
		_ik_brazo(p, "r", hom + Vector3(-0.12, -0.08 + tiembla, 0.62), Vector3(-1.0, -0.3, 0.0))
		_mano(p, "r", Vector3(-0.15, -0.1, 1.0), Vector3(0.3, -1.0, 0.0))
		_dedo_abierto(p, "index", "r")
		# izquierdo pegado al cuerpo
		g = _globales(p)
		var hl: Vector3 = g[idx["upperarm_l"]].origin
		var meces := sin(TAU * fase) * (0.03 if camina else 0.0)
		_ik_brazo(p, "l", hl + Vector3(0.03, -0.52, 0.04 + meces), Vector3(0.0, 0.0, -1.0))
	return _hornear(base, largo, f, ["index_01_r", "index_02_r", "index_03_r"], 0.8 if camina else 1.0)
