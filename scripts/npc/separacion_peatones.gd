class_name SeparacionPeatones
extends RefCounted
## Que los peatones (datos de peatones.gd, sin cuerpos físicos) no se traspasen:
## entre sí, con el jugador a pie, con los carros parados y con el mobiliario
## (bancas, postes, semáforos, botes, árboles de banqueta, puestos). Barato:
## - Peatones: rejilla de `celda` m rehecha cada cuadro (cada uno ve las 3×3
##   celdas vecinas). Si se enciman, cada uno se corrige la mitad.
## - Mobiliario: al cargar un cuadro se copian sus Mob_<tipo> a una rejilla en
##   coordenadas REALES (no cambia al recentrar); cada peatón guarda los muebles
##   a su alrededor y la lista se rehace cada `refrescar_muebles` m.
## - Carros parados o lentos (< ConfigPeatones.velocidad_atropello): su caja.
## Todo lo fijo es una caja redondeada (centro, eje, medias medidas, radio).
## Al ver algo adelante (a < `mirar` m) en su camino se hace a un lado: de
## frente con otro peatón, los dos a su derecha; si no, al lado donde ya está.
## Si está muy cerca, además frena (espera). Nunca se aparta más de
## `desvio_max` de la línea de su banqueta, y si quiere pasar de `desvio_libre`
## mide con rayos (Peatones._hasta_pared, sin mobiliario) la pared de ese lado:
## no se sale hacia adentro de los edificios. Ver docs/peatones_separacion.md.

const F := 7  ## floats por obstáculo fijo: x, z, ux, uz, hx, hz, radio
## Celda (m) de la rejilla gruesa de carros parados.
const CELDA_CARROS := 8.0
## Diferencias de clave (_clave) de las 3×3 celdas vecinas.
const VECINOS := [-2097153, -2097152, -2097151, -1, 0, 1, 2097151, 2097152, 2097153]

var cfg: ConfigSeparacionPeatones
var _peat: Node            ## peatones.gd (para _hasta_pared)
var _ciudad: Ciudad
var _rejilla := {}         ## clave entera de celda -> PackedInt32Array de índices en _personas (cada cuadro)
var _personas: Array = []
var _pos := PackedVector3Array()     ## posición de cada persona (cada cuadro)
var _rumbos := PackedVector3Array()  ## hacia dónde camina (cero = parado o tumbado)
var _cuadro := 0
var _detalle2 := 0.0
var _mob := {}             ## Vector2i celda real -> PackedFloat32Array (F floats por mueble, reales)
var _mob_cuadro := {}      ## Vector2i cuadro -> Array[Vector2i] celdas con muebles suyos
var _mob_dueno := {}       ## Vector2i celda -> Array[Vector2i] cuadros que pusieron muebles ahí
var _carros := {}          ## clave de celda gruesa -> PackedFloat32Array de cajas de carros parados (escena)
var _jugador := Vector3.ZERO
var _con_jugador := false
var _version := 0          ## sube al recentrar: las listas de muebles de cada peatón se rehacen
var _origen := Vector3.ZERO
var _por_releer := {}      ## Vector2i cuadro -> [nodo, cuadros esperando] (ArbolesOsm aún no pone sus árboles)
var muebles := 0           ## medición: muebles en la rejilla
var rayos := 0             ## medición: rayos lanzados (límites de banqueta) desde el arranque
var refrescos := 0         ## medición: listas de muebles rehechas desde el arranque
var costo_carga_us := 0    ## medición: µs del último cargar_cuadro


func _init(c: ConfigSeparacionPeatones, peatones: Node, ciudad: Ciudad) -> void:
	cfg = c
	_peat = peatones
	_ciudad = ciudad


# ------------------------------------------------------------ mobiliario

func cargar_cuadro(clave: Vector2i, nodo: Node3D) -> void:
	var t0 := Time.get_ticks_usec()
	descargar_cuadro(clave)
	# ArbolesOsm (en un hilo) cambia luego la MultiMesh de árboles por una con los
	# de parques y plazas (troncos horneados): se relee cuando pone su meta
	if not nodo.has_meta("arboles_osm"):
		_por_releer[clave] = [nodo, 0]
	var celdas: Array[Vector2i] = []
	var cm := cfg.celda_mobiliario
	for nombre: String in cfg.formas.keys() + ["ArbolesOsm"]:
		var tipo := "arbol" if nombre == "ArbolesOsm" else nombre
		var mmi := nodo.get_node_or_null(("Mob_" + tipo) if nombre != "ArbolesOsm" else nombre) as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null:
			continue
		if not cfg.formas.has(tipo):
			continue
		var forma: Vector3 = cfg.formas[tipo]
		var mm := mmi.multimesh
		var rel := nodo.global_transform * mmi.transform
		for i in mm.instance_count:
			var xf := rel * mm.get_instance_transform(i)
			var ux := xf.basis.x.slide(Vector3.UP)
			if ux.length_squared() < 0.0001:
				continue  # escala 0: escondido
			ux = ux.normalized()
			var r := _ciudad.a_real(xf.origin)
			var c := Vector2i(floori(r.x / cm), floori(r.z / cm))
			if not _mob.has(c):
				_mob[c] = PackedFloat32Array()
				_mob_dueno[c] = []
			var lista: PackedFloat32Array = _mob[c]
			lista.append_array([r.x, r.z, ux.x, ux.z, forma.x, forma.y, forma.z])
			_mob[c] = lista
			if not (_mob_dueno[c] as Array).has(clave):
				_mob_dueno[c].append(clave)
				celdas.append(c)
			muebles += 1
	if not celdas.is_empty():
		_mob_cuadro[clave] = celdas
	_version += 1
	costo_carga_us = Time.get_ticks_usec() - t0


func descargar_cuadro(clave: Vector2i) -> void:
	_por_releer.erase(clave)
	if not _mob_cuadro.has(clave):
		return
	# las celdas son de un solo cuadro casi siempre; si la comparte con otro, se
	# quita entera (un mueble del vecino en el borde se pierde hasta recargar)
	for c: Vector2i in _mob_cuadro[clave]:
		if _mob.has(c):
			muebles -= (_mob[c] as PackedFloat32Array).size() / F
		_mob.erase(c)
		_mob_dueno.erase(c)
	_mob_cuadro.erase(clave)
	_version += 1


## Un cuadro por llamada: si ArbolesOsm ya puso sus árboles, se vuelve a leer;
## si tarda más de 600 revisiones (sin ArbolesOsm), se deja como está.
func _releer_arboles() -> void:
	var clave: Vector2i = _por_releer.keys()[0]
	var datos: Array = _por_releer[clave]
	var nodo: Node3D = datos[0]
	_por_releer.erase(clave)
	if not is_instance_valid(nodo) or not nodo.is_inside_tree():
		return
	if nodo.has_meta("arboles_osm"):
		cargar_cuadro(clave, nodo)
	elif int(datos[1]) < 600:
		_por_releer[clave] = [nodo, int(datos[1]) + 1]


func recentrar() -> void:
	_version += 1


## Muebles a menos de `mirar` + 2 m del peatón, en coordenadas de escena.
func _muebles_de(p: Dictionary, pos: Vector3) -> PackedFloat32Array:
	if int(p.get("mob_v", -1)) == _version and pos.distance_squared_to(p.mob_en) < cfg.refrescar_muebles * cfg.refrescar_muebles:
		return p.mob
	var res := PackedFloat32Array()
	var r := pos + _origen
	var alcance := cfg.mirar + cfg.refrescar_muebles + 1.5  # 1.5: media banca/puesto
	var cm := cfg.celda_mobiliario
	var c0 := Vector2i(floori((r.x - alcance) / cm), floori((r.z - alcance) / cm))
	var c1 := Vector2i(floori((r.x + alcance) / cm), floori((r.z + alcance) / cm))
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			var hay: Variant = _mob.get(Vector2i(cx, cz))
			if hay == null:
				continue
			var lista: PackedFloat32Array = hay
			for k in range(0, lista.size(), F):
				var dx := lista[k] - r.x
				var dz := lista[k + 1] - r.z
				if dx * dx + dz * dz > alcance * alcance:
					continue
				res.append_array([lista[k] - _origen.x, lista[k + 1] - _origen.z, lista[k + 2], lista[k + 3],
					lista[k + 4], lista[k + 5], lista[k + 6]])
	refrescos += 1
	p.mob = res
	p.mob_en = pos
	p.mob_v = _version
	return res


# ------------------------------------------------------------ cada cuadro

## Una vez por cuadro, antes de mover a nadie: posiciones y rumbos en arreglos
## (el ciclo de vecinos no toca diccionarios) y la rejilla con claves enteras.
## Carros más lentos que `vel_atropello` (ConfigPeatones.velocidad_atropello)
## son cajas que se rodean: un VehicleBody3D estacionado no siempre queda en
## velocidad 0 (medido en la lap: con el filtro de velocidad_carro_min el carro
## parado no contaba y los atravesaban).
func preparar(personas: Array, jugador: Node3D, carros: Array, vel_atropello: float) -> void:
	_personas = personas
	_origen = _ciudad.origen
	_cuadro += 1
	if not _por_releer.is_empty():
		_releer_arboles()
	_rejilla.clear()
	var n := personas.size()
	_pos.resize(n)
	_rumbos.resize(n)
	var inv := 1.0 / cfg.celda
	for i in n:
		var p: Dictionary = personas[i]
		var pos: Vector3 = p.pos
		_pos[i] = pos
		# rumbo de los que caminan de pie (para seguirlos en fila); cero = parado
		var r := Vector3.ZERO
		if float(p.vel) > 0.2 and float(p.get("caido", -1.0)) < 0.0:
			var d: Vector3 = (p.fin as Vector3) - pos
			d.y = 0.0
			if d.length_squared() > 0.0001:
				r = d.normalized()
		_rumbos[i] = r
		var k := _clave(floori(pos.x * inv), floori(pos.z * inv))
		if _rejilla.has(k):
			var lista: PackedInt32Array = _rejilla[k]
			lista.append(i)
			_rejilla[k] = lista
		else:
			_rejilla[k] = PackedInt32Array([i])
	_con_jugador = jugador.visible and jugador.get("carro") == null
	_jugador = jugador.global_position
	_detalle2 = cfg.distancia_detalle * cfg.distancia_detalle
	# carros parados: cada uno en las celdas gruesas que toca su caja + `mirar`
	_carros.clear()
	var invg := 1.0 / CELDA_CARROS
	for par in carros:
		var c: Carro = par[0]
		if (par[1] as Vector3).length() >= vel_atropello:
			continue
		var g := c.global_position
		var ux := c.global_basis.x.slide(Vector3.UP).normalized()
		var caja := PackedFloat32Array([g.x, g.z, ux.x, ux.z, c.mitad.x, c.mitad.z, 0.0])
		var alcance := c.mitad.x + c.mitad.z + cfg.mirar + cfg.radio + cfg.holgura_carro
		for cx in range(floori((g.x - alcance) * invg), floori((g.x + alcance) * invg) + 1):
			for cz in range(floori((g.z - alcance) * invg), floori((g.z + alcance) * invg) + 1):
				var k := _clave(cx, cz)
				if _carros.has(k):
					var lista: PackedFloat32Array = _carros[k]
					lista.append_array(caja)
					_carros[k] = lista
				else:
					_carros[k] = caja


static func _clave(cx: int, cz: int) -> int:
	return (cx + 1048576) * 2097152 + (cz + 1048576)


## Paso de un peatón que camina hacia `dir` a `vel` m/s, ya con la separación.
## Escribe en `p`: "sep" (Vector2(lateral, freno) de la última revisión),
## "espera" (s frenado) y "rumbo" (hacia dónde se mueve). Lejos del jugador
## (> distancia_detalle) revisa cada `cada_lejos` cuadros y entre tanto usa la última.
func mover(p: Dictionary, i: int, dir: Vector3, vel: float, delta: float) -> Vector3:
	var pos: Vector3 = _pos[i]
	var der := Vector3(-dir.z, 0.0, dir.x)  # derecha de quien camina hacia dir
	var lat := 0.0
	var freno := 1.0
	var empuje := Vector3.ZERO
	var jx := _jugador.x - pos.x
	var jz := _jugador.z - pos.z
	if (i + _cuadro) % cfg.cada_lejos != 0 and jx * jx + jz * jz > _detalle2 and p.has("sep"):
		var guardado: Vector2 = p.sep
		lat = guardado.x
		freno = guardado.y
	else:
		var r := cfg.radio
		var rr := 2.0 * r
		var paso := rr + cfg.holgura
		var mirar := cfg.mirar
		var mirar2 := mirar * mirar
		var empate := cfg.empate
		var inv := 1.0 / cfg.celda
		var k0 := _clave(floori(pos.x * inv), floori(pos.z * inv))
		# --- otros peatones (3×3 celdas)
		for dk: int in VECINOS:
			var lista: Variant = _rejilla.get(k0 + dk)
			if lista == null:
				continue
			for j: int in lista:
				if j == i:
					continue
				var qp := _pos[j]
				var rx := qp.x - pos.x
				var rz := qp.z - pos.z
				var d2 := rx * rx + rz * rz
				if d2 > mirar2:
					continue
				if d2 < rr * rr:
					var d := sqrt(d2)
					var fuera := Vector3(-rx, 0.0, -rz) / d if d > 0.001 else der * (1.0 if i < j else -1.0)
					empuje += fuera * (rr - d) * cfg.rigidez
				var adelante := rx * dir.x + rz * dir.z
				if adelante <= 0.0:
					continue
				var l := rx * der.x + rz * der.z
				if absf(l) >= paso:
					continue
				# ¿camina para el mismo lado? lo sigue en fila (sin rebasar)
				var qr := _rumbos[j]
				if qr.x * dir.x + qr.z * dir.z > 0.5:
					if absf(l) < rr:
						freno = minf(freno, clampf((adelante - rr) / cfg.distancia_fila, 0.0, 1.0))
					continue
				lat += (-signf(l) if absf(l) > empate else 1.0) * (1.0 - adelante / mirar)
				if absf(l) < rr:
					freno = minf(freno, clampf((adelante - rr) / cfg.distancia_frenar, 0.0, 1.0))
		# --- el jugador a pie (él empuja: se corrige todo el encimamiento)
		if _con_jugador:
			var d2 := jx * jx + jz * jz
			if d2 < mirar2:
				var d := sqrt(d2)
				var rj := r + cfg.radio_jugador
				if d < rj:
					var fuera := Vector3(-jx, 0.0, -jz) / d if d > 0.001 else der
					empuje += fuera * (rj - d)
				var adelante := jx * dir.x + jz * dir.z
				var l := jx * der.x + jz * der.z
				if adelante > 0.0 and absf(l) < rj + cfg.holgura:
					lat += (-signf(l) if absf(l) > empate else 1.0) * (1.0 - adelante / mirar)
					if absf(l) < rj:
						freno = minf(freno, clampf((adelante - rj) / cfg.distancia_frenar, 0.0, 1.0))
		# --- lo fijo: carros parados y muebles
		var fijo := Vector4(lat, freno, 0.0, 0.0)
		if not _carros.is_empty():
			var cajas: Variant = _carros.get(_clave(floori(pos.x / CELDA_CARROS), floori(pos.z / CELDA_CARROS)))
			if cajas != null:
				fijo = _fijos(cajas, pos, dir, der, r + cfg.holgura_carro, fijo, empuje)
				empuje = _empuje_fijo
		var mob := _muebles_de(p, pos)
		if not mob.is_empty():
			fijo = _fijos(mob, pos, dir, der, r, fijo, empuje)
			empuje = _empuje_fijo
		lat = fijo.x
		freno = fijo.y
		p.sep = Vector2(lat, freno)
	# --- moverse
	var mov := dir * (vel * freno * delta) + der * (clampf(lat, -1.0, 1.0) * cfg.velocidad_lateral * delta) + empuje
	mov.y = 0.0
	mov = _en_banqueta(p, pos, mov, absf(lat) < 0.01 and empuje.length_squared() < 0.0001, delta)
	if freno < 0.15:
		p.espera = float(p.get("espera", 0.0)) + delta
	elif p.has("espera"):
		var e := float(p.espera) - delta
		if e > 0.0:
			p.espera = e
		else:
			p.erase("espera")
	if mov.length_squared() > 0.000025:
		var meta := atan2(mov.x, mov.z)
		p.rumbo = lerp_angle(float(p.get("rumbo", meta)), meta, 1.0 - exp(-cfg.suavizar_giro * delta))
	return mov


var _empuje_fijo := Vector3.ZERO

## Cajas redondeadas fijas (F floats c/u): empuje fuera y hacerse a un lado.
## Devuelve Vector4(lat, freno, -, -); el empuje acumulado queda en _empuje_fijo.
func _fijos(obs: PackedFloat32Array, pos: Vector3, dir: Vector3, der: Vector3, r: float,
		acc: Vector4, empuje: Vector3) -> Vector4:
	var lat := acc.x
	var freno := acc.y
	var lejos := cfg.mirar + r
	for k in range(0, obs.size(), F):
		var rx := obs[k] - pos.x
		var rz := obs[k + 1] - pos.z
		var hx := obs[k + 4]
		var hz := obs[k + 5]
		var rad := obs[k + 6]
		# media diagonal de la caja: un camión parado mide 12 m (antes se brincaba
		# viendo solo su centro y lo atravesaban por las puntas)
		var tam := lejos + hx + hz + rad
		if absf(rx) > tam or absf(rz) > tam:
			continue
		var ux := obs[k + 2]
		var uz := obs[k + 3]
		# punto del núcleo (caja sin el radio) más cercano al peatón
		var lx := -(rx * ux + rz * uz)       # peatón en coordenadas del mueble
		var lz := -(rx * -uz + rz * ux)
		var qx := clampf(lx, -hx, hx)
		var qz := clampf(lz, -hz, hz)
		var wx := (qx - lx) * ux + (qz - lz) * -uz   # del peatón al núcleo, en el mundo
		var wz := (qx - lx) * uz + (qz - lz) * ux
		var dn := sqrt(wx * wx + wz * wz)
		var d := dn - rad                   # al contorno
		if d < r:
			if dn > 0.001:
				empuje -= Vector3(wx, 0.0, wz) / dn * (r - d)
			else:
				# adentro del núcleo: sale por el lado más corto
				var sx := hx - absf(lx)
				var sz := hz - absf(lz)
				if sx < sz:
					var s := signf(lx) if lx != 0.0 else 1.0
					empuje += Vector3(ux, 0.0, uz) * s * (sx + rad + r)
				else:
					var s := signf(lz) if lz != 0.0 else 1.0
					empuje += Vector3(-uz, 0.0, ux) * s * (sz + rad + r)
		if dn > 0.001:
			# punto del contorno más cercano
			var sx := wx - wx / dn * rad
			var sz := wz - wz / dn * rad
			var adelante := sx * dir.x + sz * dir.z
			if adelante > 0.0 and adelante < cfg.mirar:
				var l := sx * der.x + sz * der.z
				if absf(l) < r + cfg.holgura:
					# al lado donde ya está; si va justo al punto, según el centro
					var lc := rx * der.x + rz * der.z
					var lado := -signf(l) if absf(l) > cfg.empate else (-signf(lc) if absf(lc) > cfg.empate else 1.0)
					lat += lado * (1.0 - adelante / cfg.mirar)
					if absf(l) < r:
						freno = minf(freno, clampf((adelante - r) / maxf(cfg.distancia_frenar, 0.01), 0.0, 1.0))
	_empuje_fijo = empuje
	return Vector4(lat, freno, 0.0, 0.0)


## Que el paso no lo saque de la banqueta: lateral (respecto a la línea
## inicio→fin) a lo más desvio_max, o hasta la pared que midan los rayos. Si no
## esquiva nada, regresa poco a poco a la línea.
func _en_banqueta(p: Dictionary, pos: Vector3, mov: Vector3, volver: bool, delta: float) -> Vector3:
	var a: Vector3 = p.inicio
	var b: Vector3 = p.fin
	var ab := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var largo := ab.length()
	if largo < 0.1:
		return mov
	var u := ab / largo
	var n := Vector3(-u.z, 0.0, u.x)
	var o0 := (pos.x - a.x) * n.x + (pos.z - a.z) * n.z
	if volver and absf(o0) > 0.02:
		mov -= n * signf(o0) * minf(cfg.velocidad_volver * delta, absf(o0))
	var o1 := o0 + mov.x * n.x + mov.z * n.z
	var lim_der := cfg.desvio_max
	var lim_izq := cfg.desvio_max
	if absf(o1) > cfg.desvio_libre and absf(o1) > absf(o0):
		var lim := _limites(p, pos, a, u, n)
		lim_izq = lim.x
		lim_der = lim.y
	if o1 > lim_der and o1 > o0:
		mov -= n * (o1 - maxf(lim_der, o0))
	elif o1 < -lim_izq and o1 < o0:
		mov -= n * (o1 - minf(-lim_izq, o0))
	return mov


## Vector2(izquierda, derecha): cuánto se puede apartar de la línea sin pared.
func _limites(p: Dictionary, pos: Vector3, a: Vector3, u: Vector3, n: Vector3) -> Vector2:
	if p.has("lim") and (p.lim_fin as Vector3) == (p.fin as Vector3) \
			and pos.distance_squared_to(p.lim_en) < cfg.revisar_cada * cfg.revisar_cada:
		return p.lim
	var base := a + u * ((pos - a).dot(u))
	base.y = pos.y
	var largo := cfg.desvio_max + cfg.radio
	rayos += 2
	var der: float = _peat._hasta_pared(base, n, largo)
	var izq: float = _peat._hasta_pared(base, -n, largo)
	var lim := Vector2(maxf(0.0, izq - cfg.radio - 0.05), maxf(0.0, der - cfg.radio - 0.05))
	lim = Vector2(minf(lim.x, cfg.desvio_max), minf(lim.y, cfg.desvio_max))
	p.lim = lim
	p.lim_en = pos
	p.lim_fin = p.fin
	return lim
