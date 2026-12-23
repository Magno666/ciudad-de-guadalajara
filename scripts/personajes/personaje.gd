class_name Personaje
extends Node3D
## Personaje con esqueleto y animaciones de verdad: humano realista de
## MakeHuman (CC0) con las animaciones de la Universal Animation Library de
## Quaternius (CC0) reasignadas a su esqueleto (ver recursos/CREDITOS.md y
## docs/animaciones.md). Solo es visual: lee la
## velocidad del CharacterBody3D de arriba (o `velocidad_manual`) y no toca
## física ni controles. El modelo mira a +Z (como el de piezas).
##
## AnimationTree (se arma en código una vez y se comparte):
##   loco (máquina de estados): suelo (blend por velocidad parado/caminar/
##     trotar/correr), agachado, pánico, zombie, brinco_aire/brinco_cae,
##     sentarse/manejar/pararse (carro), derribado/tirado/levantarse, muerte/muerto
##   → guardia (capa de arriba, Blend2 con filtro)
##   → apuntar (capa de arriba: blend abajo/frente/arriba con la alza)
##   → arriba (OneShot con filtro: jab, cross, disparo, recarga)
##   → cuerpo (OneShot completo: patada, batazo, golpes recibidos, zombie)
## LOD: cada cuadro cerca, cada N cuadros (process manual) más lejos, pose
## congelada más lejos y sin dibujar al final (ConfigPersonaje).

enum Arma { NADA, BATE, PISTOLA }

const CAPA_ARRIBA := ["jab", "cross", "gancho", "disparo", "recarga"]
const CAPA_CUERPO := ["patada", "batazo_b", "batazo", "golpe_pecho", "golpe_cabeza", "zombie_ataque"]
## Estados de la máquina "loco" que son animación sola y su velocidad.
const ESTADOS_SIMPLES := {
	"panico": 1.0, "brinco_aire": 1.0, "brinco_cae": -1.0, "manejar": 1.0,
	"sentarse": -2.0, "pararse": 1.3, "derribado": 1.0, "tirado": 1.0,
	"levantarse": 1.25, "muerte": 1.15, "muerto": 1.0,
}
## Transiciones que avanzan solas al terminar la animación.
const AL_TERMINAR := [["brinco_cae", "suelo"], ["derribado", "tirado"], ["levantarse", "suelo"],
	["muerte", "muerto"], ["sentarse", "manejar"], ["pararse", "suelo"]]
const ESTADOS_PIE := ["suelo", "agachado", "panico", "zombie"]

@export var config: ConfigPersonaje = preload("res://recursos/personajes/config_personaje.tres")
@export var ropa: RopaPersonaje
## Cuerpo de MakeHuman (recursos/personajes/cuerpo_<variante>.scn): vacío = el
## de `ropa` o el de la config.
@export var variante := ""
## Acné, lentes y tono de piel fijos (RasgosPersonaje). Vacío = los de la
## variante en ConfigPersonaje.rasgos_por_variante (si tiene).
@export var rasgos: RasgosPersonaje

## Si es >= 0 se usa en vez de la velocidad del CharacterBody3D (m/s).
var velocidad_manual := -1.0
## Cómo anda a pie: "suelo", "agachado", "panico" o "zombie".
var modo_pie := "suelo":
	set(v):
		modo_pie = v
		if is_node_ready() and _estado() in ESTADOS_PIE:
			_ir(modo_pie)
## Capas (0..1): las mueve quien controla (Combate, EnemigoNPC…).
var guardia_objetivo := 0.0
var guardia := 0.0
var apunta := 0.0
var alza := 0.0                 ## rad hacia arriba al apuntar
var arma := Arma.NADA

var arbol: AnimationTree
var esqueleto: Skeleton3D
var malla: MeshInstance3D
var _mat: ShaderMaterial
var _cuerpo: CharacterBody3D
var _salud: ComponenteSalud
var _playback: AnimationNodeStateMachinePlayback
var _armas: Array[Node3D] = []
var _boca: Marker3D
var lentes: MeshInstance3D
var _vel := 0.0
var _aire := 0.0                ## s en el aire
var _aterriza := -1.0
var _muerto := false
var _tirado := false
var _carro := false
var _capa_resta := {"arriba": -1.0, "cuerpo": -1.0}
# LOD
var _lod_t := 0.0
var _cada := 1
var _cuenta := 0
var _acum := 0.0
var _congelado := false

static var _arboles := {}       ## ConfigPersonaje → AnimationNodeBlendTree compartido
static var _mats_lentes := {}   ## RasgosPersonaje → [armazón, cristal] compartidos


func _ready() -> void:
	_cuerpo = _buscar_cuerpo()
	if variante == "":
		variante = ropa.variante if ropa and ropa.variante != "" else config.variante
	var base: Node3D = (load(config.carpeta.path_join("cuerpo_%s.scn" % variante)) as PackedScene).instantiate()
	base.name = "CuerpoBase"
	add_child(base)
	esqueleto = base.get_node("Esqueleto")
	malla = esqueleto.get_node("Malla")
	_mat = ShaderMaterial.new()
	_mat.shader = config.shader
	_mat.set_shader_parameter("atlas", load(config.carpeta.path_join("cuerpo_%s_atlas.png" % variante)))
	for k in ["numero_espalda", "numero_pecho", "lum_arriba", "lum_abajo", "lum_piel", "lum_pelo"]:
		if base.has_meta(k):
			_mat.set_shader_parameter(k, base.get_meta(k))
	malla.material_override = _mat
	malla.visibility_range_end = config.fin_visible
	_poner_rasgos()
	arbol = AnimationTree.new()
	arbol.name = "Arbol"
	arbol.add_animation_library("", config.animaciones)
	arbol.deterministic = false  # sin reiniciar pistas que no se animan (más barato)
	add_child(arbol)
	arbol.root_node = arbol.get_path_to(base)
	arbol.tree_root = _arbol(config)
	arbol.active = true
	_playback = arbol.get("parameters/loco/playback")
	for e in ESTADOS_SIMPLES:
		var v: float = ESTADOS_SIMPLES[e]
		if v == -1.0:
			v = config.velocidad_aterrizaje
		elif v == -2.0:
			v = config.velocidad_subir_carro
		arbol.set("parameters/loco/%s/ts/scale" % e, v)
	_armar_armas()
	vestir(ropa.a_diccionario() if ropa else {})
	_lod_t = randf() * config.revisar_lod
	_cuenta = randi() % 4


func _buscar_cuerpo() -> CharacterBody3D:
	var n := get_parent()
	while n and not n is CharacterBody3D:
		n = n.get_parent()
	return n as CharacterBody3D


# ---------------------------------------------------------------- ropa

## Cambia la ropa (claves de RopaPersonaje.a_diccionario(); las que falten se
## quedan). Solo cambia uniformes: no rearma nada.
func vestir(colores: Dictionary) -> void:
	if _mat == null:
		return
	var mapa := {"camiseta": "camiseta", "short": "short_color", "tela_sombra": "tenis",
		"tenis": "tenis", "marino": "marino", "pelo": "pelo", "tono_piel": "piel",
		"numero": "numero", "tenir_arriba": "tenir_arriba", "tenir_abajo": "tenir_abajo",
		"tenir_zapatos": "tenir_zapatos", "piel_color": "piel_color", "tenir_piel": "tenir_piel",
		"pelo_color": "pelo_color", "tenir_pelo": "tenir_pelo"}
	for k in colores:
		if mapa.has(k):
			var valor: Variant = colores[k]
			if valor is bool:
				valor = 1.0 if valor else 0.0
			_mat.set_shader_parameter(mapa[k], valor)
	if rasgos:  # el tono de los rasgos manda sobre el de la ropa/paleta
		_mat.set_shader_parameter("piel_color", rasgos.piel_color)
		_mat.set_shader_parameter("tenir_piel", rasgos.tenir_piel)
		_mat.set_shader_parameter("pelo_color", rasgos.pelo_color)
		_mat.set_shader_parameter("tenir_pelo", rasgos.tenir_pelo)


# ---------------------------------------------------------------- rasgos

## Acné (uniformes del shader) y lentes (malla en un BoneAttachment3D de la
## cabeza) de RasgosPersonaje; sin rasgos no hace nada (acne queda en 0).
func _poner_rasgos() -> void:
	if rasgos == null:
		var ruta: String = config.rasgos_por_variante.get(variante, "")
		if ruta != "" and ResourceLoader.exists(ruta):
			rasgos = load(ruta) as RasgosPersonaje
	if rasgos == null:
		return
	if rasgos.acne > 0.0 and rasgos.acne_mascara:
		var r := rasgos.acne_rect
		_mat.set_shader_parameter("acne", rasgos.acne)
		_mat.set_shader_parameter("acne_mascara", rasgos.acne_mascara)
		_mat.set_shader_parameter("acne_rect", Vector4(r.position.x, r.position.y, r.size.x, r.size.y))
		_mat.set_shader_parameter("acne_activo", rasgos.acne_activo)
		_mat.set_shader_parameter("acne_activo_fuerza", rasgos.acne_activo_fuerza)
		_mat.set_shader_parameter("acne_cicatriz", rasgos.acne_cicatriz)
		_mat.set_shader_parameter("acne_cicatriz_fuerza", rasgos.acne_cicatriz_fuerza)
		_mat.set_shader_parameter("acne_pozo_oscuro", rasgos.acne_pozo_oscuro)
		_mat.set_shader_parameter("acne_relieve", rasgos.acne_relieve)
	if rasgos.lentes == null or esqueleto.find_bone(rasgos.lentes_hueso) < 0:
		return
	var apego := BoneAttachment3D.new()
	apego.name = "Lentes"
	esqueleto.add_child(apego)
	apego.bone_name = rasgos.lentes_hueso
	lentes = MeshInstance3D.new()
	lentes.name = "Malla"
	lentes.mesh = rasgos.lentes
	var giro := rasgos.lentes_rotacion * (PI / 180.0)
	lentes.transform = Transform3D(Basis.from_euler(giro).scaled(rasgos.lentes_escala), rasgos.lentes_posicion)
	lentes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if rasgos.lentes_hasta > 0.0:
		lentes.visibility_range_end = minf(rasgos.lentes_hasta, config.fin_visible)
	var mats: Array = _mats_lentes.get(rasgos, [])
	if mats.is_empty():
		var arm := StandardMaterial3D.new()
		arm.albedo_color = rasgos.armazon_color
		arm.roughness = rasgos.armazon_rugosidad
		var cri := StandardMaterial3D.new()
		cri.albedo_color = rasgos.cristal_color
		cri.roughness = rasgos.cristal_rugosidad
		cri.metallic_specular = 0.9
		cri.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		cri.cull_mode = BaseMaterial3D.CULL_DISABLED
		mats = [arm, cri]
		_mats_lentes[rasgos] = mats
	for s in lentes.mesh.get_surface_count():
		var cristal: bool = lentes.mesh.surface_get_name(s) == "cristales"
		if cristal and not rasgos.lentes_cristales:
			lentes.set_surface_override_material(s, _material_oculto())
		else:
			lentes.set_surface_override_material(s, mats[1] if cristal else mats[0])
	apego.add_child(lentes)


static var _oculto: StandardMaterial3D


static func _material_oculto() -> StandardMaterial3D:
	if _oculto == null:
		_oculto = StandardMaterial3D.new()
		_oculto.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_oculto.albedo_color = Color(0, 0, 0, 0)
	return _oculto


# ---------------------------------------------------------------- acciones

## Golpe/acción de una vez. `anim`: de CAPA_ARRIBA (solo brazos y torso, sigue
## caminando) o CAPA_CUERPO (todo el cuerpo). `duracion` (s): lo que dura en el
## juego; `impacto` (0..1): en qué fracción pega, para alinear la animación.
func accion(anim: String, duracion := -1.0, impacto := -1.0) -> void:
	if _muerto or _tirado:
		return
	var capa := "arriba" if anim in CAPA_ARRIBA else "cuerpo"
	var a := config.animaciones.get_animation(anim)
	var escala := 1.0
	if duracion > 0.0:
		var t_imp := _impacto_de(anim)
		if impacto > 0.0 and t_imp > 0.0:
			escala = t_imp / (impacto * duracion)
		else:
			escala = a.length / duracion
		escala = clampf(escala, 0.5, config.aceleracion_max_golpe)
	arbol.set("parameters/%s_t/transition_request" % capa, anim)
	arbol.set("parameters/%s_v/scale" % capa, escala)
	arbol.set("parameters/%s/request" % capa, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	_capa_resta[capa] = duracion if duracion > 0.0 else -1.0


func _impacto_de(anim: String) -> float:
	match anim:
		"jab": return config.impacto_jab
		"cross", "gancho": return config.impacto_cross
		"patada": return config.impacto_patada
		"batazo_b", "batazo": return config.impacto_batazo
	return -1.0


## Reacción a un golpe recibido (de pie). `fuerte`: en la cabeza.
func recibir_golpe(fuerte := false) -> void:
	if _muerto or _tirado or _carro:
		return
	accion("golpe_cabeza" if fuerte else "golpe_pecho")


## Lo tumban (sale volando hacia atrás y queda tirado hasta levantar()).
func derribar() -> void:
	if _muerto:
		return
	_tirado = true
	_cortar_capas()
	_ir("derribado", true)


func levantar() -> void:
	if _muerto or not _tirado:
		return
	_tirado = false
	_ir("levantarse")


func morir() -> void:
	if _muerto:
		return
	_muerto = true
	_cortar_capas()
	_ir("muerte" if not _tirado else "muerto", true)
	_tirado = false


## Revive de pie (reaparecer).
func revivir() -> void:
	_muerto = false
	_tirado = false
	_carro = false
	_playback.start(modo_pie, true)


func esta_tirado() -> bool:
	return _tirado or _muerto


## Se sube al carro: se sienta (y queda manejando).
func subir_carro() -> void:
	_carro = true
	_cortar_capas()
	_ir("sentarse", true)


## Se baja del carro: se para del asiento.
func bajar_carro() -> void:
	_carro = false
	_playback.start("pararse", true)


func _cortar_capas() -> void:
	for capa in ["arriba", "cuerpo"]:
		arbol.set("parameters/%s/request" % capa, AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
		_capa_resta[capa] = -1.0
	guardia = 0.0
	guardia_objetivo = 0.0
	apunta = 0.0


func _estado() -> String:
	return String(_playback.get_current_node()) if _playback else ""


func _ir(estado: String, reiniciar := false) -> void:
	if reiniciar and _estado() == estado:
		_playback.start(estado, true)
	else:
		_playback.travel(estado)


## Punta del cañón de la pistola (global), para el fogonazo y el trazador.
func boca_pistola() -> Vector3:
	if _boca:
		return _boca.global_position
	return global_position + Vector3.UP * 1.4


# ---------------------------------------------------------------- cada cuadro

func _process(delta: float) -> void:
	_lod(delta)
	_revisar_salud()
	var objetivo := velocidad_manual
	var en_piso := true
	var sube := 0.0
	if objetivo < 0.0:
		objetivo = 0.0
		if _cuerpo:
			en_piso = _cuerpo.is_on_floor()
			objetivo = Vector2(_cuerpo.velocity.x, _cuerpo.velocity.z).length()
			sube = _cuerpo.velocity.y
	_vel = lerpf(_vel, objetivo, 1.0 - exp(-config.suavizado * delta))
	var est := _estado()
	# --- brinco / caída / aterrizaje
	if not (_muerto or _tirado or _carro):
		_aire = 0.0 if en_piso else _aire + delta
		if (_aire > 0.15 or sube > 2.0) and est != "brinco_aire":
			_ir("brinco_aire")
			_aterriza = -1.0
		elif en_piso and est == "brinco_aire":
			_ir("brinco_cae")
			_aterriza = 0.0
		if _aterriza >= 0.0:
			_aterriza += delta
			if _aterriza > config.aterrizaje or (_vel > 1.5 and _aterriza > 0.12):
				_aterriza = -1.0
				_ir(modo_pie)
		elif est in ESTADOS_PIE and est != modo_pie:
			_ir(modo_pie)
		elif est == "pararse" and _vel > 1.0:
			_ir(modo_pie)  # se bajó del carro y ya va caminando
	var libre := not (_muerto or _tirado or _carro)
	guardia = move_toward(guardia, guardia_objetivo if libre else 0.0, delta * config.mezcla_capas * 0.6)
	# --- parámetros del árbol: solo si toca animar este cuadro (LOD), solo
	# los del estado actual y solo si cambiaron (cada set cuesta)
	if _toca_animar():
		match est:
			"suelo":
				_poner(&"parameters/loco/suelo/bs/blend_position", snappedf(_vel, 0.02))
				_poner(&"parameters/loco/suelo/ts/scale", snappedf(_escala_pasos(_vel), 0.02))
			"agachado":
				_poner(&"parameters/loco/agachado/bs/blend_position", snappedf(_vel, 0.02))
				_poner(&"parameters/loco/agachado/ts/scale", _escala_lenta(_vel, config.vel_agachado))
			"zombie":
				_poner(&"parameters/loco/zombie/bs/blend_position", snappedf(_vel, 0.02))
				_poner(&"parameters/loco/zombie/ts/scale", _escala_lenta(_vel, config.vel_zombie))
			"panico":
				_poner(&"parameters/loco/panico/ts/scale", snappedf(clampf(_vel / config.vel_correr, 0.8, 1.4), 0.02))
		# --- capas
		_poner(&"parameters/guardia_b/blend_amount", snappedf(guardia, 0.01))
		var ap := apunta if (libre and arma == Arma.PISTOLA) else 0.0
		_poner(&"parameters/apuntar_b/blend_amount", snappedf(ap, 0.01))
		if ap > 0.0:
			_poner(&"parameters/apuntar_bs/blend_position", snappedf(clampf(alza / 0.7, -1.0, 1.0), 0.01))
	for capa in _capa_resta:
		if _capa_resta[capa] > 0.0:
			_capa_resta[capa] -= delta
			if _capa_resta[capa] <= 0.0:
				arbol.set("parameters/%s/request" % capa, AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
	for i in _armas.size():
		_armas[i].visible = arma == i + 1 and not _carro
	_avanzar_lod()


var _puestos := {}

## arbol.set() solo si el valor cambió.
func _poner(param: StringName, valor: Variant) -> void:
	if _puestos.get(param) != valor:
		_puestos[param] = valor
		arbol.set(param, valor)


## ¿Este cuadro avanza la animación? (LOD: cada cuadro, cada N o congelado)
func _toca_animar() -> bool:
	return _cada == 1 or (_cada > 1 and _cuenta == 0)


func _escala_lenta(v: float, natural: float) -> float:
	if v <= config.umbral_parado:
		return 1.0
	return snappedf(clampf(v / natural, config.escala_min, config.escala_max), 0.02)


## Velocidad de reproducción de los pasos para que no patinen: entre dos
## animaciones del blend se interpola su velocidad "natural".
func _escala_pasos(v: float) -> float:
	if v < config.umbral_parado:
		return 1.0
	var natural := v
	if v < config.vel_caminar:
		natural = config.vel_caminar
	elif v > config.vel_correr:
		natural = config.vel_correr
	return clampf(v / natural, config.escala_min, config.escala_max)


## Se engancha a la Salud del CharacterBody3D (cuando aparezca): golpes,
## muerte y revivir se animan solos.
func _revisar_salud() -> void:
	if _salud or _cuerpo == null or Engine.get_process_frames() % 30 != 0:
		return
	_salud = ComponenteSalud.de(_cuerpo)
	if _salud:
		_salud.dano_recibido.connect(func(_c: float, _o: Vector3, _a: Node) -> void:
			if not _salud.muerto:
				recibir_golpe(randf() < 0.4))
		_salud.murio.connect(func(_a: Node) -> void: morir())
		_salud.revivio.connect(revivir)
		if _salud.muerto:
			morir()


# ---------------------------------------------------------------- LOD

func _lod(delta: float) -> void:
	_lod_t -= delta
	if _lod_t <= 0.0:
		_lod_t = config.revisar_lod
		var cam := get_viewport().get_camera_3d()
		var d := global_position.distance_to(cam.global_position) if cam else 0.0
		var cada := 1
		if d > config.lod_lejos:
			cada = 0
		elif d > config.lod_medio:
			cada = config.cuadros_lejos
		elif d > config.lod_cerca:
			cada = config.cuadros_medio
		if cada != _cada:
			_cada = cada
			arbol.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE if cada == 1 else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			_acum = 0.0
		malla.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if d < config.fin_sombra else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _cada > 1:
		_acum += delta
		_cuenta = (_cuenta + 1) % _cada
	# _cada == 0: congelado (pose fija), no se avanza


## Avanza el árbol a mano en los cuadros que le tocan (LOD medio y lejos).
func _avanzar_lod() -> void:
	if _cada > 1 and _cuenta == 0:
		arbol.advance(_acum)
		_acum = 0.0


## Cada cuántos cuadros se anima ahora (1 = siempre, 0 = congelado). Para medir.
func lod_actual() -> int:
	return _cada


# ---------------------------------------------------------------- armas

func _armar_armas() -> void:
	var mano := BoneAttachment3D.new()
	mano.name = "ManoDer"
	mano.bone_name = "hand_r"
	esqueleto.add_child(mano)
	var madera := StandardMaterial3D.new()
	madera.albedo_color = Color(0.62, 0.45, 0.26)
	madera.roughness = 0.8
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.13, 0.13, 0.14)
	metal.metallic = 0.6
	metal.roughness = 0.4
	var bate := Node3D.new()
	bate.name = "Bate"
	bate.position = config.bate_posicion
	bate.rotation_degrees = config.bate_rotacion
	var palo := MeshInstance3D.new()
	var cil := CylinderMesh.new()
	cil.top_radius = 0.042
	cil.bottom_radius = 0.018
	cil.height = 0.84
	cil.radial_segments = 8
	cil.rings = 1
	palo.mesh = cil
	palo.material_override = madera
	palo.position = Vector3(0, 0.3, 0)  # el puño agarra la parte delgada
	bate.add_child(palo)
	var pistola := Node3D.new()
	pistola.name = "Pistola"
	pistola.position = config.pistola_posicion
	pistola.rotation_degrees = config.pistola_rotacion
	# cañón a lo largo de +Z local, cacha hacia -Y
	var canon := MeshInstance3D.new()
	var caja := BoxMesh.new()
	caja.size = Vector3(0.035, 0.045, 0.17)
	canon.mesh = caja
	canon.material_override = metal
	canon.position = Vector3(0, 0.0, 0.05)
	pistola.add_child(canon)
	var cacha := MeshInstance3D.new()
	var caja2 := BoxMesh.new()
	caja2.size = Vector3(0.03, 0.1, 0.05)
	cacha.mesh = caja2
	cacha.material_override = metal
	cacha.position = Vector3(0, -0.05, -0.01)
	cacha.rotation.x = -0.25
	pistola.add_child(cacha)
	_boca = Marker3D.new()
	_boca.name = "Boca"
	_boca.position = Vector3(0, 0.0, 0.14)
	pistola.add_child(_boca)
	for a in [bate, pistola]:
		a.visible = false
		mano.add_child(a)
		_armas.append(a)


# ---------------------------------------------------------------- árbol

## Hueso de la mitad de arriba (capas de guardia, apuntar y golpes).
static func _de_arriba(hueso: String) -> bool:
	return hueso.begins_with("spine") or hueso.begins_with("neck") or hueso == "Head" \
		or hueso.contains("arm") or hueso.contains("hand") or hueso.contains("clavicle") \
		or hueso.contains("index") or hueso.contains("middle") or hueso.contains("ring") \
		or hueso.contains("pinky") or hueso.contains("thumb")


static func _filtrar(n: AnimationNode, sk_huesos: PackedStringArray) -> void:
	n.filter_enabled = true
	for h in sk_huesos:
		if _de_arriba(h):
			n.set_filter_path(NodePath("Esqueleto:" + h), true)


static func _anim(nombre: String) -> AnimationNodeAnimation:
	var a := AnimationNodeAnimation.new()
	a.animation = nombre
	return a


## Sub-árbol: blend por velocidad (o animación sola) → TimeScale "ts".
static func _con_escala(fuente: AnimationRootNode) -> AnimationNodeBlendTree:
	var bt := AnimationNodeBlendTree.new()
	bt.add_node("bs", fuente, Vector2(0, 0))
	bt.add_node("ts", AnimationNodeTimeScale.new(), Vector2(200, 0))
	bt.connect_node("ts", 0, "bs")
	bt.connect_node("output", 0, "ts")
	return bt


static func _blend(puntos: Array) -> AnimationNodeBlendSpace1D:
	var bs := AnimationNodeBlendSpace1D.new()
	bs.min_space = 0.0
	bs.max_space = 20.0
	bs.sync = true
	for p in puntos:
		bs.add_blend_point(_anim(p[0]), p[1], -1, p[0])
	return bs


static func _arbol(c: ConfigPersonaje) -> AnimationNodeBlendTree:
	if _arboles.has(c):
		return _arboles[c]
	var huesos := PackedStringArray()
	var base: Node = (load(c.carpeta.path_join("cuerpo_%s.scn" % c.variante)) as PackedScene).instantiate()
	var sk: Skeleton3D = base.get_node("Esqueleto")
	for b in sk.get_bone_count():
		huesos.append(sk.get_bone_name(b))
	base.free()
	# --- máquina de estados de locomoción y estados de cuerpo completo
	var sm := AnimationNodeStateMachine.new()
	sm.add_node("suelo", _con_escala(_blend([["parado", 0.0], ["caminar", c.vel_caminar],
		["trotar", c.vel_trotar], ["correr", c.vel_correr]])), Vector2(0, 0))
	sm.add_node("agachado", _con_escala(_blend([["agachado", 0.0], ["agachado_caminar", c.vel_agachado]])), Vector2(0, 100))
	sm.add_node("zombie", _con_escala(_blend([["zombie_parado", 0.0], ["zombie_caminar", c.vel_zombie]])), Vector2(0, 200))
	var y := 300.0
	for e in ESTADOS_SIMPLES:
		sm.add_node(e, _con_escala(_anim(e)), Vector2(0, y))
		y += 100.0
	var auto := {}
	for par in AL_TERMINAR:
		auto[par[0] + ">" + par[1]] = true
	var estados := ["suelo", "agachado", "zombie"] + ESTADOS_SIMPLES.keys()
	for a in estados:
		for b in estados:
			if a == b:
				continue
			var tr := AnimationNodeStateMachineTransition.new()
			tr.xfade_time = c.mezcla_estados
			if auto.has(a + ">" + b):
				tr.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END
				tr.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
			sm.add_transition(a, b, tr)
	var inicio := AnimationNodeStateMachineTransition.new()
	inicio.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
	sm.add_transition("Start", "suelo", inicio)
	# --- capas
	var bt := AnimationNodeBlendTree.new()
	bt.add_node("loco", sm, Vector2(0, 0))
	var guardia := AnimationNodeBlend2.new()
	_filtrar(guardia, huesos)
	bt.add_node("guardia_b", guardia, Vector2(200, 0))
	bt.add_node("guardia", _anim("guardia"), Vector2(0, 150))
	var apuntar := AnimationNodeBlend2.new()
	_filtrar(apuntar, huesos)
	bt.add_node("apuntar_b", apuntar, Vector2(400, 0))
	var bs := AnimationNodeBlendSpace1D.new()
	bs.min_space = -1.0
	bs.max_space = 1.0
	bs.add_blend_point(_anim("apunta_abajo"), -1.0, -1, "abajo")
	bs.add_blend_point(_anim("apunta_frente"), 0.0, -1, "frente")
	bs.add_blend_point(_anim("apunta_arriba"), 1.0, -1, "arriba")
	bt.add_node("apuntar_bs", bs, Vector2(200, 150))
	for capa: String in ["arriba", "cuerpo"]:
		var os := AnimationNodeOneShot.new()
		os.fadein_time = c.mezcla_golpe
		os.fadeout_time = c.mezcla_golpe * 2.0
		if capa == "arriba":
			_filtrar(os, huesos)
		bt.add_node(capa, os, Vector2(600 if capa == "arriba" else 800, 0))
		var tr := AnimationNodeTransition.new()
		tr.xfade_time = 0.0
		tr.allow_transition_to_self = true
		var lista: Array = CAPA_ARRIBA if capa == "arriba" else CAPA_CUERPO
		for nombre: String in lista:
			tr.add_input(nombre)
		bt.add_node(capa + "_t", tr, Vector2(400, 200))
		for i in lista.size():
			bt.add_node(capa + "_" + lista[i], _anim(lista[i]), Vector2(200, 300 + i * 60))
			bt.connect_node(capa + "_t", i, capa + "_" + lista[i])
		bt.add_node(capa + "_v", AnimationNodeTimeScale.new(), Vector2(500, 200))
		bt.connect_node(capa + "_v", 0, capa + "_t")
	bt.connect_node("guardia_b", 0, "loco")
	bt.connect_node("guardia_b", 1, "guardia")
	bt.connect_node("apuntar_b", 0, "guardia_b")
	bt.connect_node("apuntar_b", 1, "apuntar_bs")
	bt.connect_node("arriba", 0, "apuntar_b")
	bt.connect_node("arriba", 1, "arriba_v")
	bt.connect_node("cuerpo", 0, "arriba")
	bt.connect_node("cuerpo", 1, "cuerpo_v")
	bt.connect_node("output", 0, "cuerpo")
	_arboles[c] = bt
	return bt
