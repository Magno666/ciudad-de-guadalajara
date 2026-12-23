class_name EstadiosTransporte
extends RefCounted
## Estadios de la ZMG (docs/transporte.md, «Estadios»): gradería escalonada
## entre la cancha y la huella de OSM, fachada con accesos, techumbre (la
## tribuna principal o completa), cancha con sus líneas y porterías, pista de
## tartán (atletismo), torres de luz y marcador. Todo en la malla del cuadro
## (MallaTransporte: 1 draw call) con cajas de colisión.
## Datos: "estadios" de mapa/transporte/transporte.json (extraer_transporte.py).
## Los edificios del mapa que caen dentro de la huella (OSM los trae como
## cajas de 3–10 m) se tapan: la gradería y la cancha nunca quedan abajo de
## ellos (se suben a su altura); lo que sobresale pasa por palco/escalera.

const N := 96                 ## muestras alrededor
const FILA := 0.85            ## m de huella de cada escalón
const VERDE_A := Color(0.24, 0.50, 0.20)
const VERDE_B := Color(0.28, 0.56, 0.23)
const TARTAN := Color(0.62, 0.24, 0.17)
const BLANCO := Color(0.93, 0.93, 0.9)
const CONCRETO := Color(0.66, 0.65, 0.62)
const CONCRETO_OSC := Color(0.48, 0.47, 0.45)
const HUECO := Color(0.06, 0.06, 0.07)
const METAL := Color(0.30, 0.32, 0.35)
const TECHO := Color(0.88, 0.89, 0.9)
const ARENA := Color(0.80, 0.68, 0.46)
const PASTO_TALUD := Color(0.30, 0.48, 0.22)


## Datos del JSON -> diccionario listo para armar (polígonos como Packed*).
static func desde_json(e: Dictionary) -> Dictionary:
	var eds := []
	for b: Dictionary in e.get("edificios", []):
		var p := _poly(b["p"])
		if p.size() >= 3:
			eds.append([_caja(p), p, float(b.get("h", 3.3))])
	var cols := []
	for c in e.get("asientos", ["#a0a0a0", "#c04040"]):
		cols.append(Color.from_string(str(c), Color.GRAY))
	return {"nombre": e["nombre"], "tipo": e.get("tipo", "futbol"), "alto": float(e.get("alto", 12.0)),
		"techo": str(e.get("techo", "")), "talud": bool(e.get("talud", false)), "asientos": cols,
		"poly": _poly(e["poly"]), "cancha": _poly(e.get("cancha", [])), "edificios": eds,
		"centro": Vector2(float(e["centro"][0]), float(e["centro"][1]))}


static func _poly(a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in a:
		out.append(Vector2(float(q[0]), float(q[1])))
	return out


static func _caja(p: PackedVector2Array) -> Rect2:
	var r := Rect2(p[0], Vector2.ZERO)
	for q in p:
		r = r.expand(q)
	return r


## Altura de los edificios del mapa (sobre el terreno) que tapan el punto.
static func _tapa(est: Dictionary, q: Vector2) -> float:
	var h := 0.0
	for b: Array in est["edificios"]:
		if (b[0] as Rect2).grow(0.5).has_point(q) and Geometry2D.is_point_in_polygon(q, b[1]):
			h = maxf(h, b[2])
	return h


## Ejes de la cancha: u (largo) y v (ancho) unitarios, centro y medios lados.
static func _ejes(est: Dictionary) -> Dictionary:
	var pts: PackedVector2Array = est["cancha"] if (est["cancha"] as PackedVector2Array).size() >= 4 else est["poly"]
	var c := Vector2.ZERO
	for q in pts:
		c += q
	c /= pts.size()
	# rectángulo mínimo: probando la dirección de cada lado
	var mejor := INF
	var u := Vector2(1, 0)
	var med := Vector2(50, 30)
	var cen := c
	for i in pts.size():
		var d := pts[(i + 1) % pts.size()] - pts[i]
		if d.length() < 2.0:
			continue
		d = d.normalized()
		var v := Vector2(-d.y, d.x)
		var a0 := INF
		var a1 := -INF
		var b0 := INF
		var b1 := -INF
		for q in pts:
			var a := (q - c).dot(d)
			var b := (q - c).dot(v)
			a0 = minf(a0, a)
			a1 = maxf(a1, a)
			b0 = minf(b0, b)
			b1 = maxf(b1, b)
		var area := (a1 - a0) * (b1 - b0)
		if area < mejor:
			mejor = area
			if a1 - a0 >= b1 - b0:
				u = d
				med = Vector2((a1 - a0) * 0.5, (b1 - b0) * 0.5)
			else:
				u = v
				med = Vector2((b1 - b0) * 0.5, (a1 - a0) * 0.5)
			cen = c + d * (a0 + a1) * 0.5 + v * (b0 + b1) * 0.5
	return {"c": cen, "u": u, "v": Vector2(-u.y, u.x), "med": med}


## Contorno interior (donde empieza la gradería) en coordenadas locales (u, v):
## rectángulo redondeado / óvalo / círculo según el tipo.
static func _interior(tipo: String, med: Vector2, sin_cancha: bool, poly_med: Vector2) -> Dictionary:
	match tipo:
		"atletismo":
			# pista de 400 m: radio 36.5 m + 8 carriles de 1.22 m alrededor del campo
			var r := maxf(med.y, 36.5) + 10.5
			var a := maxf(med.x, 50.0) + 10.5
			return {"a": a, "b": r, "r": r}
		"toros":
			var rr := maxf(med.x, med.y) + 2.5
			return {"a": rr, "b": rr, "r": rr}
		"velodromo":
			var b := (poly_med.y if sin_cancha else med.y) * 0.72
			var a2 := (poly_med.x if sin_cancha else med.x) * 0.72
			return {"a": a2, "b": b, "r": b}
		_:
			var mx := clampf(med.x, 45.0, 56.0)
			var my := clampf(med.y, 30.0, 38.0)
			return {"a": mx + 6.0, "b": my + 5.0, "r": 9.0}


## Punto del contorno redondeado (medios lados a, b; radio de esquina r) en la
## dirección del ángulo t (local).
static func _contorno(f: Dictionary, t: float) -> Vector2:
	var a: float = f["a"]
	var b: float = f["b"]
	var r: float = minf(f["r"], minf(a, b))
	var d := Vector2(cos(t), sin(t))
	# bisección sobre la distancia: dentro del rectángulo redondeado
	var lo := 0.0
	var hi := a + b
	for i in 24:
		var m := (lo + hi) * 0.5
		var p := d * m
		var q := Vector2(absf(p.x) - (a - r), absf(p.y) - (b - r))
		var dentro := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - r <= 0.0
		if dentro:
			lo = m
		else:
			hi = m
	return d * lo


## Distancia desde c en la dirección d hasta la huella (la intersección más
## lejana con sus lados; -1 si no hay).
static func _hasta_huella(poly: PackedVector2Array, c: Vector2, d: Vector2) -> float:
	var mejor := -1.0
	var lejos := c + d * 3000.0
	for i in poly.size():
		var x: Variant = Geometry2D.segment_intersects_segment(c, lejos, poly[i], poly[(i + 1) % poly.size()])
		if x != null:
			mejor = maxf(mejor, c.distance_to(x))
	return mejor


static func armar(m: MallaTransporte, raiz: Node3D, est: Dictionary, origen: Vector3, letrero: Callable) -> void:
	var ej := _ejes(est)
	var c: Vector2 = ej["c"]
	var u: Vector2 = ej["u"]
	var v: Vector2 = ej["v"]
	var tipo: String = est["tipo"]
	var poly: PackedVector2Array = est["poly"]
	var pm := _ejes({"cancha": PackedVector2Array(), "poly": poly})["med"] as Vector2
	var forma := _interior(tipo, ej["med"], (est["cancha"] as PackedVector2Array).size() < 4, pm)
	var H: float = est["alto"]
	var cols: Array = est["asientos"]
	var a2l := func(q: Vector2) -> Vector2: return c + u * q.x + v * q.y
	var o2 := Vector2(origen.x, origen.z)
	# nivel de la cancha: arriba del terreno en sus esquinas y de lo que la tape
	var piso := -INF
	var piso_min := INF
	for q: Vector2 in [Vector2(forma["a"], forma["b"]), Vector2(-forma["a"], forma["b"]), Vector2(forma["a"], -forma["b"]), Vector2(-forma["a"], -forma["b"]), Vector2.ZERO]:
		var w: Vector2 = a2l.call(q * 0.9)
		var g := Relieve.altura(w.x, w.y)
		piso = maxf(piso, g + _tapa(est, w))
		piso_min = minf(piso_min, g)
	piso += 0.08
	var y0 := piso  # absoluta (P resta origen.y)
	var P := func(q: Vector2, y: float) -> Vector3: return Vector3(q.x - o2.x, y - origen.y, q.y - o2.y)
	# ---------------- muestras alrededor: borde interior, huella, alto
	var dentro: Array[Vector2] = []
	var fuera: Array[Vector2] = []
	var prof: Array[float] = []
	var suelo_fuera: Array[float] = []
	var talud_fuera: Array[Vector2] = []   ## con talud (volcán de pasto): la huella es el pie del talud
	for i in N:
		var t := TAU * i / N
		var pl := _contorno(forma, t)
		var pin: Vector2 = a2l.call(pl)
		var dir := (pin - c).normalized()
		var dh := _hasta_huella(poly, c, dir)
		var di := pin.distance_to(c)
		var depth := dh - di
		if tipo == "toros" or tipo == "velodromo":
			depth = maxf(depth, 8.0)
		var pout := c + dir * (di + maxf(depth, 0.0))
		talud_fuera.append(pout)
		if est["talud"]:
			depth *= 0.62
			pout = c + dir * (di + maxf(depth, 0.0))
		dentro.append(pin)
		fuera.append(pout)
		prof.append(depth)
		suelo_fuera.append(Relieve.altura(pout.x, pout.y))
	# filas: las mismas en toda la vuelta (de hondo variable)
	var hondos := prof.duplicate()
	hondos.sort()
	var med_prof: float = hondos[hondos.size() / 2]
	var filas := clampi(roundi(med_prof / FILA), 4, 60)
	var pendiente := 0.62
	var alto_frente := 1.6
	# tribuna principal: el lado largo (v+ o v-) con más fondo
	var fondo_mas := 0.0
	var fondo_menos := 0.0
	for i in N:
		var lado := (dentro[i] - c).dot(v)
		if lado > 0.0:
			fondo_mas += prof[i]
		else:
			fondo_menos += prof[i]
	var signo_principal := 1.0 if fondo_mas >= fondo_menos else -1.0
	var alturas: Array = []   ## por muestra: alto de cada fila (relativo a y0) — filas + 1 valores
	var cima: Array[float] = []
	for i in N:
		var hs := PackedFloat32Array()
		var depth := prof[i]
		var Hi := clampf(depth * pendiente, 0.0, H) if depth > 4.0 else 0.0
		for k in filas + 1:
			var f := float(k) / filas
			var q := dentro[i].lerp(fuera[i], f)
			var h := alto_frente + Hi * f if Hi > 0.0 else alto_frente
			# arriba de lo que el mapa tenga ahí (cajas de OSM)
			var g := Relieve.altura(q.x, q.y)
			var tp := _tapa(est, q)
			if tp > 0.0:
				h = maxf(h, g + tp + 0.25 - piso)
			hs.append(h)
		alturas.append(hs)
		cima.append(hs[filas])
	# ---------------- gradería (escalones: huella + peralte) y fachada
	var gris_pasillo := CONCRETO.lightened(0.05)
	for i in N:
		var j := (i + 1) % N
		if prof[i] <= 4.0 and prof[j] <= 4.0:
			continue
		var pasillo := i % 8 == 0
		var hs_i: PackedFloat32Array = alturas[i]
		var hs_j: PackedFloat32Array = alturas[j]
		for k in filas:
			var f0 := float(k) / filas
			var f1 := float(k + 1) / filas
			var a0 := dentro[i].lerp(fuera[i], f0)
			var a1 := dentro[i].lerp(fuera[i], f1)
			var b0 := dentro[j].lerp(fuera[j], f0)
			var b1 := dentro[j].lerp(fuera[j], f1)
			var ya := y0 + hs_i[k + 1]
			var yb := y0 + hs_j[k + 1]
			var col: Color = cols[0]
			var banda := k >= filas * 0.45 and k < filas * 0.55
			if banda or (i / 8) % 5 == 2:
				col = cols[1]
			if pasillo:
				col = gris_pasillo
			elif k % 2 == 1:
				col = col.darkened(0.07)
			# vomitorio: boca oscura a un tercio de la gradería
			if not pasillo and i % 12 == 6 and (k == filas / 3 or k == filas / 3 + 1):
				col = HUECO
			# huella (horizontal) y peralte (vertical, de la fila anterior a ésta)
			m.quad(P.call(a0, ya), P.call(a1, ya), P.call(b1, yb), P.call(b0, yb), col)
			var ya0 := y0 + hs_i[k]
			var yb0 := y0 + hs_j[k]
			m.quad(P.call(a0, ya0), P.call(a0, ya), P.call(b0, yb), P.call(b0, yb0), CONCRETO_OSC if not pasillo else CONCRETO)
		# muro del frente (cancha -> primera fila) y pretil
		var fi := dentro[i]
		var fj := dentro[j]
		m.quad(P.call(fi, piso_min - 0.5), P.call(fj, piso_min - 0.5), P.call(fj, y0 + hs_j[0]), P.call(fi, y0 + hs_i[0]), CONCRETO.darkened(0.1))
		# fachada: de la última fila al piso de afuera (o talud de pasto)
		var oi := fuera[i]
		var oj := fuera[j]
		var top_i := y0 + cima[i]
		var top_j := y0 + cima[j]
		if est["talud"]:
			var ti := talud_fuera[i]
			var tj := talud_fuera[j]
			# mismo giro que la fachada (de abajo hacia arriba): la normal hacia afuera
			# (al revés salía oscuro, iluminado por dentro)
			m.quad(P.call(ti, Relieve.altura(ti.x, ti.y) - 0.3), P.call(tj, Relieve.altura(tj.x, tj.y) - 0.3),
				P.call(oj, top_j + 0.6), P.call(oi, top_i + 0.6), PASTO_TALUD.darkened(0.06 * float(i % 2)))
		else:
			var gi := suelo_fuera[i] - 0.3
			var gj := suelo_fuera[j] - 0.3
			m.quad(P.call(oi, gi), P.call(oj, gj), P.call(oj, top_j + 1.1), P.call(oi, top_i + 1.1), CONCRETO)
			# franjas horizontales (losas de cada nivel) y accesos con reja
			var niveles := int((cima[i] + 1.0) / 4.5)
			for nv in range(1, niveles + 1):
				var yy := minf(y0 + nv * 4.5, top_i)
				var off := (oi - c).normalized() * 0.15
				m.quad(P.call(oi + off, yy - 0.35), P.call(oj + off, yy - 0.35), P.call(oj + off, yy), P.call(oi + off, yy), CONCRETO_OSC)
			if i % 6 == 3 and cima[i] > 3.0:
				var off2 := (oi - c).normalized() * 0.08
				var mi := oi.lerp(oj, 0.15) + off2
				var mj := oi.lerp(oj, 0.85) + off2
				m.quad(P.call(mi, gi + 0.3), P.call(mj, gj + 0.3), P.call(mj, gj + 3.6), P.call(mi, gi + 3.6), HUECO)
				m.quad(P.call(mi + off2, gi + 3.6), P.call(mj + off2, gj + 3.6), P.call(mj + off2, gj + 4.0), P.call(mi + off2, gi + 4.0), cols[1])
		# pretil arriba
		m.quad(P.call(oi, top_i), P.call(oj, top_j), P.call(oj, top_j + 1.1), P.call(oi, top_i + 1.1), CONCRETO.lightened(0.05))
		# colisión: la fachada (de afuera) y la gradería como rampa
		if true:
			var cen := (oi + oj) * 0.5
			var alto_f := maxf(top_i, top_j) + 1.1 - minf(suelo_fuera[i], suelo_fuera[j])
			var largo := oi.distance_to(oj) + 0.4
			var dd := (oj - oi).normalized()
			var base := Basis(Vector3(dd.x, 0, dd.y), Vector3.UP, Vector3(-dd.y, 0, dd.x))
			m.cajas.append([Transform3D(base.orthonormalized(), P.call(cen, minf(suelo_fuera[i], suelo_fuera[j]) + alto_f * 0.5)), Vector3(largo, alto_f, 0.6)])
	# ---------------- techumbre
	var techo: String = est["techo"]
	if techo != "":
		for i in N:
			var j := (i + 1) % N
			if prof[i] <= 6.0 or prof[j] <= 6.0:
				continue
			var lado := (dentro[i] - c).dot(v) * signo_principal
			var lu := absf((dentro[i] - c).dot(u))
			if techo == "principal" and (lado <= 0.0 or lu > float(forma["a"]) * 0.95):
				continue
			var vuelo := 0.62 if techo == "principal" else 0.72
			var yi := y0 + cima[i] + 5.0
			var yj := y0 + cima[j] + 5.0
			var ri := fuera[i].lerp(dentro[i], vuelo)
			var rj := fuera[j].lerp(dentro[j], vuelo)
			var bi := fuera[i] + (fuera[i] - c).normalized() * 1.0
			var bj := fuera[j] + (fuera[j] - c).normalized() * 1.0
			m.quad(P.call(bi, yi), P.call(bj, yj), P.call(rj, yj + 1.8), P.call(ri, yi + 1.8), TECHO)
			m.quad(P.call(ri, yi + 1.8), P.call(rj, yj + 1.8), P.call(rj, yj + 1.1), P.call(ri, yi + 1.1), METAL)
			# armadura: cada 4 muestras una viga y una columna atrás
			if i % 4 == 0:
				m.viga(P.call(bi, yi + 0.6), P.call(ri, yi + 2.4), 0.5, 1.0, METAL)
				m.poste(P.call(bi, suelo_fuera[i] - 0.2), yi - suelo_fuera[i] + 0.8, 0.7, METAL.lightened(0.1), true)
				if techo == "completo" and i % 8 == 0:
					# luminarias bajo el borde del techo
					m.caja(P.call(ri.lerp(bi, 0.05), yi + 1.0), Basis.IDENTITY, Vector3(1.6, 0.3, 1.6), Color(1.0, 0.98, 0.85))
	# ---------------- cancha / pista / ruedo
	var fondo_col := VERDE_A.darkened(0.08)
	if tipo == "toros":
		fondo_col = ARENA
	elif tipo == "atletismo":
		fondo_col = TARTAN
	# velódromo: el centro (dentro de la pista peraltada) es pasto, como el real
	var cen3: Vector3 = P.call(c, piso)
	for i in N:
		var j := (i + 1) % N
		m.tri(cen3, P.call(dentro[i], piso), P.call(dentro[j], piso), fondo_col)
	if piso - piso_min > 0.4:
		m.cajas.append([Transform3D(Basis(Vector3(u.x, 0, u.y), Vector3.UP, Vector3(v.x, 0, v.y)).orthonormalized(), cen3 - Vector3(0, 0.25, 0)),
			Vector3(float(forma["a"]) * 2.0, 0.5, float(forma["b"]) * 2.0)])
	var bU := Vector3(u.x, 0, u.y)
	var bV := Vector3(v.x, 0, v.y)
	var base_c := Basis(bU, Vector3.UP, bV)
	match tipo:
		"futbol", "atletismo":
			var lx := 52.5
			var ly := 34.0
			if tipo == "futbol":
				lx = clampf(float(forma["a"]) - 6.5, 45.0, 52.5)
				ly = clampf(float(forma["b"]) - 5.5, 30.0, 34.0)
			else:
				# carriles de la pista
				for carril in 9:
					var fr := {"a": float(forma["a"]) - 10.5 + 0.6 + carril * 1.22, "b": float(forma["b"]) - 10.5 + 0.6 + carril * 1.22,
						"r": float(forma["b"]) - 10.5 + 0.6 + carril * 1.22}
					var prev := Vector2.ZERO
					for s in 65:
						var p2: Vector2 = a2l.call(_contorno(fr, TAU * s / 64.0))
						if s > 0:
							m.viga(P.call(prev, piso + 0.02), P.call(p2, piso + 0.02), 0.06, 0.02, BLANCO, false, false)
						prev = p2
				# campo interior (pasto) dentro de la pista
				var campo := {"a": float(forma["a"]) - 10.5, "b": float(forma["b"]) - 10.5, "r": float(forma["b"]) - 10.5}
				for s in 64:
					var pa: Vector2 = a2l.call(_contorno(campo, TAU * s / 64.0))
					var pb: Vector2 = a2l.call(_contorno(campo, TAU * (s + 1) / 64.0))
					m.tri(cen3 + Vector3(0, 0.01, 0), P.call(pa, piso + 0.01), P.call(pb, piso + 0.01), VERDE_A.darkened(0.05))
			# franjas de pasto cortado
			var franjas := 18
			for f in franjas:
				var x0 := -lx + 2.0 * lx * f / franjas
				var x1 := -lx + 2.0 * lx * (f + 1) / franjas
				var col := VERDE_A if f % 2 == 0 else VERDE_B
				m.quad(cen3 + bU * x0 - bV * ly + Vector3(0, 0.02, 0), cen3 + bU * x1 - bV * ly + Vector3(0, 0.02, 0),
					cen3 + bU * x1 + bV * ly + Vector3(0, 0.02, 0), cen3 + bU * x0 + bV * ly + Vector3(0, 0.02, 0), col)
			_lineas_futbol(m, cen3 + Vector3(0, 0.03, 0), bU, bV, lx, ly)
		"toros":
			# barrera de madera roja alrededor del ruedo
			for i in N:
				var j := (i + 1) % N
				var a0 := dentro[i].lerp(c, 0.04)
				var b0 := dentro[j].lerp(c, 0.04)
				m.quad(P.call(a0, piso), P.call(b0, piso), P.call(b0, piso + 1.4), P.call(a0, piso + 1.4), Color(0.55, 0.12, 0.1))
				if i % 2 == 0:
					m.viga(P.call(a0, piso + 1.45), P.call(b0, piso + 1.45), 0.25, 0.1, Color(0.95, 0.95, 0.9))
		"velodromo":
			# peralte de la pista: banda inclinada (más en las curvas)
			for i in N:
				var j := (i + 1) % N
				var curva_i := absf((dentro[i] - c).normalized().dot(u))
				var curva_j := absf((dentro[j] - c).normalized().dot(u))
				var ancho := 7.0
				var ai := dentro[i].lerp(c, ancho / maxf(dentro[i].distance_to(c), 1.0))
				var aj := dentro[j].lerp(c, ancho / maxf(dentro[j].distance_to(c), 1.0))
				var hi := 1.0 + 4.0 * curva_i * curva_i
				var hj := 1.0 + 4.0 * curva_j * curva_j
				m.quad(P.call(ai, piso + 0.05), P.call(aj, piso + 0.05), P.call(dentro[j], piso + hj), P.call(dentro[i], piso + hi), Color(0.72, 0.6, 0.45))
				m.viga(P.call(ai.lerp(dentro[i], 0.3), piso + 0.05 + hi * 0.3), P.call(aj.lerp(dentro[j], 0.3), piso + 0.05 + hj * 0.3), 0.06, 0.03, Color(0.2, 0.3, 0.8), false, false)
	# ---------------- torres de luz (sin techumbre completa) y marcador
	if tipo in ["futbol", "atletismo"] and techo != "completo":
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				var dir := (u * sx * float(forma["a"]) + v * sy * float(forma["b"])).normalized()
				var dh := _hasta_huella(poly, c, dir)
				if dh < 0.0:
					continue
				var pt := c + dir * (dh + 5.0)
				var g := Relieve.altura(pt.x, pt.y)
				var alto := maxf(H + 22.0, 30.0)
				var b3: Vector3 = P.call(pt, g)
				m.poste(b3 - Vector3(0, 0.3, 0), alto, 1.1, METAL.lightened(0.15), true)
				var hacia := (c - pt).normalized()
				var bb := Basis(Vector3(-hacia.y, 0, hacia.x), Vector3.UP, Vector3(hacia.x, 0, hacia.y))
				var tablero := b3 + Vector3(0, alto + 2.5, 0)
				m.caja(tablero, bb, Vector3(7.5, 5.0, 0.6), METAL)
				for fx in 5:
					for fy in 3:
						m.caja(tablero + bb.x * (-3.0 + fx * 1.5) + Vector3(0, -1.7 + fy * 1.7, 0) + bb.z * 0.35, bb, Vector3(1.2, 1.3, 0.1), Color(1.0, 0.98, 0.88))
	if tipo in ["futbol", "atletismo"]:
		# marcador en una cabecera
		var dh2 := _hasta_huella(poly, c, -u)
		if dh2 > 0.0:
			var pm2 := c - u * (dh2 - 3.0)
			var gm := y0 + maxf(4.0, cima[N / 2]) + 0.5
			var bm := Basis(bV, Vector3.UP, -bU)
			var mc: Vector3 = P.call(pm2, gm + 4.0)
			m.caja(mc, bm, Vector3(16.0, 7.0, 1.0), Color(0.1, 0.1, 0.12), true)
			m.caja(mc + bU * 0.55, bm, Vector3(14.6, 5.6, 0.05), Color(0.05, 0.12, 0.2))
			for px: float in [-5.5, 5.5]:
				m.poste(P.call(pm2 + v * px, gm - 4.0), 4.5, 0.5, METAL)
	# ---------------- letrero con el nombre en la fachada principal
	var dir_p := v * signo_principal
	var dh3 := _hasta_huella(poly, c, dir_p)
	if dh3 > 0.0 and letrero.is_valid():
		var pl := c + dir_p * (dh3 + 0.4)
		var g3 := Relieve.altura(pl.x, pl.y)
		var pos: Vector3 = P.call(pl, g3 + 5.0)
		letrero.call(raiz, est["nombre"], pos, pos + Vector3(dir_p.x, 0, dir_p.y) * 10.0, 2.4)


static func _lineas_futbol(m: MallaTransporte, c: Vector3, u: Vector3, v: Vector3, lx: float, ly: float) -> void:
	var w := 0.12
	var L := func(a: Vector2, b: Vector2) -> void:
		m.viga(c + u * a.x + v * a.y, c + u * b.x + v * b.y, w, 0.01, BLANCO, false, false)
	L.call(Vector2(-lx, -ly), Vector2(lx, -ly))
	L.call(Vector2(-lx, ly), Vector2(lx, ly))
	L.call(Vector2(-lx, -ly), Vector2(-lx, ly))
	L.call(Vector2(lx, -ly), Vector2(lx, ly))
	L.call(Vector2(0, -ly), Vector2(0, ly))
	var prev := Vector2(9.15, 0)
	for s in range(1, 33):
		var q := Vector2(cos(TAU * s / 32.0), sin(TAU * s / 32.0)) * 9.15
		L.call(prev, q)
		prev = q
	for lado: float in [-1.0, 1.0]:
		var x := lado * lx
		# área grande, chica y portería
		L.call(Vector2(x, -20.15), Vector2(x - lado * 16.5, -20.15))
		L.call(Vector2(x, 20.15), Vector2(x - lado * 16.5, 20.15))
		L.call(Vector2(x - lado * 16.5, -20.15), Vector2(x - lado * 16.5, 20.15))
		L.call(Vector2(x, -9.16), Vector2(x - lado * 5.5, -9.16))
		L.call(Vector2(x, 9.16), Vector2(x - lado * 5.5, 9.16))
		L.call(Vector2(x - lado * 5.5, -9.16), Vector2(x - lado * 5.5, 9.16))
		for py: float in [-3.66, 3.66]:
			m.poste(c + u * x + v * py, 2.44, 0.12, BLANCO, true)
		m.viga(c + u * x + v * -3.66 + Vector3(0, 2.44, 0), c + u * x + v * 3.66 + Vector3(0, 2.44, 0), 0.12, 0.12, BLANCO)
		# red (cara gris clara inclinada hacia atrás)
		m.quad(c + u * x + v * -3.66 + Vector3(0, 2.44, 0), c + u * x + v * 3.66 + Vector3(0, 2.44, 0),
			c + u * (x + lado * 2.0) + v * 3.66, c + u * (x + lado * 2.0) + v * -3.66, Color(0.85, 0.86, 0.86))
