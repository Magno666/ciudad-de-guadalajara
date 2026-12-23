class_name MobiliarioArroyo
extends RefCounted
## Mobiliario horneado en los cuadros (MultiMesh Mob_<tipo> de
## generar_cuadros.gd) que cae en el ARROYO de una calle (docs/props_arroyo.md):
## postes, semáforos, botes y bancas se esconden; los puestos de comida se
## mueven a la orilla de la banqueta más cercana (o se esconden si no hay).
## Los árboles los ve ArbolesOsm (docs/arboles_calle.md) y los tinacos van en
## azoteas. Usa las calles registradas en ArroyoCalles (3 × 3 cuadros): con
## calles de menos solo puede dejar de quitar, nunca quitar de más.
##
## Se aplica sobre la MultiMesh del cuadro (la de la escena en caché: se
## comparte entre instancias y la respuesta es la misma, así que es idempotente).
## Las transformaciones originales se guardan en la meta "mob_arroyo" de la
## MultiMesh para volver a decidir con más calles (replantado).

## Holgura (m) que pide cada tipo entre su centro y el asfalto. Menos = estorba.
const HOLGURA := {"poste": 0.0, "semaforo": 0.0, "bote": 0.1, "banca": 0.3, "puesto": 0.65}
## Tipos con caja de colisión horneada en «Colision» (generar_cuadros.gd `_poner`
## con colision = true): [medio lado, alto].
const HORNEADOS := {"poste": [0.15, 3.0], "semaforo": [0.15, 3.0], "puesto": [0.6, 2.2]}
## Puesto reubicado: su centro a esta distancia del asfalto (pegado a la
## guarnición; con 2.5 m de banqueta quedan ~1.2 m de paso detrás).
const PUESTO_ORILLA := [0.75, 1.2]
const PUESTO_BUSCAR_M := 10.0
const CAMELLON_M := 4.0
## Banqueta que debe seguir a cada lado del puesto (m, a lo largo de la guarnición).
const PUESTO_LADOS_M := 2.0
## Distancia mínima entre dos puestos (m).
const PUESTO_SEPARACION_M := 3.0
## Calles sin banqueta (generar_cuadros.gd SIN_BANQUETA) o con banqueta que cae
## sobre la avenida (busway, ver docs/arboles_calle.md Pendiente): ahí no se
## pone un puesto.
const SIN_BANQUETA := ["pedestrian", "service", "motorway", "motorway_link", "busway"]
const ESCONDIDO := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3(0, -1000, 0))

static var activo := true   ## --props-en-calle lo apaga (pruebas: como antes)


## ¿Qué hacer con un mueble de `tipo` en `real` (x, z REAL)?
## null = se queda; [Vector2 nueva posición REAL, giro] = se mueve; false = se
## esconde. `ocupados` (REAL): lugares ya tomados por otros puestos.
## Los puestos además se mueven si estorban el paso aunque no estén en la calle:
## el generador los pone al centro de la banqueta de la esquina (justo por donde
## se cruza); van pegados a la guarnición, a media cuadra (`puesto_bien`).
static func decidir(tipo: String, real: Vector2, ocupados: Array = []) -> Variant:
	if not HOLGURA.has(tipo):
		return null
	var o := ArroyoCalles.orilla(real, 3.0)
	var en_calle := float(o[0]) < float(HOLGURA[tipo])
	if tipo == "puesto":
		if not en_calle and puesto_bien(real, o, ocupados):
			ocupados.append(real)
			return null
		var nuevo: Variant = lugar_puesto(real, ocupados)
		if nuevo != null:
			return nuevo
		return false if en_calle else null
	return false if en_calle else null


## ¿Un puesto en `p` (o = ArroyoCalles.orilla(p)) está bien puesto? Centro a
## PUESTO_ORILLA m del asfalto de una calle con banqueta (no el camellón del
## Macrobús), con banqueta a los dos lados a lo largo de la guarnición (no en la
## esquina, donde cruza la gente) y lejos de otro puesto.
static func puesto_bien(p: Vector2, o: Array, ocupados: Array = []) -> bool:
	var d := float(o[0])
	if d < PUESTO_ORILLA[0] or d > PUESTO_ORILLA[1]:
		return false
	var t := int(o[2])
	if t >= 0 and ArroyoCalles.TIPOS[t] in SIN_BANQUETA:
		return false
	var hacia: Vector2 = o[1]
	var lado := Vector2(-hacia.y, hacia.x)
	for s: float in [-PUESTO_LADOS_M, PUESTO_LADOS_M]:
		if float(ArroyoCalles.orilla(p + lado * s, 1.0)[0]) < 0.3:
			return false   # a un lado se acaba la banqueta: esquina o calle que entra
	if ArroyoCalles.cerca_de(p, "busway", CAMELLON_M):
		return false   # el camellón del Macrobús no es banqueta
	for q: Vector2 in ocupados:
		if q.distance_squared_to(p) < PUESTO_SEPARACION_M * PUESTO_SEPARACION_M:
			return false
	return true


## Lugar en la banqueta para un puesto: el más cercano a `real` que cumpla
## `puesto_bien`. [posición REAL, giro (frente -Z hacia la banqueta, de espaldas
## a la calle)] o null.
static func lugar_puesto(real: Vector2, ocupados: Array = []) -> Variant:
	var paso := 0.5
	var r := paso
	while r <= PUESTO_BUSCAR_M:
		var n := maxi(8, roundi(TAU * r / 0.75))
		var mejor: Variant = null
		var mejor_d := INF
		for j in n:
			var p := real + Vector2.from_angle(TAU * j / n) * r
			var o := ArroyoCalles.orilla(p, PUESTO_ORILLA[1] + 0.5)
			var d := float(o[0])
			# (descarte barato antes de las consultas de puesto_bien)
			if d < PUESTO_ORILLA[0] or d > PUESTO_ORILLA[1] or d >= mejor_d:
				continue
			if not puesto_bien(p, o, ocupados):
				continue
			# más pegado a la guarnición primero
			mejor_d = d
			var hacia: Vector2 = o[1]
			mejor = [p, atan2(hacia.x, hacia.y)]   # -Z mira lejos de la calle
		if mejor != null:
			ocupados.append(mejor[0])
			return mejor
		r += paso
	return null


## Aplica el filtro a las MultiMesh Mob_* del cuadro `nodo` (origen REAL de su
## esquina = `origen`), todo en el hilo principal (herramientas y pruebas; el
## juego lo reparte: leer → decidir_todo en un hilo → escribir, ver ArbolesOsm).
static func aplicar(nodo: Node3D, origen: Vector2) -> Dictionary:
	if not activo:
		return {"quitados": {}, "movidos": 0, "cambios": false, "sin_colision": []}
	return escribir(nodo, origen, decidir_todo(leer(nodo), origen))


## Hilo principal: posiciones (ORIGINALES, antes de esconder/mover) de los
## muebles del cuadro. {tipo: [[índice, Transform3D local], ...]}
static func leer(nodo: Node3D) -> Dictionary:
	var out := {}
	if not activo:
		return out
	for tipo: String in HOLGURA:
		var mmi := nodo.get_node_or_null("Mob_" + tipo) as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null:
			continue
		var mm := mmi.multimesh
		var orig: Dictionary = mm.get_meta("mob_arroyo", {})   # índice -> Transform3D original (solo los tocados)
		var lista := []
		for i in mm.instance_count:
			var xf: Transform3D = orig.get(i, mm.get_instance_transform(i))
			if absf(xf.basis.determinant()) < 1e-6:
				continue  # escondido por otro (ColisionesCercanas: tumbado)
			lista.append([i, xf])
		out[tipo] = lista
	return out


## Puro (se puede llamar en un hilo: solo lee ArroyoCalles, con candado):
## {tipo: [[índice, Transform3D original, false | [Vector2 REAL, giro]], ...]}
## solo de los que estorban.
static func decidir_todo(datos: Dictionary, origen: Vector2) -> Dictionary:
	var out := {}
	for tipo: String in datos:
		var lista := []
		var ocupados := []
		for par: Array in datos[tipo]:
			var xf: Transform3D = par[1]
			var que: Variant = decidir(tipo, origen + Vector2(xf.origin.x, xf.origin.z), ocupados)
			if que != null:
				lista.append([par[0], xf, que])
		if not lista.is_empty():
			out[tipo] = lista
	return out


## Hilo principal: aplica lo decidido a las MultiMesh del cuadro. Devuelve
## {quitados: {tipo: n}, movidos: n, cambios: bool, sin_colision: [[Vector2
## local, medio lado, alto], ...]} (cajas horneadas que sobran).
static func escribir(nodo: Node3D, origen: Vector2, decisiones: Dictionary) -> Dictionary:
	var res := {"quitados": {}, "movidos": 0, "cambios": false, "sin_colision": []}
	for tipo: String in decisiones:
		var mmi := nodo.get_node_or_null("Mob_" + tipo) as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null:
			continue
		var mm := mmi.multimesh
		var orig: Dictionary = mm.get_meta("mob_arroyo", {})
		var n := 0
		for d: Array in decisiones[tipo]:
			var i: int = d[0]
			if i >= mm.instance_count:
				continue
			var xf: Transform3D = d[1]
			if not orig.has(i):
				orig[i] = xf
			var nuevo := ESCONDIDO
			if d[2] is Array:
				var q: Vector2 = d[2][0]
				var real := origen + Vector2(xf.origin.x, xf.origin.z)
				var p := q - origen
				nuevo = Transform3D(Basis(Vector3.UP, float(d[2][1])), Vector3(p.x, xf.origin.y + Relieve.altura(q.x, q.y) - Relieve.altura(real.x, real.y), p.y))
				res["movidos"] += 1
			else:
				n += 1
			if mm.get_instance_transform(i) != nuevo:
				mm.set_instance_transform(i, nuevo)
				res["cambios"] = true
			if HORNEADOS.has(tipo):
				res["sin_colision"].append([Vector2(xf.origin.x, xf.origin.z), HORNEADOS[tipo][0], HORNEADOS[tipo][1]])
		mm.set_meta("mob_arroyo", orig)
		if n > 0:
			res["quitados"][tipo] = n
	return res


## En un hilo: quita de las caras de la colisión horneada las cajas de los
## muebles de `cajas` ([Vector2 local, medio lado, alto]): triángulos verticales
## con sus tres vértices a ≤ medio lado·√2 + 5 cm (en x, z) del centro y que
## suben al menos 80 % del alto (así no se lleva guarniciones ni bardas bajas).
static func filtrar_caras(caras: PackedVector3Array, cajas: Array) -> PackedVector3Array:
	var celdas := {}
	for c: Array in cajas:
		var p: Vector2 = c[0]
		var r: float = float(c[1]) * 1.4143 + 0.05
		for x in range(floori(p.x - r), floori(p.x + r) + 1):
			for z in range(floori(p.y - r), floori(p.y + r) + 1):
				var k := Vector2i(x, z)
				if not celdas.has(k):
					celdas[k] = []
				celdas[k].append(c)
	var out := PackedVector3Array()
	out.resize(caras.size())
	var n := 0
	for i in range(0, caras.size() - 2, 3):
		var a := caras[i]
		var b := caras[i + 1]
		var c3 := caras[i + 2]
		var quitar := false
		var lista: Variant = celdas.get(Vector2i(floori(a.x), floori(a.z)))
		if lista != null:
			var alto := maxf(a.y, maxf(b.y, c3.y)) - minf(a.y, minf(b.y, c3.y))
			for c: Array in lista:
				var p: Vector2 = c[0]
				var r: float = float(c[1]) * 1.4143 + 0.05
				if alto >= float(c[2]) * 0.8 and p.distance_to(Vector2(a.x, a.z)) <= r \
						and p.distance_to(Vector2(b.x, b.z)) <= r and p.distance_to(Vector2(c3.x, c3.z)) <= r:
					quitar = true
					break
		if not quitar:
			out[n] = a
			out[n + 1] = b
			out[n + 2] = c3
			n += 3
	out.resize(n)
	return out
