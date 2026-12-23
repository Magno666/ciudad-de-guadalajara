class_name Animal
extends RefCounted
## Generador de animales escultóricos (bronce o piedra) para monumentos: por
## ahora el LEÓN (leones de fuentes y plazas, los del escudo de Guadalajara).
## Igual que Estatua: todo en la malla del monumento, 0 draw calls extra; con
## `k.lejos` no dibuja nada.
##
##   Animal.leon(k, pies, giro_grados, {"pose": "sentado", "alto": 1.4})
##
## Ejes: mira a +z local (girado `giro` grados en Y). `pies` = piso bajo el centro.
##
## Parámetros:
##   pose     "sentado" (guardián, patas delanteras rectas) | "echado" (acostado,
##            cabeza en alto) | "rampante" (de pie en las patas traseras, garras
##            al frente: el del escudo) | "parado" (en cuatro patas)
##   alto     altura a la cabeza en m (sentado ~1.3 natural)
##   melena   true (macho, por omisión)
##   boca     true: hocico abierto (fuentes con chorro)
##   color, casilla
##
## ~250–400 triángulos por león.

const BRONCE := Color(0.36, 0.33, 0.24)


static func leon(k: KitMonumento, pies: Vector3, giro: float, p: Dictionary = {}) -> void:
	if k.lejos:
		return
	var pose: String = p.get("pose", "sentado")
	var ref := 1.3 if pose == "sentado" else (2.0 if pose == "rampante" else 1.0)
	var s := float(p.get("alto", ref)) / ref
	var t := Transform3D(Basis(Vector3.UP, deg_to_rad(giro)).scaled(Vector3.ONE * s), pies)
	k.con(t, func() -> void: _leon(k, pose, p))


static func _leon(k: KitMonumento, pose: String, p: Dictionary) -> void:
	var cas: String = p.get("casilla", "bronce")
	var col: Color = p.get("color", BRONCE)
	var osc := col.darkened(0.15)
	var melena: bool = p.get("melena", true)
	# puntos clave (m, león de ~2.3 m de largo): cadera, pecho, cabeza
	var cad: Vector3
	var pecho: Vector3
	var cabeza: Vector3
	var patas: Array = []  # [desde, rodilla, pie] ×4
	match pose:
		"sentado":
			cad = Vector3(0, 0.35, -0.45)
			pecho = Vector3(0, 0.85, 0.15)
			cabeza = Vector3(0, 1.18, 0.32)
			for lx: float in [-0.17, 0.17]:
				patas.append([Vector3(lx, 0.75, 0.2), Vector3(lx, 0.38, 0.26), Vector3(lx, 0.05, 0.3)])
				patas.append([Vector3(lx * 1.3, 0.35, -0.4), Vector3(lx * 1.5, 0.28, -0.05), Vector3(lx * 1.2, 0.05, 0.0)])
		"echado":
			cad = Vector3(0, 0.35, -0.65)
			pecho = Vector3(0, 0.42, 0.3)
			cabeza = Vector3(0, 0.82, 0.55)
			for lx: float in [-0.17, 0.17]:
				patas.append([Vector3(lx, 0.3, 0.35), Vector3(lx, 0.12, 0.55), Vector3(lx, 0.06, 0.85)])
				patas.append([Vector3(lx * 1.4, 0.3, -0.6), Vector3(lx * 1.6, 0.15, -0.3), Vector3(lx * 1.3, 0.06, -0.05)])
		"rampante":
			cad = Vector3(0, 0.75, -0.1)
			pecho = Vector3(0, 1.4, 0.15)
			cabeza = Vector3(0, 1.82, 0.32)
			for lx: float in [-0.17, 0.17]:
				# garras delanteras al frente y arriba
				patas.append([Vector3(lx, 1.35, 0.25), Vector3(lx * 1.3, 1.55, 0.55), Vector3(lx * 1.2, 1.75, 0.75)])
				patas.append([Vector3(lx * 1.2, 0.75, -0.1), Vector3(lx * 1.4, 0.45, 0.15), Vector3(lx * 1.2, 0.05, 0.0)])
		_:  # parado
			cad = Vector3(0, 0.62, -0.6)
			pecho = Vector3(0, 0.7, 0.4)
			cabeza = Vector3(0, 0.98, 0.72)
			for lx: float in [-0.16, 0.16]:
				patas.append([Vector3(lx, 0.62, 0.4), Vector3(lx, 0.32, 0.42), Vector3(lx, 0.05, 0.45)])
				patas.append([Vector3(lx, 0.62, -0.6), Vector3(lx, 0.3, -0.68), Vector3(lx, 0.05, -0.6)])
	# cuerpo: tubo de la cadera al pecho, más ancho al frente
	var medio := cad.lerp(pecho, 0.5) + Vector3(0, 0.04, 0)
	k.tubo([cad - (pecho - cad).normalized() * 0.15, cad, medio, pecho], [0.12, 0.26, 0.24, 0.27], 8, cas, col, 1.0, 22.5)
	# patas con su garra
	for pt: Array in patas:
		k.tubo(pt, [0.1, 0.075, 0.06], 6, cas, col, 0.5)
		var pie: Vector3 = pt[2]
		var dir := ((pt[2] as Vector3) - (pt[1] as Vector3)).normalized()
		k.esfera(pie + dir * 0.03, 0.08, 6, cas, col)
	# cola: de la cadera al piso y la borla arriba
	var c0 := cad + (cad - pecho).normalized() * 0.18
	var c1 := Vector3(c0.x + 0.35, max(c0.y - 0.3, 0.06), c0.z - 0.25)
	var c2 := Vector3(c0.x + 0.5, max(c0.y - 0.1, 0.25), c0.z + 0.05)
	k.tubo([c0, c1, c2], [0.05, 0.035, 0.03], 5, cas, col, 0.5)
	k.esfera(c2, 0.07, 5, cas, osc)
	# melena: cono abierto hacia el frente alrededor del cuello
	var cuello := pecho.lerp(cabeza, 0.55)
	var frente := (cabeza - pecho).normalized()
	if pose == "rampante" or pose == "sentado":
		frente = (frente + Vector3(0, 0, 0.6)).normalized()
	if melena:
		var b := Basis(Quaternion(Vector3.UP, frente))
		k.con(Transform3D(b, cuello - frente * 0.12), func() -> void:
			k.torno([Vector2(0.2, -0.2), Vector2(0.36, 0.05), Vector2(0.4, 0.25), Vector2(0.3, 0.38), Vector2(0.0, 0.4)],
				9, cas, osc, 1.0, 0.0, false)
		)
	# cabeza: cráneo, hocico, nariz, orejas
	k.esfera(cabeza, 0.2, 7, cas, col)
	var hocico := cabeza + Vector3(0, -0.06, 0.18)
	k.caja(hocico, Vector3(0.2, 0.15, 0.2), cas, col, 0.4)
	k.caja(hocico + Vector3(0, 0.05, 0.1), Vector3(0.09, 0.06, 0.04), cas, osc, 0.3)
	if p.get("boca", false):
		k.caja(hocico + Vector3(0, -0.1, 0.05), Vector3(0.16, 0.05, 0.16), cas, col, 0.3)
	for ox: float in [-0.12, 0.12]:
		k.esfera(cabeza + Vector3(ox, 0.17, -0.04), 0.055, 4, cas, col)


## Caballo de pie (o con una mano alzada: "paso"), mira a +z; alto a la cruz ~1.6.
## Para un jinete: Estatua.figura con pose "sentado_borde" en `lomo(...)`.
static func caballo(k: KitMonumento, pies: Vector3, giro: float, p: Dictionary = {}) -> void:
	if k.lejos:
		return
	var s := float(p.get("alto", 1.6)) / 1.6
	var t := Transform3D(Basis(Vector3.UP, deg_to_rad(giro)).scaled(Vector3.ONE * s), pies)
	k.con(t, func() -> void: _caballo(k, p))


## Punto del lomo (donde va la silla), en coordenadas de `pies`/`giro`.
static func lomo(pies: Vector3, giro: float, alto := 1.6) -> Vector3:
	return pies + Basis(Vector3.UP, deg_to_rad(giro)) * (Vector3(0, 1.5, -0.05) * alto / 1.6)


static func _caballo(k: KitMonumento, p: Dictionary) -> void:
	var cas: String = p.get("casilla", "bronce")
	var col: Color = p.get("color", BRONCE)
	var osc := col.darkened(0.15)
	var paso: bool = p.get("paso", false)
	var anca := Vector3(0, 1.25, -0.6)
	var cruz := Vector3(0, 1.3, 0.45)
	# cuerpo
	k.tubo([anca + Vector3(0, -0.05, -0.2), anca, Vector3(0, 1.2, -0.05), cruz, cruz + Vector3(0, -0.08, 0.18)],
		[0.2, 0.3, 0.32, 0.3, 0.22], 8, cas, col, 1.0, 22.5)
	# cuello y cabeza
	var nuca := Vector3(0, 1.85, 0.8)
	k.tubo([cruz + Vector3(0, 0.05, 0.05), nuca], [0.2, 0.12], 6, cas, col, 0.8)
	k.tubo([nuca, nuca + Vector3(0, -0.28, 0.42)], [0.11, 0.075], 6, cas, col, 0.6)
	for ox: float in [-0.05, 0.05]:
		k.barra(nuca + Vector3(ox, 0.02, -0.02), nuca + Vector3(ox * 1.6, 0.17, -0.04), 0.025, 3, cas, col)
	# crin
	k.caja(Vector3(0, 1.68, 0.62), Vector3(0.05, 0.12, 0.5), cas, osc, 0.4)
	# patas
	for lx: float in [-0.14, 0.14]:
		var del_alza := paso and lx < 0.0
		var hd := Vector3(lx, 1.05, 0.45)
		if del_alza:
			k.tubo([hd, Vector3(lx, 0.75, 0.62), Vector3(lx, 0.55, 0.5)], [0.08, 0.055, 0.045], 5, cas, col, 0.5)
		else:
			k.tubo([hd, Vector3(lx, 0.55, 0.48), Vector3(lx, 0.06, 0.47)], [0.08, 0.055, 0.05], 5, cas, col, 0.5)
		k.tubo([Vector3(lx, 1.05, -0.6), Vector3(lx, 0.6, -0.72), Vector3(lx, 0.06, -0.6)], [0.1, 0.055, 0.05], 5, cas, col, 0.5)
	# cola
	k.tubo([anca + Vector3(0, 0.0, -0.25), anca + Vector3(0, -0.35, -0.42), anca + Vector3(0, -0.8, -0.38)],
		[0.06, 0.08, 0.05], 5, cas, osc, 0.5)
