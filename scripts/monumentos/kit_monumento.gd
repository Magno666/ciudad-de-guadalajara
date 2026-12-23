class_name KitMonumento
extends RefCounted
## Herramientas para modelar monumentos POR CÓDIGO (scripts/monumentos/modelos/).
## Todo cae en UNA malla (1 draw call) con el material de monumentos
## (recursos/mat_monumentos.tres = recursos/monumentos.gdshader + atlas_monumentos.png):
## UV = coordenada que se repite (metros / uvm), UV2 = casilla del atlas,
## COLOR = tinte (solo donde el alfa de la casilla es 1: piedra, aplanado, metal).
##
## Coordenadas locales del monumento: x = este, z = sur, y = arriba; y = 0 es
## el piso en el ancla (el nodo Monumentos lo pone sobre Relieve.altura()).
## `xf` es la transformación actual (para girar/mover piezas); `con(t, f)` la
## aplica a lo que haga f.
##
## Dos niveles: el mismo modelo se arma dos veces, con `lejos` = false (detalle)
## y true (versión lejana, < ~2 mil triángulos): las primitivas bajan solas sus
## lados (`lados()`), y los modelos se saltan lo chico con `if not k.lejos`.

const CASILLAS := ["sillar", "liso", "azulejo_amarillo", "azulejo_azul",
	"bronce", "vidrio", "teja", "ventana_arco",
	"puerta", "concreto", "agua", "piso",
	"pasto", "metal", "cupula", "arcada",
	"roseton", "reloj", "ojival", "mosaico",
	"cantera_rosa", "cantera_gris", "madera", "concreto_aparente",
	"cantera_rosa_piso", "cantera_gris_piso", "bronce_patina", "azulejo_aa"]
const COLUMNAS := 4
## Filas del atlas (recursos/mat_monumentos.tres: casillas = (COLUMNAS, FILAS)).
const FILAS := 7

## Colores de referencia (tinte de las casillas con alfa = 1).
const CANTERA := Color(0.86, 0.8, 0.68)
const CANTERA_ROSA := Color(0.88, 0.7, 0.62)
const CANTERA_AMARILLA := Color(0.93, 0.82, 0.55)
const CANTERA_GRIS := Color(0.74, 0.72, 0.68)
const APLANADO := Color(0.95, 0.93, 0.88)
const BRONCE := Color(0.42, 0.5, 0.38)
const BRONCE_OSCURO := Color(0.36, 0.3, 0.2)
const CONCRETO := Color(0.78, 0.77, 0.74)
const AMARILLO := Color(0.98, 0.78, 0.1)
const BLANCO := Color(1, 1, 1)

var st := SurfaceTool.new()
var lejos := false
var xf := Transform3D.IDENTITY
## [{"tipo": "caja", "xf": Transform3D, "tam": Vector3} | {"tipo": "cilindro", "xf", "r", "h"}]
## Con "peatonal": true van en la capa peatonal (escalinatas, rampas, basamentos
## bajos): solo el jugador la pisa; los carros siguen como antes (ver
## hornear_monumentos.gd y scripts/interacciones/).
var colisiones: Array = []
var tris := 0
## Inscripciones legibles (friso del Degollado, anillo de la Rotonda…): el
## horneado las vuelve Label3D (1 draw call cada una, solo de cerca).
## [{"texto", "xf": Transform3D (mira a +z local), "alto": alto de letra en m, "color"}]
var textos: Array = []
## Datos del monumento (de monumentos.json): "huellas_locales" = huellas OSM en
## coordenadas locales (ya sin ancla ni giro), para extruir la planta real.
var datos: Dictionary = {}
## Asientos para «E · Sentarte» (Interacciones), en coordenadas del monumento:
## {"tipo": "aro", "c": Vector3 (centro, y = piso), "r": radio del asiento, "alto"}
## (orilla de una jardinera redonda: se sienta mirando hacia afuera) o
## {"tipo": "recto", "a", "b": Vector3 (piso), "frente": Vector3, "alto"}.
## El horneado los guarda como meta "asientos" de la escena.
var asientos: Array = []


func _init(_lejos := false) -> void:
	lejos = _lejos
	st.begin(Mesh.PRIMITIVE_TRIANGLES)


func casilla(nombre: String) -> Vector2:
	var i := CASILLAS.find(nombre)
	if i < 0:
		push_error("KitMonumento: casilla desconocida %s" % nombre)
		i = 0
	return Vector2(i % COLUMNAS, i / COLUMNAS)


## Lados de una pieza redonda según el nivel (mínimo 3; de lejos, la mitad).
func lados(n: int) -> int:
	return maxi(3, n / 2) if lejos else n


func con(t: Transform3D, f: Callable) -> void:
	var antes := xf
	xf = xf * t
	f.call()
	xf = antes


static func giro_y(grados: float, pos := Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(grados)), pos)


func terminar() -> ArrayMesh:
	st.index()
	var m := st.commit()
	return m


# ------------------------------------------------------------------ base

func _n_mundo(n: Vector3) -> Vector3:
	return (xf.basis.inverse().transposed() * n).normalized()


## Un triángulo con normales por vértice; se voltea solo si su orden no
## concuerda con la normal (en Godot la cara de enfrente va en sentido horario).
func tri(p: Array, n: Array, uv: Array, cas: Vector2, col: Color) -> void:
	var a: Vector3 = xf * (p[0] as Vector3)
	var b: Vector3 = xf * (p[1] as Vector3)
	var c: Vector3 = xf * (p[2] as Vector3)
	var na := _n_mundo(n[0])
	var nb := _n_mundo(n[1])
	var nc := _n_mundo(n[2])
	var cruz := (b - a).cross(c - a)
	if cruz.length_squared() < 1e-12:
		return
	var orden := [0, 1, 2]
	if cruz.dot(na + nb + nc) > 0.0:
		orden = [0, 2, 1]
	var ps := [a, b, c]
	var ns := [na, nb, nc]
	for i in orden:
		st.set_color(col)
		st.set_normal(ns[i])
		st.set_uv(uv[i])
		st.set_uv2(cas)
		st.add_vertex(ps[i])
	tris += 1


## Cuadrilátero plano a-b-c-d (en orden alrededor) con normal n.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, uva: Vector2, uvb: Vector2,
		uvc: Vector2, uvd: Vector2, cas: Vector2, col: Color) -> void:
	tri([a, b, c], [n, n, n], [uva, uvb, uvc], cas, col)
	tri([a, c, d], [n, n, n], [uva, uvc, uvd], cas, col)


## Panel vertical de a a b (puntos del piso de la cara), de y0 a y1, mirando
## hacia `n`. UV en metros / uvm, o una sola repetición si unico = true
## (ventanas, puertas: una casilla completa en el panel).
func panel(a: Vector3, b: Vector3, y0: float, y1: float, n: Vector3, nombre: String, col: Color,
		uvm := 3.0, unico := false) -> void:
	var largo := Vector2(b.x - a.x, b.z - a.z).length()
	var u1 := 1.0 if unico else largo / uvm
	var v0 := 1.0 if unico else -y0 / uvm
	var v1 := 0.0 if unico else -y1 / uvm
	if unico:
		v0 = 1.0
	quad(Vector3(a.x, a.y + y0, a.z), Vector3(b.x, b.y + y0, b.z), Vector3(b.x, b.y + y1, b.z), Vector3(a.x, a.y + y1, a.z),
		n, Vector2(0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(0, v1), casilla(nombre), col)


## Caja con centro c y tamaño t. Sin piso (no se ve) salvo que piso = true.
func caja(c: Vector3, t: Vector3, nombre: String, col: Color, uvm := 3.0, piso := false, tapa := "") -> void:
	var h := t * 0.5
	var x0 := c.x - h.x
	var x1 := c.x + h.x
	var y0 := c.y - h.y
	var y1 := c.y + h.y
	var z0 := c.z - h.z
	var z1 := c.z + h.z
	var cas := casilla(nombre)
	var u := func(a: float) -> float: return a / uvm
	# lados
	quad(Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3.BACK,
		Vector2(u.call(x0), -u.call(y0)), Vector2(u.call(x1), -u.call(y0)), Vector2(u.call(x1), -u.call(y1)), Vector2(u.call(x0), -u.call(y1)), cas, col)
	quad(Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3.FORWARD,
		Vector2(u.call(-x1), -u.call(y0)), Vector2(u.call(-x0), -u.call(y0)), Vector2(u.call(-x0), -u.call(y1)), Vector2(u.call(-x1), -u.call(y1)), cas, col)
	quad(Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3.RIGHT,
		Vector2(u.call(-z1), -u.call(y0)), Vector2(u.call(-z0), -u.call(y0)), Vector2(u.call(-z0), -u.call(y1)), Vector2(u.call(-z1), -u.call(y1)), cas, col)
	quad(Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x0, y1, z0), Vector3.LEFT,
		Vector2(u.call(z0), -u.call(y0)), Vector2(u.call(z1), -u.call(y0)), Vector2(u.call(z1), -u.call(y1)), Vector2(u.call(z0), -u.call(y1)), cas, col)
	var ct := casilla(tapa) if tapa != "" else cas
	quad(Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3.UP,
		Vector2(u.call(x0), u.call(z0)), Vector2(u.call(x1), u.call(z0)), Vector2(u.call(x1), u.call(z1)), Vector2(u.call(x0), u.call(z1)), ct, col)
	if piso:
		quad(Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x0, y0, z1), Vector3.DOWN,
			Vector2(u.call(x0), u.call(z0)), Vector2(u.call(x1), u.call(z0)), Vector2(u.call(x1), u.call(z1)), Vector2(u.call(x0), u.call(z1)), cas, col)


## Prisma: polígono de planta (x, z) de y0 a y1, con tapa arriba.
func prisma(pol: PackedVector2Array, y0: float, y1: float, nombre: String, col: Color, uvm := 3.0,
		tapa := "", col_tapa := Color(-1, 0, 0)) -> void:
	var cas := casilla(nombre)
	var horario := _area(pol) < 0.0
	var acum := 0.0
	for i in pol.size():
		var a := pol[i]
		var b := pol[(i + 1) % pol.size()]
		var d := b - a
		if d.length() < 1e-4:
			continue
		var n2 := Vector2(d.y, -d.x).normalized()
		if horario:
			n2 = -n2
		var n := Vector3(n2.x, 0, n2.y)
		var u0 := acum / uvm
		acum += d.length()
		var u1 := acum / uvm
		quad(Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y), n,
			Vector2(u0, -y0 / uvm), Vector2(u1, -y0 / uvm), Vector2(u1, -y1 / uvm), Vector2(u0, -y1 / uvm), cas, col)
	tapa_plana(pol, y1, tapa if tapa != "" else nombre, col if col_tapa.r < 0.0 else col_tapa, uvm)


func tapa_plana(pol: PackedVector2Array, y: float, nombre: String, col: Color, uvm := 3.0, abajo := false) -> void:
	var idx := Geometry2D.triangulate_polygon(pol)
	var cas := casilla(nombre)
	var n := Vector3.DOWN if abajo else Vector3.UP
	for k in range(0, idx.size(), 3):
		var p: Array = []
		var uv: Array = []
		for j in 3:
			var q := pol[idx[k + j]]
			p.append(Vector3(q.x, y, q.y))
			uv.append(q / uvm)
		tri(p, [n, n, n], uv, cas, col)


## Extruye un perfil (u, v) dibujado en el plano local XY de `plano` (u = X,
## v = Y) a lo largo de su Z, de 0 a grosor. Sirve para muros con arcos,
## frontones, arcadas… (el perfil puede ser cóncavo, no debe cruzarse).
func extruir(perfil: PackedVector2Array, plano: Transform3D, grosor: float, nombre: String, col: Color,
		uvm := 3.0, nombre_lados := "") -> void:
	con(plano, func() -> void:
		var cas := casilla(nombre)
		var cas_l := casilla(nombre_lados) if nombre_lados != "" else cas
		var idx := Geometry2D.triangulate_polygon(perfil)
		for k in range(0, idx.size(), 3):
			var a := perfil[idx[k]]
			var b := perfil[idx[k + 1]]
			var c := perfil[idx[k + 2]]
			tri([Vector3(a.x, a.y, 0), Vector3(b.x, b.y, 0), Vector3(c.x, c.y, 0)], [Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD],
				[Vector2(-a.x, -a.y) / uvm, Vector2(-b.x, -b.y) / uvm, Vector2(-c.x, -c.y) / uvm], cas, col)
			tri([Vector3(a.x, a.y, grosor), Vector3(b.x, b.y, grosor), Vector3(c.x, c.y, grosor)], [Vector3.BACK, Vector3.BACK, Vector3.BACK],
				[Vector2(a.x, -a.y) / uvm, Vector2(b.x, -b.y) / uvm, Vector2(c.x, -c.y) / uvm], cas, col)
		var horario := _area(perfil) < 0.0
		var acum := 0.0
		for i in perfil.size():
			var a := perfil[i]
			var b := perfil[(i + 1) % perfil.size()]
			var d := b - a
			if d.length() < 1e-4:
				continue
			var n2 := Vector2(d.y, -d.x).normalized()
			if horario:
				n2 = -n2
			var n := Vector3(n2.x, n2.y, 0)
			var u0 := acum / uvm
			acum += d.length()
			var u1 := acum / uvm
			quad(Vector3(a.x, a.y, 0), Vector3(b.x, b.y, 0), Vector3(b.x, b.y, grosor), Vector3(a.x, a.y, grosor), n,
				Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, grosor / uvm), Vector2(u0, grosor / uvm), cas_l, col)
	)


## Torno: gira un perfil [(radio, y), ...] alrededor del eje Y local.
## lados = 4 y ang0 = 45 da cajas/pirámides; 8 = octágonos. Normales suaves
## alrededor y planas a lo largo del perfil (aristas marcadas en cornisas).
func torno(perfil: Array, n_lados: int, nombre: String, col: Color, uvm := 3.0, ang0 := 0.0, suave := true) -> void:
	var cas := casilla(nombre)
	var nl := n_lados
	var rmax := 0.01
	for q in perfil:
		rmax = maxf(rmax, (q as Vector2).x)
	var per := TAU * rmax
	var vac := 0.0
	for s in perfil.size() - 1:
		var p0: Vector2 = perfil[s]
		var p1: Vector2 = perfil[s + 1]
		var seg := p1 - p0
		if seg.length() < 1e-5:
			continue
		var n2 := Vector2(seg.y, -seg.x).normalized()  # (radial, y) hacia afuera si el perfil sube
		var v0 := vac / uvm
		vac += seg.length()
		var v1 := vac / uvm
		for i in nl:
			var a0 := deg_to_rad(ang0) + TAU * i / nl
			var a1 := deg_to_rad(ang0) + TAU * (i + 1) / nl
			var d0 := Vector3(cos(a0), 0, sin(a0))
			var d1 := Vector3(cos(a1), 0, sin(a1))
			var dm := Vector3(cos((a0 + a1) * 0.5), 0, sin((a0 + a1) * 0.5))
			var na := (d0 * n2.x + Vector3.UP * n2.y).normalized() if suave else (dm * n2.x + Vector3.UP * n2.y).normalized()
			var nb := (d1 * n2.x + Vector3.UP * n2.y).normalized() if suave else na
			var u0 := per * i / nl / uvm
			var u1 := per * (i + 1) / nl / uvm
			var A := d0 * p0.x + Vector3.UP * p0.y
			var B := d1 * p0.x + Vector3.UP * p0.y
			var C := d1 * p1.x + Vector3.UP * p1.y
			var D := d0 * p1.x + Vector3.UP * p1.y
			if p0.x > 1e-4:
				tri([A, B, C], [na, nb, nb], [Vector2(u0, -v0), Vector2(u1, -v0), Vector2(u1, -v1)], cas, col)
			if p1.x > 1e-4:
				tri([A, C, D], [na, nb, na], [Vector2(u0, -v0), Vector2(u1, -v1), Vector2(u0, -v1)], cas, col)


## Cilindro (o tronco de cono) de radio r0 abajo a r1 arriba, de y0 a y1.
func cilindro(c: Vector3, r0: float, r1: float, y0: float, y1: float, n_lados: int, nombre: String, col: Color,
		uvm := 3.0, tapa := true, ang0 := 0.0) -> void:
	var perfil := [Vector2(r0, y0), Vector2(r1, y1)]
	if tapa and r1 > 0.0:
		perfil.append(Vector2(0, y1))
	con(Transform3D(Basis.IDENTITY, c), func() -> void: torno(perfil, lados(n_lados), nombre, col, uvm, ang0, true))


## Cilindro entre dos puntos (lanzas, brazos, mástiles).
func barra(a: Vector3, b: Vector3, r: float, n_lados: int, nombre: String, col: Color, uvm := 1.0) -> void:
	var d := b - a
	var largo := d.length()
	if largo < 1e-4:
		return
	var y := d / largo
	var x := y.cross(Vector3.FORWARD if absf(y.y) > 0.9 else Vector3.UP).normalized()
	var z := x.cross(y).normalized()
	var t := Transform3D(Basis(x, y, z), a)
	con(t, func() -> void: torno([Vector2(r, 0), Vector2(r, largo)], lados(n_lados), nombre, col, uvm))


## Media esfera / cúpula de radio r y alto h (elíptica si h != r), base en y0.
func cupula(c: Vector3, r: float, h: float, y0: float, n_lados: int, anillos: int, nombre: String, col: Color, uvm := 2.0) -> void:
	var perfil := []
	var na := maxi(2, anillos / 2) if lejos else anillos
	for i in na + 1:
		var a := PI * 0.5 * i / na
		perfil.append(Vector2(r * cos(a), y0 + h * sin(a)))
	con(Transform3D(Basis.IDENTITY, c), func() -> void: torno(perfil, lados(n_lados), nombre, col, uvm))


func esfera(c: Vector3, r: float, n_lados: int, nombre: String, col: Color) -> void:
	var perfil := []
	var na := maxi(3, n_lados / 2)
	for i in na + 1:
		var a := -PI * 0.5 + PI * i / na
		perfil.append(Vector2(r * cos(a), r * sin(a)))
	con(Transform3D(Basis.IDENTITY, c), func() -> void: torno(perfil, lados(n_lados), nombre, col, 1.0))


## Tubo a lo largo de un camino 3D (espirales, arcos de sección redonda o
## cuadrada con n_lados = 4). radios: uno por punto.
func tubo(camino: Array, radios: Array, n_lados: int, nombre: String, col: Color, uvm := 2.0, ang0 := 45.0) -> void:
	var cas := casilla(nombre)
	var nl := lados(n_lados)
	var n := camino.size()
	if n < 2:
		return
	# marcos por transporte paralelo
	var tans: Array[Vector3] = []
	for i in n:
		var t: Vector3
		if i == 0:
			t = (camino[1] as Vector3) - (camino[0] as Vector3)
		elif i == n - 1:
			t = (camino[n - 1] as Vector3) - (camino[n - 2] as Vector3)
		else:
			t = (camino[i + 1] as Vector3) - (camino[i - 1] as Vector3)
		tans.append(t.normalized())
	var ref := Vector3.UP if absf(tans[0].y) < 0.9 else Vector3.RIGHT
	var nrm := tans[0].cross(ref).normalized()
	var anillos: Array = []
	var largo := 0.0
	var vs: Array[float] = []
	for i in n:
		if i > 0:
			var eje := tans[i - 1].cross(tans[i])
			if eje.length() > 1e-6:
				nrm = nrm.rotated(eje.normalized(), tans[i - 1].angle_to(tans[i]))
			largo += ((camino[i] as Vector3) - (camino[i - 1] as Vector3)).length()
		vs.append(largo / uvm)
		var bin := tans[i].cross(nrm).normalized()
		var anillo: Array = []
		for j in nl + 1:
			var a := deg_to_rad(ang0) + TAU * j / nl
			anillo.append(nrm * cos(a) + bin * sin(a))
		anillos.append(anillo)
	var per := TAU * float(radios.max()) / uvm
	for i in n - 1:
		for j in nl:
			var d00: Vector3 = anillos[i][j]
			var d01: Vector3 = anillos[i][j + 1]
			var d10: Vector3 = anillos[i + 1][j]
			var d11: Vector3 = anillos[i + 1][j + 1]
			var c0: Vector3 = camino[i]
			var c1: Vector3 = camino[i + 1]
			var r0: float = radios[i]
			var r1: float = radios[i + 1]
			var u0 := per * j / nl
			var u1 := per * (j + 1) / nl
			if n_lados <= 4:  # aristas marcadas
				var nf := (d00 + d01 + d10 + d11).normalized()
				tri([c0 + d00 * r0, c0 + d01 * r0, c1 + d11 * r1], [nf, nf, nf], [Vector2(u0, vs[i]), Vector2(u1, vs[i]), Vector2(u1, vs[i + 1])], cas, col)
				tri([c0 + d00 * r0, c1 + d11 * r1, c1 + d10 * r1], [nf, nf, nf], [Vector2(u0, vs[i]), Vector2(u1, vs[i + 1]), Vector2(u0, vs[i + 1])], cas, col)
			else:
				tri([c0 + d00 * r0, c0 + d01 * r0, c1 + d11 * r1], [d00, d01, d11], [Vector2(u0, vs[i]), Vector2(u1, vs[i]), Vector2(u1, vs[i + 1])], cas, col)
				tri([c0 + d00 * r0, c1 + d11 * r1, c1 + d10 * r1], [d00, d11, d10], [Vector2(u0, vs[i]), Vector2(u1, vs[i + 1]), Vector2(u0, vs[i + 1])], cas, col)


## Inscripción en relieve sobre una cara: centro `c`, mirando hacia `n`
## (horizontal), letras de `alto` m. Solo de cerca (en `lejos` no hace nada).
func texto(c: Vector3, n: Vector3, cadena: String, alto: float, col := Color(0.25, 0.22, 0.17)) -> void:
	if lejos:
		return
	var z := n.normalized()
	var x := Vector3.UP.cross(z).normalized()
	var y := z.cross(x)
	var t := xf * Transform3D(Basis(x, y, z), c + z * 0.03)
	textos.append({"texto": cadena, "xf": t.orthonormalized(), "alto": alto, "color": col})


# ------------------------------------------------------------------ piezas de arquitectura

## Columna clásica: basa, fuste (con éntasis leve) y capitel. Centro en la base.
func columna(c: Vector3, alto: float, r: float, nombre := "liso", col := CANTERA) -> void:
	if lejos:
		cilindro(c, r, r, 0, alto, 6, nombre, col, 2.0, false)
		return
	var perfil := [Vector2(r * 1.45, 0), Vector2(r * 1.45, alto * 0.04), Vector2(r * 1.2, alto * 0.06),
		Vector2(r, alto * 0.08), Vector2(r * 0.97, alto * 0.5), Vector2(r * 0.86, alto * 0.9),
		Vector2(r * 1.05, alto * 0.93), Vector2(r * 1.25, alto * 0.97), Vector2(r * 1.45, alto * 0.97),
		Vector2(r * 1.45, alto), Vector2(0, alto)]
	con(Transform3D(Basis.IDENTITY, c), func() -> void: torno(perfil, 10, nombre, col, 2.0))


## Figura humana de pie con túnica (santos en nichos, apóstoles, estatuas
## chicas), low-poly: túnica en torno, manto en los hombros, cabeza, manos
## juntas al frente. `c` = pies, de frente hacia +z local girado `giro` grados.
## tocado: "" | "mitra" | "aureola". De lejos no se dibuja (muy chica).
func figura(c: Vector3, alto: float, giro: float, nombre: String, col: Color, tocado := "") -> void:
	if lejos:
		return
	var s := alto / 1.8
	con(giro_y(giro, c), func() -> void:
		torno([Vector2(0.3 * s, 0.0), Vector2(0.27 * s, 0.5 * s), Vector2(0.22 * s, 1.0 * s), Vector2(0.24 * s, 1.3 * s),
			Vector2(0.2 * s, 1.45 * s), Vector2(0.08 * s, 1.5 * s), Vector2(0.0, 1.5 * s)], 7, nombre, col, 1.0)
		esfera(Vector3(0, 1.62 * s, 0.01 * s), 0.12 * s, 6, nombre, col)
		caja(Vector3(0, 1.05 * s, 0.2 * s), Vector3(0.14 * s, 0.22 * s, 0.14 * s), nombre, col, 1.0)
		if tocado == "mitra":
			cilindro(Vector3(0, 1.7 * s, 0), 0.1 * s, 0.03 * s, 0.0, 0.3 * s, 4, nombre, col, 1.0, false, 45.0)
		elif tocado == "aureola":
			con(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 1.66 * s, -0.08 * s)), func() -> void:
				torno([Vector2(0.2 * s, 0.0), Vector2(0.0, 0.0)], 8, nombre, col, 1.0)
			)
	)


## Perfil (u, v) de un muro de ancho W y alto H con huecos de arco de medio
## punto que llegan al piso: huecos = [[centro_u, ancho, arranque], ...]
## (arranque = altura donde empieza la curva). Centrado en u = 0.
func perfil_arcos(ancho: float, alto: float, huecos: Array, segs := 8) -> PackedVector2Array:
	var p := PackedVector2Array()
	var s := maxi(3, segs / 2) if lejos else segs
	p.append(Vector2(-ancho * 0.5, 0))
	var orden := huecos.duplicate()
	orden.sort_custom(func(a, b): return a[0] < b[0])
	for h in orden:
		var cu: float = h[0]
		var w: float = h[1]
		var ar: float = h[2]
		p.append(Vector2(cu - w * 0.5, 0))
		for i in s + 1:
			var a := PI - PI * i / s
			p.append(Vector2(cu + cos(a) * w * 0.5, ar + sin(a) * w * 0.5))
		p.append(Vector2(cu + w * 0.5, 0))
	p.append(Vector2(ancho * 0.5, 0))
	p.append(Vector2(ancho * 0.5, alto))
	p.append(Vector2(-ancho * 0.5, alto))
	return p


## Muro con arcos (arcada, portada) centrado en `c` (piso), de frente hacia
## +z local girado `giro` grados en Y.
func muro_arcos(c: Vector3, giro: float, ancho: float, alto: float, grosor: float, huecos: Array,
		nombre: String, col: Color, uvm := 3.0) -> void:
	var t := Transform3D(Basis(Vector3.UP, deg_to_rad(giro)), c) * Transform3D(Basis.IDENTITY, Vector3(0, 0, -grosor * 0.5))
	extruir(perfil_arcos(ancho, alto, huecos), t, grosor, nombre, col, uvm)


## Frontón triangular (de frente hacia +z local) con base en `c`.
func fronton(c: Vector3, giro: float, ancho: float, alto: float, grosor: float, nombre: String, col: Color) -> void:
	var p := PackedVector2Array([Vector2(-ancho * 0.5, 0), Vector2(ancho * 0.5, 0), Vector2(0, alto)])
	var t := Transform3D(Basis(Vector3.UP, deg_to_rad(giro)), c) * Transform3D(Basis.IDENTITY, Vector3(0, 0, -grosor * 0.5))
	extruir(p, t, grosor, nombre, col, 3.0)


## Ventana/puerta/relieve: panel con una casilla completa, un poco enfrente
## del muro (de frente hacia n, en plano vertical). c = centro.
func vano(c: Vector3, n: Vector3, ancho: float, alto: float, nombre: String, col := BLANCO) -> void:
	var lado := Vector3.UP.cross(n).normalized() * ancho * 0.5
	var p := c + n * 0.06
	quad(p - lado + Vector3.DOWN * alto * 0.5, p + lado + Vector3.DOWN * alto * 0.5,
		p + lado + Vector3.UP * alto * 0.5, p - lado + Vector3.UP * alto * 0.5, n,
		Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0), casilla(nombre), col)


## Fila de vanos a lo largo de una cara: de a a b (piso de la cara, ya con la
## altura `y`), cada `paso` metros.
func fila_vanos(a: Vector3, b: Vector3, y: float, n: Vector3, paso: float, ancho: float, alto: float,
		nombre: String, col := BLANCO) -> void:
	if lejos:
		return
	var largo := (b - a).length()
	var cuantos := int(floor(largo / paso))
	if cuantos < 1:
		return
	var sobra := (largo - cuantos * paso) * 0.5
	var d := (b - a) / largo
	for i in cuantos:
		vano(a + d * (sobra + paso * (i + 0.5)) + Vector3.UP * y, n, ancho, alto, nombre, col)


## Escalinata: `n` escalones de ancho `ancho`; el de arriba termina en `c` y
## bajan hacia -Z local (girado `giro` grados en Y). Trae su rampa invisible
## (col_rampa_escalones, capa peatonal) para subirla caminando sin atorarse.
func escalones(c: Vector3, giro: float, ancho: float, huella: float, peralte: float, n: int, nombre: String, col: Color,
		rampa := true) -> void:
	con(giro_y(giro, c), func() -> void:
		for i in n:
			var fondo := huella * (n - i)
			caja(Vector3(0, peralte * (i + 0.5), -fondo * 0.5), Vector3(ancho, peralte, fondo), nombre, col, 2.0)
		if rampa:
			col_rampa_escalones(ancho, huella, peralte, n)
	)


## Rampa invisible (capa peatonal) sobre una escalinata local como la de
## `escalones` (arriba en z = 0, abajo en z = -n·huella): plano por la mitad de
## cada huella, que entra bajo el piso (por si el terreno queda más bajo que el
## ancla) y un descanso plano en la última huella.
func col_rampa_escalones(ancho: float, huella: float, peralte: float, n: int, abajo := 0.6, grosor := 0.5) -> void:
	if lejos:
		return
	var largo := huella * n
	var alto := peralte * n
	# y(u) = peralte·(u/huella + 0.5), u = distancia desde el pie de la escalinata
	var u0 := huella * (-abajo / peralte - 0.5)
	var u1 := huella * (n - 0.5)
	var a := Vector2(u0 - largo, -abajo)        # (z, y) local
	var b := Vector2(u1 - largo, alto)
	var d := b - a
	var ang := atan2(d.y, d.x)
	var normal := Vector3(0, cos(ang), -sin(ang))
	var medio := Vector3(0, (a.y + b.y) * 0.5, (a.x + b.x) * 0.5) - normal * grosor * 0.5
	col_caja_xf(Transform3D(Basis(Vector3.RIGHT, -ang), medio), Vector3(ancho, grosor, d.length()), true)
	# descanso: media huella de arriba, plana
	var fondo := huella * 0.5
	col_caja_xf(Transform3D(Basis.IDENTITY, Vector3(0, (alto - abajo) * 0.5, -fondo * 0.5)),
		Vector3(ancho, alto + abajo, fondo), true)


# ------------------------------------------------------------------ asientos

## Orilla redonda donde uno se sienta mirando hacia afuera (jardinera-banca).
func asiento_aro(c: Vector3, r: float, alto: float) -> void:
	if lejos:
		return
	asientos.append({"tipo": "aro", "c": xf * c, "r": r, "alto": alto})


## Asiento recto de a a b (puntos del piso), mirando hacia `frente`.
func asiento_recto(a: Vector3, b: Vector3, frente: Vector3, alto: float) -> void:
	if lejos:
		return
	asientos.append({"tipo": "recto", "a": xf * a, "b": xf * b, "frente": (xf.basis * frente).normalized(), "alto": alto})


# ------------------------------------------------------------------ colisión

func col_caja(c: Vector3, t: Vector3, giro := 0.0, peatonal := false) -> void:
	col_caja_xf(Transform3D(Basis(Vector3.UP, deg_to_rad(giro)), c), t, peatonal)


## Caja con cualquier giro (`t` = transformación local del centro).
func col_caja_xf(t: Transform3D, tam: Vector3, peatonal := false) -> void:
	if lejos:
		return
	colisiones.append({"tipo": "caja", "xf": xf * t, "tam": tam, "peatonal": peatonal})


## Cilindro de radio r con la base en c.
func col_cilindro(c: Vector3, r: float, h: float, peatonal := false) -> void:
	if lejos:
		return
	colisiones.append({"tipo": "cilindro", "xf": xf * Transform3D(Basis.IDENTITY, c + Vector3(0, h * 0.5, 0)), "r": r, "h": h,
		"peatonal": peatonal})


## Muros de un polígono (anillo de cajas delgadas, para patios caminables).
func col_muros(pol: PackedVector2Array, y0: float, y1: float, grosor := 0.6) -> void:
	for i in pol.size():
		var a := pol[i]
		var b := pol[(i + 1) % pol.size()]
		var d := b - a
		if d.length() < 0.3:
			continue
		col_caja(Vector3((a.x + b.x) * 0.5, (y0 + y1) * 0.5, (a.y + b.y) * 0.5), Vector3(d.length(), y1 - y0, grosor),
			-rad_to_deg(atan2(d.y, d.x)))


# ------------------------------------------------------------------ útiles

static func _area(pol: PackedVector2Array) -> float:
	var s := 0.0
	for i in pol.size():
		var a := pol[i]
		var b := pol[(i + 1) % pol.size()]
		s += a.x * b.y - b.x * a.y
	return s * 0.5


static func rect(x0: float, z0: float, x1: float, z1: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)])


static func circulo(r: float, n: int, c := Vector2.ZERO) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in n:
		p.append(c + Vector2.from_angle(TAU * i / n) * r)
	return p


## Huella OSM i en coordenadas locales (vacía si no hay).
func huella(i := 0) -> PackedVector2Array:
	var hs: Array = datos.get("huellas_locales", [])
	return hs[i] if i < hs.size() else PackedVector2Array()
