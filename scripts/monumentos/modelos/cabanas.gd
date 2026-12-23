extends RefCounted
## Hospicio Cabañas (Instituto Cultural Cabañas, Patrimonio de la Humanidad).
## Huella OSM relation 1776246: ~165 × 144 m. Un solo piso alto (~10 m) de
## cantera, crujías alrededor de muchos patios con arcadas, pórtico neoclásico
## al poniente (hacia Plaza Tapatía) y la Capilla Mayor en cruz con la cúpula
## de Tolsá (~32 m) sobre el eje central.

const C := KitMonumento.CANTERA_AMARILLA
const ALTO := 10.0
const X0 := -82.7
const X1 := 82.7
const Z0 := -72.0
const Z1 := 72.0


## Los 23 PATIOS son los anillos interiores de la relación OSM 1776246 (en
## metros locales, x = oriente, z = sur); los patios 22 y 23 (al oriente) son
## jardines (OSM leisure=park). La Capilla Mayor va en cruz entre el Patio Mayor
## (el de la entrada) y el gran patio central; su cúpula queda donde OSM pone el
## mural «El hombre en llamas» de Orozco (x ≈ -24).
## Techos: el rectángulo exterior menos los patios, partido en franjas.

const PATIOS := [
	[-75.5, -35.6, -63.0, -23.9], [-74.8, 24.8, -62.6, 36.4], [-72.0, -61.6, -57.4, -46.0], [-71.4, 47.5, -56.5, 61.4],
	[-66.5, -13.0, -38.5, 13.7], [-52.8, -61.2, -39.1, -46.3], [-52.2, -35.9, -43.5, -26.7], [-51.6, 28.0, -43.3, 36.5],
	[-51.8, 47.9, -39.0, 61.1], [-37.2, -35.5, -24.4, -27.0], [-37.2, 28.3, -24.5, 36.7], [-28.0, -61.2, -17.6, -46.2],
	[-27.7, 48.2, -17.6, 61.7], [-19.9, -35.4, -8.0, -26.8], [-19.8, 28.5, -7.9, 36.8], [-6.3, -22.2, 38.9, 23.1],
	[1.4, -59.8, 20.1, -42.6], [3.4, 43.2, 19.7, 59.9], [30.7, -59.7, 42.2, -42.5], [30.9, 42.7, 42.2, 59.9],
	[55.3, -61.7, 71.7, -36.8], [55.4, -23.3, 74.7, 22.5], [55.4, 32.8, 74.5, 64.4],
]
const JARDINES := [21, 22]  # índices de PATIOS con jardín
const CUPULA_X := -24.0


func construir(k: KitMonumento) -> void:
	var tono := C.darkened(0.03)
	_techos(k, tono)
	# muros exteriores con sus ventanas y pináculos
	var esq := [Vector3(X0, 0, Z0), Vector3(X1, 0, Z0), Vector3(X1, 0, Z1), Vector3(X0, 0, Z1)]
	var nor := [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT]
	for i in 4:
		var p: Vector3 = esq[i]
		var q: Vector3 = esq[(i + 1) % 4]
		var n: Vector3 = nor[i]
		var m := (p + q) * 0.5 - n * 0.5
		var t := (q - p).abs() + n.abs() * 1.0 + Vector3(0, ALTO, 0)
		k.caja(m + Vector3(0, ALTO * 0.5 - 1.0, 0), t + Vector3(0, 2.0, 0), "sillar", tono, 3.0, false, "liso")
		if not k.lejos:
			k.caja(m + Vector3(0, ALTO + 0.25, 0) + n * 0.3, t.max(Vector3(0, 0.5, 0)) * Vector3(1, 0, 1) + Vector3(0, 0.5, 0) + n.abs() * 0.6, "liso", tono.lightened(0.06))
			_ventanas_fuera(k, p, q, n, tono)
	k.col_caja(Vector3(0, ALTO * 0.5, 0), Vector3(X1 - X0, ALTO, Z1 - Z0))
	# patios: arcadas hacia adentro y piso (o jardín)
	for i in PATIOS.size():
		_patio(k, PATIOS[i], i in JARDINES, tono)
	_capilla(k)
	_portico(k)


## Techos planos: rectángulo exterior menos los patios, en franjas (rejilla de
## los bordes de los patios, celdas fuera de patio unidas por renglón).
func _techos(k: KitMonumento, tono: Color) -> void:
	var xs := [X0, X1]
	var zs := [Z0, Z1]
	for r: Array in PATIOS:
		xs.append_array([r[0], r[2]])
		zs.append_array([r[1], r[3]])
	xs.sort()
	zs.sort()
	for j in zs.size() - 1:
		var z0: float = zs[j]
		var z1: float = zs[j + 1]
		if z1 - z0 < 0.05:
			continue
		var inicio := NAN
		for i in xs.size() - 1:
			var x0: float = xs[i]
			var x1: float = xs[i + 1]
			var libre := x1 - x0 < 0.05 or not _en_patio(Vector2((x0 + x1) * 0.5, (z0 + z1) * 0.5))
			if libre and is_nan(inicio):
				inicio = x0
			if (not libre or i == xs.size() - 2) and not is_nan(inicio):
				var fin := x1 if libre else x0
				if fin - inicio > 0.05:
					k.tapa_plana(KitMonumento.rect(inicio, z0, fin, z1), ALTO, "liso", tono.lightened(0.08), 6.0)
				inicio = NAN


func _en_patio(p: Vector2) -> bool:
	for r: Array in PATIOS:
		if p.x > r[0] and p.x < r[2] and p.y > r[1] and p.y < r[3]:
			return true
	return false


## Un patio: cuatro muros hacia adentro con arcadas (o ventanas en los jardines)
## y su piso de cantera o pasto con árboles.
func _patio(k: KitMonumento, r: Array, jardin: bool, tono: Color) -> void:
	var x0: float = r[0]
	var z0: float = r[1]
	var x1: float = r[2]
	var z1: float = r[3]
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	# muros (paño hacia el patio)
	k.caja(Vector3(cx, ALTO * 0.5, z0 - 0.3), Vector3(x1 - x0, ALTO, 0.6), "sillar", tono, 3.0)
	k.caja(Vector3(cx, ALTO * 0.5, z1 + 0.3), Vector3(x1 - x0, ALTO, 0.6), "sillar", tono, 3.0)
	k.caja(Vector3(x0 - 0.3, ALTO * 0.5, cz), Vector3(0.6, ALTO, z1 - z0), "sillar", tono, 3.0)
	k.caja(Vector3(x1 + 0.3, ALTO * 0.5, cz), Vector3(0.6, ALTO, z1 - z0), "sillar", tono, 3.0)
	k.tapa_plana(KitMonumento.rect(x0, z0, x1, z1), 0.1, "pasto" if jardin else "piso", Color(0.55, 0.7, 0.4) if jardin else KitMonumento.CANTERA_GRIS, 4.0)
	if k.lejos:
		return
	var lados := [[Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3.BACK], [Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3.LEFT],
		[Vector3(x1, 0, z1), Vector3(x0, 0, z1), Vector3.FORWARD], [Vector3(x0, 0, z1), Vector3(x0, 0, z0), Vector3.RIGHT]]
	for l: Array in lados:
		var largo := (l[0] as Vector3).distance_to(l[1])
		var paso := largo / maxf(1.0, roundf(largo / 4.6))
		if jardin:
			k.fila_vanos(l[0], l[1], 5.2, l[2], 7.0, 2.2, 3.8, "ventana_arco", tono)
		else:
			k.fila_vanos(l[0], l[1], 3.0, l[2], paso, paso * 0.72, 5.0, "arcada", tono)
	if jardin:
		for i in 4:
			var a := Vector3(lerpf(x0, x1, 0.25 + 0.5 * (i % 2)), 0.1, lerpf(z0, z1, 0.25 + 0.5 * (i / 2)))
			k.cilindro(a, 0.2, 0.15, 0.0, 2.2, 5, "liso", Color(0.35, 0.27, 0.2), 1.0, false)
			k.esfera(a + Vector3(0, 3.2, 0), 1.8, 6, "pasto", Color(0.35, 0.5, 0.28))


## Capilla Mayor: cruz latina entre el Patio Mayor y el patio central, con la
## cúpula de Tolsá en el crucero (x = CUPULA_X).
func _capilla(k: KitMonumento) -> void:
	var tono := C.lightened(0.02)
	var cx := -22.4  # nave del Patio Mayor (x -38.5) al patio central (x -6.3)
	k.caja(Vector3(cx, 7.5, 0), Vector3(32, 15, 14), "sillar", tono, 3.0, false, "liso")
	k.caja(Vector3(CUPULA_X, 7.5, 0), Vector3(14, 15, 50), "sillar", tono, 3.0, false, "liso")
	var cc := Vector3(CUPULA_X, 0, 0)
	k.con(Transform3D(Basis.IDENTITY, cc), func() -> void:
		k.torno([Vector2(8.2, 15.0), Vector2(8.2, 23.5), Vector2(8.8, 23.7), Vector2(8.8, 24.4), Vector2(8.0, 24.6)],
			k.lados(16), "sillar", tono, 3.0, 0.0, true)
		var perfil := []
		var n := 4 if k.lejos else 10
		for i in n:
			var a := PI * 0.5 * i / n
			perfil.append(Vector2(8.0 * cos(a), 24.6 + 8.0 * sin(a)))
		perfil.append(Vector2(1.8, 32.4))
		# cantera gris (como la real): con el liso claro casi no se distinguía del cielo
		k.torno(perfil, k.lados(20), "sillar", KitMonumento.CANTERA_GRIS.darkened(0.12), 2.0)
		k.torno([Vector2(1.8, 32.4), Vector2(1.8, 35.4), Vector2(2.1, 35.6), Vector2(0.0, 37.4)], k.lados(8), "sillar", tono, 1.5, 22.5, false)
	)
	if k.lejos:
		return
	k.barra(cc + Vector3(0, 37.2, 0), cc + Vector3(0, 39.0, 0), 0.07, 4, "metal", Color(0.3, 0.3, 0.3))
	for i in 8:
		var a := TAU * i / 8.0
		var d := Vector3(cos(a), 0, sin(a))
		k.vano(cc + d * 8.15 + Vector3(0, 19.8, 0), d, 2.2, 5.0, "ventana_arco", tono)
	# nervaduras de la cúpula
	for i in 8:
		var a := TAU * i / 8.0
		var camino := []
		for j in 7:
			var b := PI * 0.5 * j / 6.5
			camino.append(cc + Vector3(cos(a) * 8.1 * cos(b), 24.6 + 8.1 * sin(b), sin(a) * 8.1 * cos(b)))
		k.tubo(camino, [0.3, 0.3, 0.3, 0.28, 0.26, 0.24, 0.22], 4, "liso", tono, 2.0)
	k.fila_vanos(Vector3(cx - 16, 0, 7), Vector3(cx + 16, 0, 7), 12.0, Vector3.BACK, 8.0, 2.0, 3.6, "ventana_arco", tono)
	k.fila_vanos(Vector3(cx - 16, 0, -7), Vector3(cx + 16, 0, -7), 12.0, Vector3.FORWARD, 8.0, 2.0, 3.6, "ventana_arco", tono)



## Ventanas de la cara exterior: rectangulares, con marco de cantera, repisa y
## reja; pináculos sobre la cornisa (como se ve en las fotos del Hospicio).
func _ventanas_fuera(k: KitMonumento, p: Vector3, q: Vector3, n: Vector3, tono: Color) -> void:
	var largo := p.distance_to(q)
	var dir := (q - p).normalized()
	var cuantas := int(largo / 7.0)
	for i in cuantas:
		var c := p + dir * ((i + 0.5) * largo / cuantas)
		if n.x < 0.0 and absf(c.z) < 14.0:
			continue  # el pórtico
		k.vano(c + Vector3(0, 4.6, 0) + n * 0.02, n, 2.0, 3.0, "vidrio", Color(0.25, 0.28, 0.3))
		var lado := Vector3(dir.x, 0, dir.z)
		for sl: float in [-1.0, 1.0]:
			k.caja(c + lado * 1.15 * sl + Vector3(0, 4.6, 0) + n * 0.12, (lado.abs() * 0.3 + n.abs() * 0.25 + Vector3(0, 3.4, 0)), "liso", tono.lightened(0.1), 1.0)
		k.caja(c + Vector3(0, 6.45, 0) + n * 0.15, (lado.abs() * 2.9 + n.abs() * 0.3 + Vector3(0, 0.3, 0)), "liso", tono.lightened(0.1), 1.0)
		k.caja(c + Vector3(0, 2.95, 0) + n * 0.18, (lado.abs() * 2.7 + n.abs() * 0.36 + Vector3(0, 0.16, 0)), "liso", tono.lightened(0.1), 1.0)
		for j in 3:
			var b := c + lado * (-0.6 + j * 0.6) + n * 0.1
			k.barra(b + Vector3(0, 3.1, 0), b + Vector3(0, 6.1, 0), 0.025, 3, "metal", Color(0.12, 0.12, 0.12))
		# pináculo sobre la cornisa
		k.cilindro(c + Vector3(0, ALTO + 0.5, 0), 0.35, 0.05, 0.0, 1.3, 4, "liso", tono.lightened(0.06), 1.0, false, 45.0)


## Pórtico de acceso al poniente (portada neoclásica): columnas pareadas de
## orden toscano en dos cuerpos, entablamento con triglifos, frontón triangular
## y puerta de madera en arco; remates en las esquinas.
func _portico(k: KitMonumento) -> void:
	var tono := C.lightened(0.04)
	var x := X0 - 0.5
	k.caja(Vector3(x + 1.0, 6.5, 0), Vector3(3.0, 13.0, 26.0), "sillar", tono)
	k.caja(Vector3(x - 1.2, 12.0, 0), Vector3(4.4, 1.2, 22.0), "liso", tono)
	k.fronton(Vector3(x - 1.0, 12.6, 0), -90, 22.0, 4.5, 3.6, "liso", tono)
	k.col_caja(Vector3(x + 1.0, 6.5, 0), Vector3(3.0, 13.0, 26.0))
	if k.lejos:
		return
	# columnas pareadas (cuatro pares) sobre pedestales
	for z: float in [-9.6, -8.4, -4.8, -3.6, 3.6, 4.8, 8.4, 9.6]:
		k.caja(Vector3(x - 2.6, 0.6, z), Vector3(1.1, 1.2, 1.1), "liso", tono.lightened(0.05), 1.0)
		k.columna(Vector3(x - 2.6, 1.2, z), 10.2, 0.45, "liso", tono.lightened(0.08))
	# triglifos en el friso
	for i in 15:
		var z := -10.5 + i * 1.5
		k.caja(Vector3(x - 3.42, 12.0, z), Vector3(0.06, 0.9, 0.5), "liso", tono.lightened(0.12), 0.5)
	# tímpano con óculo y remates
	k.vano(Vector3(x - 1.2, 14.0, 0), Vector3.LEFT, 1.6, 1.6, "vidrio", Color(0.3, 0.3, 0.3))
	for z: float in [-11.0, 11.0]:
		k.cilindro(Vector3(x - 1.2, 12.6, z), 0.45, 0.08, 0.0, 1.6, 6, "liso", tono.lightened(0.06), 1.0, false)
	k.esfera(Vector3(x - 1.0, 17.4, 0), 0.4, 6, "liso", tono.lightened(0.06))
	# puerta de madera en arco con su moldura
	k.vano(Vector3(x - 0.55, 3.5, 0), Vector3.LEFT, 4.4, 7.4, "liso", tono.lightened(0.12))
	k.vano(Vector3(x - 0.6, 3.4, 0), Vector3.LEFT, 3.6, 6.8, "puerta", Color(0.5, 0.33, 0.2))
	# ventanas altas a los lados de la puerta (segundo cuerpo)
	for z: float in [-6.6, 6.6]:
		k.vano(Vector3(x - 0.55, 8.6, z), Vector3.LEFT, 1.4, 2.4, "vidrio", Color(0.25, 0.28, 0.3))
		k.vano(Vector3(x - 0.55, 3.8, z), Vector3.LEFT, 1.4, 3.0, "vidrio", Color(0.25, 0.28, 0.3))
	k.escalones(Vector3(x - 1.0, 0, 0), 90, 22.0, 0.45, 0.17, 3, "piso", KitMonumento.CANTERA_GRIS)
