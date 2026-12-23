class_name PeatonesRealistas
extends Node3D
## LOD de los peatones: los más cercanos a la cámara se ven como el jugador
## (Personaje: humano de MakeHuman con esqueleto y las animaciones de la UAL de
## Quaternius) y los demás se quedan en la MultiMesh de piezas de peatones.gd.
##
## - Pool de Personaje por cuerpo (cuerpo_p_*.scn): se crean pocos por cuadro
##   y luego se reciclan (escondidos y sin procesar mientras esperan).
## - Cada `revisar` s se escoge a los `cuantos` más cercanos (entran a menos
##   de radio_entrar, salen a más de radio_salir). En el mismo cuadro en que uno
##   entra, su pieza de la MultiMesh se esconde (peatones.gd escribe escala 0).
## - La lógica sigue siendo la de peatones.gd (rutas, esquivar carros, caer,
##   huir, combate con "vida"): aquí solo se LEE cada persona y se traduce a
##   estados del Personaje (caminar/correr por velocidad, pánico, derribado,
##   levantarse, golpe recibido, morir, guardia y jab de los peleoneros).
## - La ropa sale de la misma fila de paleta que su versión de piezas
##   (VestuarioPeatones.color): playera, pantalón, piel y pelo. Cada personaje
##   tiene su material (uniformes), sin texturas extra.
## Config: ConfigPeatonesRealistas (recursos/peatones/config_realistas.tres).

const Z := ModeloVecino.Zona
const CONFIG_PEATONES := "res://escenas/npc/config_peatones.tres"

var config: ConfigPeatonesRealistas
var _peatones: Node  ## peatones.gd (personas, vestuario, config)
## Un lugar por realista activo: {p, q, tirado, levanta, golpe, vida, giro}
var _slots: Array[Dictionary] = []
var _libres := {}           ## variante → Array[Personaje] escondidos
var _alturas := {}          ## variante → estatura del cuerpo (m)
var _reloj := 0.0
var _crear_resta := 0
## true si cambió quién es realista (peatones.gd recalcula sus buffers).
var cambio := false
## Para medir: personajes creados, activos y µs del último cuadro.
var creados := 0
var costo_us := 0.0


func _init(c: ConfigPeatonesRealistas, dueno: Node) -> void:
	config = c
	_peatones = dueno
	name = "Realistas"


func _ready() -> void:
	# precrear repartido entre los cuerpos de los tipos (según su peso)
	var pesos := {}
	var suma := 0.0
	for t: TipoPeaton in _peatones.config.tipos:
		for v in t.cuerpos:
			pesos[v] = pesos.get(v, 0.0) + t.peso / t.cuerpos.size()
			suma += t.peso / t.cuerpos.size()
	if suma <= 0.0:
		return
	var t0 := Time.get_ticks_usec()
	for v: String in pesos:
		var n := maxi(1, roundi(config.precrear * pesos[v] / suma))
		for i in n:
			_guardar(_crear(v))
	print("peatones realistas: %d personajes precreados en %.0f ms" % [creados, (Time.get_ticks_usec() - t0) / 1000.0])


# ---------------------------------------------------------------- pool

func _crear(v: String) -> Personaje:
	var q := Personaje.new()
	q.config = config.personaje
	q.variante = v
	q.name = "Real_%s_%d" % [v, creados]
	add_child(q)
	creados += 1
	if not _alturas.has(v):
		var base := q.get_node("CuerpoBase")
		_alturas[v] = float(base.get_meta("altura", 1.76))
	return q


func _guardar(q: Personaje) -> void:
	q.visible = false
	q.process_mode = Node.PROCESS_MODE_DISABLED
	if not _libres.has(q.variante):
		_libres[q.variante] = []
	_libres[q.variante].append(q)


func _sacar(v: String) -> Personaje:
	var lista: Array = _libres.get(v, [])
	if not lista.is_empty():
		return lista.pop_back()
	if _crear_resta <= 0:
		return null
	_crear_resta -= 1
	return _crear(v)


# ---------------------------------------------------------------- elegir

## Escoge quién va realista (cada `revisar` s). Llamar antes de _dibujar.
func elegir(delta: float) -> void:
	cambio = false
	_crear_resta = config.crear_por_cuadro
	_reloj -= delta
	if _reloj > 0.0:
		return
	_reloj = config.revisar
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var ojo := cam.global_position
	var personas: Array = _peatones.personas
	# los que ya están: ¿se alejaron?
	for i in range(_slots.size() - 1, -1, -1):
		if (_slots[i].p.pos as Vector3).distance_to(ojo) > config.radio_salir:
			_soltar(i)
	var lejos := 0.0
	var i_lejos := -1
	for i in _slots.size():
		var d := (_slots[i].p.pos as Vector3).distance_to(ojo)
		if d > lejos:
			lejos = d
			i_lejos = i
	# candidatos: cerca, con cuerpo realista y de pie
	var cand: Array = []
	var r2 := config.radio_entrar * config.radio_entrar
	var tipos: Array = _peatones.config.tipos
	for p: Dictionary in personas:
		if p.has("real") or p.get("caido", -1.0) >= 0.0:
			continue
		var t: int = p.get("tipo", -1)
		if t < 0 or (tipos[t] as TipoPeaton).cuerpos.is_empty():
			continue
		var d2 := (p.pos as Vector3).distance_squared_to(ojo)
		if d2 < r2:
			cand.append([d2, p])
	if cand.is_empty():
		return
	cand.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for c in cand:
		var p: Dictionary = c[1]
		if _slots.size() >= config.cuantos:
			# lleno: cambia al más lejano solo si este está mucho más cerca
			if i_lejos < 0 or sqrt(c[0]) > lejos * 0.6:
				break
			_soltar(i_lejos)
			i_lejos = -1
		_tomar(p, tipos[p.tipo])


func _tomar(p: Dictionary, tipo: TipoPeaton) -> void:
	if not p.has("cuerpo_real"):
		p.cuerpo_real = tipo.cuerpos[randi() % tipo.cuerpos.size()]
	var q := _sacar(p.cuerpo_real)
	if q == null:
		return
	q.visible = true
	q.process_mode = Node.PROCESS_MODE_INHERIT
	q.revivir()
	q._cortar_capas()
	q.modo_pie = "suelo"
	q.vestir(colores(p, tipo, _peatones.vestuario))
	var alto: float = _alturas.get(q.variante, 1.76)
	q.scale = (p.get("escala", Vector3.ONE) as Vector3) * (config.estatura_base / alto)
	var giro := _rumbo(p)
	q.global_position = p.pos
	q.rotation = Vector3(0, giro, 0)
	q.velocidad_manual = float(p.get("vel", 0.0))
	p.real = _slots.size()
	_slots.append({"p": p, "q": q, "tirado": false, "levanta": false, "golpe": -1,
		"vida": float(p.get("vida", INF)), "giro": giro})
	cambio = true


func _soltar(i: int) -> void:
	var s: Dictionary = _slots[i]
	(s.p as Dictionary).erase("real")
	_guardar(s.q)
	_slots.remove_at(i)
	for k in range(i, _slots.size()):
		_slots[k].p.real = k
	cambio = true


## Rumbo (rad) al que mira la persona: como en peatones._dibujar.
static func _rumbo(p: Dictionary) -> float:
	var dir: Vector3 = (p.fin as Vector3) - (p.pos as Vector3)
	return float(p.get("giro_huida", p.get("rumbo", atan2(dir.x, dir.z))))


# ---------------------------------------------------------------- cada cuadro

## Mueve y anima a los realistas según su persona. Llamar después de _dibujar
## (que ya puso la altura del piso en p.pos).
func sincronizar(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	var cp: ConfigPeatones = _peatones.config
	var vistos := PackedByteArray()
	vistos.resize(_slots.size())
	for p: Dictionary in _peatones.personas:
		var r: int = p.get("real", -1)
		if r >= 0 and r < _slots.size() and _slots[r].p == p:
			vistos[r] = 1
	for i in range(_slots.size() - 1, -1, -1):
		if vistos[i] == 0:  # la quitaron (se fue, se descargó su cuadro…)
			_soltar(i)
	for s in _slots:
		var p: Dictionary = s.p
		var q: Personaje = s.q
		var caido: float = p.get("caido", -1.0)
		var vida: float = p.get("vida", INF)
		var muerto := vida <= 0.0
		var giro := _rumbo(p)
		if caido >= 0.0:
			if not s.tirado:
				# se va de espaldas en la dirección del empujón (como la MultiMesh)
				var d: Vector3 = p.get("dir_caida", Vector3.FORWARD)
				s.giro = atan2(-d.x, -d.z)
				s.tirado = true
				if muerto:
					q.morir()
				else:
					q.derribar()
			elif muerto and not q._muerto:
				q.morir()
			elif not muerto and not s.levanta and caido >= cp.segundos_caer + cp.segundos_tirado + float(p.get("tirado_extra", 0.0)):
				s.levanta = true
				q.levantar()
			giro = s.giro
		else:
			if s.tirado:
				s.tirado = false
				s.levanta = false
				if q.esta_tirado():
					q.levantar()
			if vida < float(s.vida):
				q.recibir_golpe(randf() < 0.4)
			var pie := "panico" if p.has("susto") and float(p.vel) > config.velocidad_panico else "suelo"
			if q.modo_pie != pie:
				q.modo_pie = pie
			# peleoneros del combate: guardia y jab (Vector3(guardia, golpe, avance))
			if p.has("pelea"):
				var f: Vector3 = p.pelea
				q.guardia_objetivo = f.x
				var golpe := int(f.y)
				if golpe >= 0 and int(s.golpe) < 0:
					q.accion("cross" if golpe == Andar.Golpe.JAB_DER else "jab", 0.42, 0.42)
				s.golpe = golpe
			elif q.guardia_objetivo != 0.0:
				q.guardia_objetivo = 0.0
				s.golpe = -1
			s.giro = lerp_angle(float(s.giro), giro, 1.0 - exp(-config.suavizar_giro * delta))
			giro = s.giro
		s.vida = vida
		q.velocidad_manual = float(p.get("vel", 0.0)) if caido < 0.0 else 0.0
		q.global_position = p.pos
		q.rotation.y = giro
	costo_us = lerpf(costo_us, float(Time.get_ticks_usec() - t0), 0.05)


## Cuántos realistas hay ahora.
func activos() -> int:
	return _slots.size()


## Todos de vuelta a piezas (p. ej. al apagar la opción).
func soltar_todos() -> void:
	for i in range(_slots.size() - 1, -1, -1):
		_soltar(i)


# ---------------------------------------------------------------- ropa

## Colores para Personaje.vestir() desde la fila de paleta de la persona (los
## mismos que su versión de piezas).
static func colores(p: Dictionary, tipo: TipoPeaton, v: VestuarioPeatones) -> Dictionary:
	return _colores(tipo, v.color(p, Z.PLAYERA), v.color(p, Z.PANTALON), v.color(p, Z.ZAPATO),
		v.color(p, Z.PIEL), v.color(p, Z.PELO), v.color(p, Z.DETALLE))


static func _colores(tipo: TipoPeaton, playera: Color, pantalon: Color, zapatos: Color,
		piel: Color, pelo: Color, detalle: Color) -> Dictionary:
	return {
		"camiseta": playera, "short": pantalon, "tenis": zapatos,
		"marino": detalle if tipo.numero >= 0 else Color("2b3240"),
		"piel_color": piel, "tenir_piel": 1.0, "pelo_color": pelo, "tenir_pelo": 1.0,
		"tenir_arriba": tipo.tenir_arriba, "tenir_abajo": tipo.tenir_abajo,
		"tenir_zapatos": tipo.tenir_zapatos, "numero": tipo.numero,
		"pelo": Color.WHITE, "tono_piel": Color.WHITE,
	}


## Todos los cuerpos realistas que usan los tipos de la config del juego.
static func cuerpos_disponibles() -> PackedStringArray:
	var r := PackedStringArray()
	for t: TipoPeaton in (load(CONFIG_PEATONES) as ConfigPeatones).tipos:
		for v in t.cuerpos:
			if not v in r:
				r.append(v)
	return r


## Colores al azar de las listas del primer tipo que usa el cuerpo `v` (pruebas).
static func colores_muestra(v: String, azar: RandomNumberGenerator) -> Dictionary:
	var cfg := load(CONFIG_PEATONES) as ConfigPeatones
	for t: TipoPeaton in cfg.tipos:
		if v in t.cuerpos:
			var uno := func(l: PackedColorArray, si_no: Color) -> Color:
				return l[azar.randi_range(0, l.size() - 1)] if not l.is_empty() else si_no
			return _colores(t, uno.call(t.playera, Color.WHITE), uno.call(t.pantalon, Color.DIM_GRAY),
				uno.call(t.zapatos, Color.BLACK), uno.call(t.piel if not t.piel.is_empty() else cfg.tonos_piel, Color("b98569")),
				uno.call(t.pelo if not t.pelo.is_empty() else cfg.tonos_pelo, Color("302824")),
				uno.call(t.detalle, Color("2b3240")))
	return {}


## Estatura media (m) del primer tipo que usa el cuerpo `v` (pruebas).
static func estatura_muestra(v: String) -> float:
	var cfg := load(CONFIG_PEATONES) as ConfigPeatones
	var base: float = cfg.realistas.estatura_base if cfg.realistas else 1.76
	for t: TipoPeaton in cfg.tipos:
		if v in t.cuerpos:
			return base * (t.alto.x + t.alto.y) * 0.5
	return base
