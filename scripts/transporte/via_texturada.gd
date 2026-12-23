class_name ViaTexturada
extends RefCounted
## monumentos/) que siguen una vía. Se juntan por cuadro y van como 2 superficies
## más de la malla del cuadro (2 draw calls), en vez de un durmiente por caja.

const BALASTO := 0
const DURMIENTES := 1
const MATERIALES := ["res://recursos/materiales/monumentos/balasto.tres", "res://recursos/materiales/monumentos/durmientes.tres"]
## metros de vía que cubre una repetición de la textura a lo largo
## (durmientes.png trae 4 durmientes: uno cada 0.6 m)
const TILE := [3.0, 2.4]

static var _mats: Array = []

var _v: Array = [PackedVector3Array(), PackedVector3Array()]
var _n: Array = [PackedVector3Array(), PackedVector3Array()]
var _uv: Array = [PackedVector2Array(), PackedVector2Array()]


func vacia() -> bool:
	return (_v[0] as PackedVector3Array).is_empty() and (_v[1] as PackedVector3Array).is_empty()


## Franja de `ancho` centrada en puntos[i] + derechas[i] * lateral, a `dy` arriba.
## `s` = metros acumulados de cada punto (para que la textura no brinque).
func franja(tipo: int, puntos: Array, derechas: Array, s: Array, ancho: float, lateral := 0.0, dy := 0.0) -> void:
	var v: PackedVector3Array = _v[tipo]
	var n: PackedVector3Array = _n[tipo]
	var uv: PackedVector2Array = _uv[tipo]
	var tile: float = TILE[tipo]
	for i in puntos.size() - 1:
		var r0: Vector3 = derechas[i]
		var r1: Vector3 = derechas[i + 1]
		var c0: Vector3 = puntos[i] + r0 * lateral + Vector3(0, dy, 0)
		var c1: Vector3 = puntos[i + 1] + r1 * lateral + Vector3(0, dy, 0)
		var a := c0 - r0 * ancho * 0.5
		var b := c0 + r0 * ancho * 0.5
		var c := c1 + r1 * ancho * 0.5
		var d := c1 - r1 * ancho * 0.5
		var v0 := float(s[i]) / tile
		var v1 := float(s[i + 1]) / tile
		var u1 := ancho / tile if tipo == BALASTO else 1.0
		var nn := (b - a).cross(d - a).normalized()
		var tri := [a, b, c, a, c, d]
		var tuv := [Vector2(0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(0, v0), Vector2(u1, v1), Vector2(0, v1)]
		if nn.y < 0.0:
			nn = -nn
			tri = [a, c, b, a, d, c]
			tuv = [Vector2(0, v0), Vector2(u1, v1), Vector2(u1, v0), Vector2(0, v0), Vector2(0, v1), Vector2(u1, v1)]
		for j in 6:
			v.append(tri[j])
			n.append(nn)
			uv.append(tuv[j])


## Agrega las franjas a `malla` (o crea una) con sus materiales.
func agregar_a(malla: ArrayMesh) -> ArrayMesh:
	if _mats.is_empty():
		for ruta: String in MATERIALES:
			var mt := (load(ruta) as StandardMaterial3D).duplicate() as StandardMaterial3D
			mt.cull_mode = BaseMaterial3D.CULL_DISABLED
			_mats.append(mt)
	if malla == null:
		malla = ArrayMesh.new()
	for t in 2:
		if (_v[t] as PackedVector3Array).is_empty():
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = _v[t]
		arr[Mesh.ARRAY_NORMAL] = _n[t]
		arr[Mesh.ARRAY_TEX_UV] = _uv[t]
		malla.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		malla.surface_set_material(malla.get_surface_count() - 1, _mats[t])
	return malla
