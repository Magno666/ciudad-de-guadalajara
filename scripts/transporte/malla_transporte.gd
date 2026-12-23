class_name MallaTransporte
extends RefCounted
## Arma una malla de un solo material con color por vértice (1 draw call por
## cuadro para todo lo del transporte/parque) y junta las cajas de colisión.
## Caras sin índice; el material no recorta caras traseras (ver material()).

var v := PackedVector3Array()
var n := PackedVector3Array()
var c := PackedColorArray()
## Cajas de colisión: [Transform3D (centro y giro), Vector3 (tamaño completo)]
var cajas: Array = []
## Franjas con textura (balasto/durmientes): 2 superficies más al final (ViaTexturada).
var vt := ViaTexturada.new()

static var _material: StandardMaterial3D


static func material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_material.roughness = 0.85
	return _material


func vacia() -> bool:
	return v.is_empty()


func triangulos() -> int:
	return v.size() / 3


func tri(a: Vector3, b: Vector3, d: Vector3, col: Color) -> void:
	var nn := (b - a).cross(d - a)
	if nn.length_squared() < 1e-12:
		return
	nn = nn.normalized()
	if nn.y < -0.2:
		# que las caras "de arriba" apunten arriba (el material no recorta)
		nn = -nn
	v.append(a)
	v.append(b)
	v.append(d)
	n.append(nn)
	n.append(nn)
	n.append(nn)
	c.append(col)
	c.append(col)
	c.append(col)


func quad(a: Vector3, b: Vector3, d: Vector3, e: Vector3, col: Color) -> void:
	## a-b-d-e en orden alrededor del cuadrilátero
	tri(a, b, d, col)
	tri(a, d, e, col)


## Caja orientada: centro + base (columnas = ejes x, y, z unitarios) y tamaño.
## `abajo` = false omite la cara de abajo (cosas sobre el piso).
func caja(centro: Vector3, base: Basis, tam: Vector3, col: Color, abajo := false, colision := false) -> void:
	var hx := base.x * tam.x * 0.5
	var hy := base.y * tam.y * 0.5
	var hz := base.z * tam.z * 0.5
	var p := [
		centro - hx - hy - hz, centro + hx - hy - hz, centro + hx + hy - hz, centro - hx + hy - hz,
		centro - hx - hy + hz, centro + hx - hy + hz, centro + hx + hy + hz, centro - hx + hy + hz,
	]
	var lado := col.darkened(0.12)
	quad(p[3], p[2], p[6], p[7], col)        # arriba
	quad(p[0], p[1], p[2], p[3], lado)       # -z
	quad(p[5], p[4], p[7], p[6], lado)       # +z
	quad(p[4], p[0], p[3], p[7], lado.darkened(0.06))  # -x
	quad(p[1], p[5], p[6], p[2], lado.darkened(0.06))  # +x
	if abajo:
		quad(p[0], p[4], p[5], p[1], col.darkened(0.3))
	if colision:
		cajas.append([Transform3D(base, centro), tam])


## Caja entre dos puntos (a y b = centros de las caras de los extremos), con
## ancho (lateral, horizontal) y alto (vertical) dados.
func viga(a: Vector3, b: Vector3, ancho: float, alto: float, col: Color, colision := false, abajo := true) -> void:
	var largo := a.distance_to(b)
	if largo < 0.01:
		return
	var z := (b - a) / largo
	var x := Vector3.UP.cross(z)
	if x.length_squared() < 1e-6:
		x = Vector3.RIGHT
	x = x.normalized()
	var y := z.cross(x).normalized()
	caja((a + b) * 0.5, Basis(x, y, z), Vector3(ancho, alto, largo), col, abajo, colision)


## Poste vertical de sección cuadrada.
func poste(base_pos: Vector3, alto: float, grueso: float, col: Color, colision := false) -> void:
	caja(base_pos + Vector3(0, alto * 0.5, 0), Basis.IDENTITY, Vector3(grueso, alto, grueso), col, false, colision)


## Extruye una sección 2D (lateral, vertical) a lo largo de marcos
## [pos, derecha, arriba]. `aristas` = pares de índices de la sección.
func extruir(marcos: Array, seccion: PackedVector2Array, col: Color, cerrar := false) -> void:
	if marcos.size() < 2:
		return
	var m := seccion.size()
	var lados := m if cerrar else m - 1
	for k in marcos.size() - 1:
		var f0: Array = marcos[k]
		var f1: Array = marcos[k + 1]
		for j in lados:
			var s0 := seccion[j]
			var s1 := seccion[(j + 1) % m]
			var a: Vector3 = f0[0] + f0[1] * s0.x + f0[2] * s0.y
			var b: Vector3 = f0[0] + f0[1] * s1.x + f0[2] * s1.y
			var d: Vector3 = f1[0] + f1[1] * s1.x + f1[2] * s1.y
			var e: Vector3 = f1[0] + f1[1] * s0.x + f1[2] * s0.y
			var sombra := col.darkened(0.15 * (1.0 - absf((s1 - s0).normalized().x)))
			quad(a, b, d, e, sombra)


## Tapa (cara de la sección) en un marco, en abanico.
func tapa(marco: Array, seccion: PackedVector2Array, col: Color) -> void:
	var pts: Array[Vector3] = []
	for s in seccion:
		pts.append(marco[0] + marco[1] * s.x + marco[2] * s.y)
	for i in range(1, pts.size() - 1):
		tri(pts[0], pts[i], pts[i + 1], col)


## Cinta plana (andador, carril pintado) sobre una polilínea 3D; ancho total.
func cinta(puntos: PackedVector3Array, ancho: float, col: Color) -> void:
	if puntos.size() < 2:
		return
	var izq := PackedVector3Array()
	var der := PackedVector3Array()
	for i in puntos.size():
		var a := puntos[maxi(0, i - 1)]
		var b := puntos[mini(puntos.size() - 1, i + 1)]
		var d := Vector3(b.x - a.x, 0, b.z - a.z)
		if d.length_squared() < 1e-6:
			d = Vector3(0, 0, 1)
		d = d.normalized()
		var r := Vector3(-d.z, 0, d.x) * ancho * 0.5
		izq.append(puntos[i] - r)
		der.append(puntos[i] + r)
	for i in puntos.size() - 1:
		quad(izq[i], der[i], der[i + 1], izq[i + 1], col)


func a_malla() -> ArrayMesh:
	if v.is_empty():
		return null
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, material())
	return m
