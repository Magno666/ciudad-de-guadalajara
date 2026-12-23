class_name Andar
extends RefCounted
## Animación procedural de caminar/correr/estar parado/tumbado para el cuerpo
## por piezas de ModeloVecino (sin huesos). Estilo GTA SA: piernas que
## adelantan/atrasan, rodilla que se dobla al recoger, brazos al revés de las
## piernas con el codo doblado, rebote (sale solo: la cadera baja hasta que el
## pie más bajo toca el piso, dos veces por ciclo), giro de hombros e
## inclinación al correr. Parámetros en ConfigAndar.
##
## Uso: cada cuadro
##   fase = Andar.avanzar(config, fase, vel, delta)
##   Andar.pose(config, fase, vel, tumbado, t, poses)  # poses: Array[Transform3D] de NUM_PIEZAS
## Las poses quedan relativas a la raíz del personaje (pies en y=0, mira a +Z).

const M := preload("res://scripts/npc/modelo_vecino.gd")


## Velocidad de animación suavizada hacia la real.
static func suavizar(c: ConfigAndar, vel: float, objetivo: float, delta: float) -> float:
	return lerpf(vel, objetivo, 1.0 - exp(-c.suavizado_velocidad * delta))


## Avanza la fase (rad) según la velocidad: un ciclo = una zancada (dos pasos).
static func avanzar(c: ConfigAndar, fase: float, vel: float, delta: float) -> float:
	var zancada := lerpf(c.zancada_caminar, c.zancada_correr, _carrera(c, vel))
	return wrapf(fase + TAU * vel / zancada * delta, 0.0, TAU)


static func _carrera(c: ConfigAndar, vel: float) -> float:
	return clampf((vel - c.velocidad_paso) / maxf(c.velocidad_trote - c.velocidad_paso, 0.01), 0.0, 1.0)


## Llena `poses` (tamaño M.NUM_PIEZAS) con la transformación de cada pieza.
## vel: m/s de la animación; tumbado: 0 de pie … 1 en el piso; t: reloj (s)
## para la respiración.
static func pose(c: ConfigAndar, fase: float, vel: float, tumbado: float, t: float,
		poses: Array[Transform3D]) -> void:
	var de_pie := 1.0 - tumbado
	var amp := clampf(vel / c.velocidad_paso, 0.0, 1.0) * de_pie
	var k := _carrera(c, vel) * de_pie
	var s := sin(fase)
	var co := cos(fase)
	# --- piernas (izq con la fase, der media vuelta después)
	var cad := lerpf(c.cadera_caminar, c.cadera_correr, k) * amp
	var rec := lerpf(c.rodilla_recogida_caminar, c.rodilla_recogida_correr, k) * amp
	var apo := lerpf(c.rodilla_apoyo, c.rodilla_apoyo_correr, k) * amp
	# la rodilla se dobla al despegar y se estira antes de apoyar el talón
	var recoge := cos(fase + 0.35)
	var muslo_i := cad * s + tumbado * c.caida_muslos
	var muslo_d := -cad * s + tumbado * c.caida_muslos
	var rodilla_i := apo + rec * maxf(0.0, recoge) + tumbado * c.caida_rodillas
	var rodilla_d := apo + rec * maxf(0.0, -recoge) + tumbado * c.caida_rodillas
	# --- brazos (al revés que la pierna del mismo lado)
	var hom := lerpf(c.hombro_caminar, c.hombro_correr, k) * amp
	var brazo_i := -hom * s
	var brazo_d := hom * s
	var codo := lerpf(c.codo_reposo, lerpf(c.codo_caminar, c.codo_correr, k), amp) * de_pie
	var codo_i := codo + c.codo_extra_adelante * maxf(0.0, -s) * amp
	var codo_d := codo + c.codo_extra_adelante * maxf(0.0, s) * amp
	var abre := c.abrir_brazos + tumbado * c.caida_brazos
	# --- torso
	var giro := -c.giro_torso * (1.0 + k) * amp * s
	var lado := c.balanceo_lateral * amp * co
	var inclina := lerpf(c.inclinacion_caminar, c.inclinacion_correr, k) * amp
	var resp := c.respiracion * (1.0 - amp) * de_pie * sin(t * c.frecuencia_respiracion)
	# --- altura de la cadera: el pie más bajo toca el piso (rebote natural)
	var suela := minf(_suela(muslo_i, rodilla_i), _suela(muslo_d, rodilla_d))
	var alto := lerpf(-suela, M.CADERA_Y, tumbado)

	var cadera := Transform3D(Basis(Vector3.BACK, lado * 0.5), Vector3(0, alto, 0))
	var torso := cadera * Transform3D(Basis(Vector3.UP, giro) * Basis(Vector3.RIGHT, inclina) * Basis(Vector3.BACK, lado * 0.5),
		Vector3(0, M.PELVIS.y - M.CADERA_Y, 0))
	poses[M.Pieza.TORSO] = torso * Transform3D(Basis.from_scale(Vector3(1.0 + resp * 0.6, 1.0 + resp, 1.0 + resp * 0.8)), Vector3.ZERO)
	var hombro_y := (M.HOMBRO.y - M.PELVIS.y) * (1.0 + resp)
	var b_i := torso * Transform3D(Basis(Vector3.RIGHT, -brazo_i) * Basis(Vector3.BACK, -abre),
		Vector3(-M.HOMBRO.x, hombro_y, M.HOMBRO.z))
	var b_d := torso * Transform3D(Basis(Vector3.RIGHT, -brazo_d) * Basis(Vector3.BACK, abre),
		Vector3(M.HOMBRO.x, hombro_y, M.HOMBRO.z))
	poses[M.Pieza.BRAZO_IZQ] = b_i
	poses[M.Pieza.BRAZO_DER] = b_d
	poses[M.Pieza.ANTEBRAZO_IZQ] = b_i * Transform3D(Basis(Vector3.RIGHT, -codo_i),
		Vector3(-M.BRAZO_LARGO.x, M.BRAZO_LARGO.y, M.BRAZO_LARGO.z))
	poses[M.Pieza.ANTEBRAZO_DER] = b_d * Transform3D(Basis(Vector3.RIGHT, -codo_d),
		Vector3(M.BRAZO_LARGO.x, M.BRAZO_LARGO.y, M.BRAZO_LARGO.z))
	var rodilla := Vector3(0, M.RODILLA.y - M.CADERA_Y, M.RODILLA.z)
	var m_i := cadera * Transform3D(Basis(Vector3.RIGHT, -muslo_i), Vector3(-M.CADERA_X, 0, 0))
	var m_d := cadera * Transform3D(Basis(Vector3.RIGHT, -muslo_d), Vector3(M.CADERA_X, 0, 0))
	poses[M.Pieza.MUSLO_IZQ] = m_i
	poses[M.Pieza.MUSLO_DER] = m_d
	poses[M.Pieza.PIERNA_IZQ] = m_i * Transform3D(Basis(Vector3.RIGHT, rodilla_i), rodilla)
	poses[M.Pieza.PIERNA_DER] = m_d * Transform3D(Basis(Vector3.RIGHT, rodilla_d), rodilla)


## Altura (relativa a la cadera) del punto más bajo del pie (talón o punta)
## con el muslo adelantado `muslo` y la rodilla doblada `rodilla`.
static func _suela(muslo: float, rodilla: float) -> float:
	var ky := M.RODILLA.y - M.CADERA_Y
	var kz := M.RODILLA.z
	var rodilla_y := kz * sin(muslo) + ky * cos(muslo)
	var a := muslo - rodilla
	var sa := sin(a)
	var ca := cos(a)
	var py := M.SUELA_Y - M.RODILLA.y
	var talon := (M.TALON_Z - M.RODILLA.z) * sa + py * ca
	var punta := (M.PUNTA_Z - M.RODILLA.z) * sa + py * ca
	return rodilla_y + minf(talon, punta)


# ---------------------------------------------------------------- pelea

enum Golpe { NINGUNO = -1, JAB_DER, JAB_IZQ, PATADA, BATAZO, DISPARO }
enum Arma { NADA, BATE, PISTOLA }

static var _f: Array[Transform3D] = []


## Encima de la pose de caminar (después de Andar.pose): guardia de box,
## golpes, patada, batazo y pistola. Se mezcla con lo que ya hay en `poses`.
##   guardia: 0..1 (puños arriba), golpe: Andar.Golpe, k: 0..1 avance del golpe,
##   arma: Andar.Arma, apunta: 0..1 (brazo de la pistola al frente),
##   alza: rad hacia arriba al apuntar.
## Cuesta como una pose de caminar; solo se llama a quien está peleando.
static func pelea(c: ConfigAndar, guardia: float, golpe: int, k: float, arma: int,
		apunta: float, alza: float, poses: Array[Transform3D]) -> void:
	var w := maxf(guardia, apunta)
	if golpe >= 0:
		w = maxf(w, smoothstep(0.0, 0.12, k) * (1.0 - smoothstep(0.85, 1.0, k)))
		if golpe == Golpe.DISPARO:
			w = maxf(w, apunta)
	if w <= 0.001:
		return
	if _f.size() != M.NUM_PIEZAS:
		_f.resize(M.NUM_PIEZAS)
	var e := _extension(k) if golpe >= 0 else 0.0
	var torso: Transform3D = poses[M.Pieza.TORSO].orthonormalized()
	var giro := 0.0
	# brazos [izq, der]: adelante, codo, hacia el centro, abrir
	var bi := Vector4(c.guardia_hombro, c.guardia_codo, c.guardia_adentro, 0.12)
	var bd := bi
	if arma == Arma.PISTOLA and (apunta > 0.0 or golpe == Golpe.DISPARO):
		var r := (1.0 - k) * (1.0 - k) * c.retroceso_brazo if golpe == Golpe.DISPARO else 0.0
		bd = Vector4(PI * 0.5 + alza + r, 0.03 + r * 0.6, 0.2, 0.0)
		bi = Vector4(PI * 0.5 - 0.15 + alza + r, c.pistola_codo_apoyo, 0.6, 0.0)
		giro = -0.25
	match golpe:
		Golpe.JAB_DER, Golpe.JAB_IZQ:
			var s := 1.0 if golpe == Golpe.JAB_DER else -1.0
			var jab := Vector4(c.jab_hombro, c.jab_codo, 0.12, 0.0)
			var lleva := bi.lerp(jab, e) if e >= 0.0 else bi + Vector4(e, -e * 1.2, 0.0, 0.0)
			if s > 0.0:
				bd = lleva
			else:
				bi = lleva
			giro = -s * c.jab_giro * e
		Golpe.BATAZO:
			# atrás (cuerda) → barre al frente → regresa
			var barrida := smoothstep(0.22, 0.48, k)
			var vuelta := smoothstep(0.62, 1.0, k)
			giro = lerpf(lerpf(0.0, c.bate_giro_atras, smoothstep(0.0, 0.22, k)), -c.bate_giro_adelante, barrida)
			giro = lerpf(giro, 0.0, vuelta)
			var alto := lerpf(1.9, 1.25, barrida)
			bd = Vector4(alto, 0.5, 0.45, 0.25 * (1.0 - barrida))
			bi = Vector4(alto - 0.1, 0.6, 0.7, 0.0)
	torso = torso * Transform3D(Basis(Vector3.UP, giro), Vector3.ZERO)
	# --- piernas: las de caminar, salvo en la patada
	for p in [M.Pieza.MUSLO_IZQ, M.Pieza.PIERNA_IZQ, M.Pieza.MUSLO_DER, M.Pieza.PIERNA_DER]:
		_f[p] = poses[p]
	if golpe == Golpe.PATADA:
		var muslo := 0.0
		var rodilla := 0.0
		if k < 0.3:
			var t := smoothstep(0.0, 0.3, k)
			muslo = lerpf(0.0, 1.0, t)
			rodilla = lerpf(0.1, c.patada_recogida, t)
		elif k < 0.5:
			var t2 := smoothstep(0.3, 0.5, k)
			muslo = lerpf(1.0, c.patada_muslo, t2)
			rodilla = lerpf(c.patada_recogida, 0.05, t2)
		elif k < 0.65:
			muslo = c.patada_muslo
			rodilla = 0.05
		else:
			var t3 := smoothstep(0.65, 1.0, k)
			muslo = lerpf(c.patada_muslo, 0.0, t3)
			rodilla = lerpf(0.05, 0.1, t3)
		var apoyo := 0.12
		var alto_cad := -_suela(-0.05, apoyo)
		var cadera := Transform3D(Basis(), Vector3(0, alto_cad, 0))
		torso = cadera * Transform3D(Basis(Vector3.UP, 0.25 * muslo) * Basis(Vector3.RIGHT, -c.patada_inclinacion * muslo / c.patada_muslo),
			Vector3(0, M.PELVIS.y - M.CADERA_Y, 0))
		var rod := Vector3(0, M.RODILLA.y - M.CADERA_Y, M.RODILLA.z)
		var m_i := cadera * Transform3D(Basis(Vector3.RIGHT, 0.05), Vector3(-M.CADERA_X, 0, 0))
		var m_d := cadera * Transform3D(Basis(Vector3.RIGHT, -muslo), Vector3(M.CADERA_X, 0, 0))
		_f[M.Pieza.MUSLO_IZQ] = m_i
		_f[M.Pieza.PIERNA_IZQ] = m_i * Transform3D(Basis(Vector3.RIGHT, apoyo), rod)
		_f[M.Pieza.MUSLO_DER] = m_d
		_f[M.Pieza.PIERNA_DER] = m_d * Transform3D(Basis(Vector3.RIGHT, rodilla), rod)
		# brazos abiertos para el equilibrio
		bi = Vector4(0.4, 1.6, 0.1, 0.5 * muslo)
		bd = Vector4(0.3, 1.5, 0.0, 0.5 * muslo)
	_f[M.Pieza.TORSO] = torso
	_brazo(torso, -1.0, bi, M.Pieza.BRAZO_IZQ, M.Pieza.ANTEBRAZO_IZQ)
	_brazo(torso, 1.0, bd, M.Pieza.BRAZO_DER, M.Pieza.ANTEBRAZO_DER)
	for p in M.NUM_PIEZAS:
		poses[p] = poses[p].interpolate_with(_f[p], w) if w < 0.999 else _f[p]


## Brazo de un lado (s: -1 izq, +1 der) con v = (adelante, codo, al centro, abrir).
static func _brazo(torso: Transform3D, s: float, v: Vector4, pieza: int, ante: int) -> void:
	var b := torso * Transform3D(Basis(Vector3.UP, -s * v.z) * Basis(Vector3.RIGHT, -v.x) * Basis(Vector3.BACK, s * v.w),
		Vector3(s * M.HOMBRO.x, M.HOMBRO.y - M.PELVIS.y, M.HOMBRO.z))
	_f[pieza] = b
	_f[ante] = b * Transform3D(Basis(Vector3.RIGHT, -clampf(v.y, 0.0, 2.5)),
		Vector3(s * M.BRAZO_LARGO.x, M.BRAZO_LARGO.y, M.BRAZO_LARGO.z))


## Curva de un golpe: se echa para atrás, suelta rápido, sostiene y regresa.
static func _extension(k: float) -> float:
	if k < 0.22:
		return -0.3 * k / 0.22
	if k < 0.42:
		return lerpf(-0.3, 1.0, (k - 0.22) / 0.2)
	if k < 0.58:
		return 1.0
	return 1.0 - smoothstep(0.58, 1.0, k)
