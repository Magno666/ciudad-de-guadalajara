class_name ModeloVecino
extends MeshInstance3D
## Modelo original con proporciones humanas, sin rig de huesos.
## - En escena (NPC fijo de la Catedral) arma la malla completa en su pose
##   "pensativa" (_ready).
## - construir_piezas() arma el mismo cuerpo partido en piezas articuladas
##   (torso+cabeza, brazos, antebrazos, muslos, piernas) con los brazos a los
##   lados, cada pieza con su origen en la articulación; la animación de
##   caminar (scripts/npc/andar.gd) solo mueve esas piezas.

## Orden de las piezas que devuelve construir_piezas().
enum Pieza { TORSO, BRAZO_IZQ, ANTEBRAZO_IZQ, BRAZO_DER, ANTEBRAZO_DER,
	MUSLO_IZQ, PIERNA_IZQ, MUSLO_DER, PIERNA_DER }
const NUM_PIEZAS := 9

## Articulaciones (coordenadas del modelo: pies en y=0, mira a +Z).
## "lado" -1 = izq, +1 = der (como en el modelo completo).
const PELVIS := Vector3(0, 0.90, 0)
const CADERA_X := 0.093
const CADERA_Y := 0.89
const RODILLA := Vector3(0, 0.50, 0.008)   ## x = lado * CADERA_X
const HOMBRO := Vector3(0.187, 1.389, 0.003) ## x * lado
const BRAZO_LARGO := Vector3(0.018, -0.315, 0.0)   ## hombro → codo (x * lado), pose neutral
const ANTEBRAZO_LARGO := Vector3(0.006, -0.30, 0.0) ## codo → muñeca (x * lado)
## Suela respecto a la rodilla: talón y punta (z) y altura (y).
const SUELA_Y := 0.003
const TALON_Z := -0.062
const PUNTA_Z := 0.176

## Colores (variables para poder vestir distinto al jugador).
var camiseta := Color("eee9d9")
var short := Color("dddccf")
var tela_sombra := Color("d5d4c8")
var ocre := Color("b98c4e")
var marino := Color("2b3240")
var piel := Color("b98569")
var piel_sombra := Color("a06f58")
var pelo := Color("302824")
var cabello_claro := Color("3c312a")

var _esfera: Array
var _origen := Vector3.ZERO  ## se resta a cada vértice (origen de la pieza)

## Zonas de ropa (UV.x de cada vértice; UV.y = tono relativo a la zona). Las
## usa el shader de los peatones (recursos/peatones/peaton.gdshader) para
## vestir a cada uno con su fila de paleta (columna = zona) sin cambiar la
## malla. Con el material de color de vértice (jugador, NPC de la Catedral)
## no se notan. Las zonas desde UNIF_MARINO (dorsal, escudo, vivos) solo se
## ven con el uniforme original; a los demás se les aplastan.
enum Zona { PIEL, PELO, PLAYERA, MANGA, PUNO, DETALLE, PANTALON, RODILLA, CALCETA,
	ZAPATO, ACC_A, ACC_B, OJO, BOCA, PUPILA, LENTES, UNIF_MARINO, UNIF_OCRE }
var _zonas := {}            ## Color -> Vector2(zona, tono)
var _forzada := Vector2(-1, 1)  ## zona del contexto (calceta, manga…); x < 0 = por color
var _accesorio := 0         ## UV2.x: bit+1 del accesorio que se dibuja (0 = cuerpo)
## Fracción de lados de perfiles y esferas (1 = el modelo original, 5,732
## triángulos por cuerpo). Los peatones usan menos (ConfigPeatones.resolucion_modelo).
var resolucion := 1.0


func _ready() -> void:
	mesh = construir_completo()


func _preparar() -> void:
	_zonas = {
		camiseta: Vector2(Zona.PLAYERA, 1.0), short: Vector2(Zona.PANTALON, 1.0),
		tela_sombra: Vector2(Zona.ZAPATO, 1.0), piel: Vector2(Zona.PIEL, 1.0),
		piel_sombra: Vector2(Zona.PIEL, 0.86), pelo: Vector2(Zona.PELO, 1.0),
		cabello_claro: Vector2(Zona.PELO, 1.18), marino: Vector2(Zona.DETALLE, 1.0),
		ocre: Vector2(Zona.UNIF_OCRE, 1.0), Color("ded6c6"): Vector2(Zona.OJO, 1.0),
		Color("80513f"): Vector2(Zona.BOCA, 1.0),
	}
	if _esfera.is_empty():
		var esfera := SphereMesh.new()
		esfera.radius = 0.5
		esfera.height = 1.0
		esfera.radial_segments = maxi(6, roundi(12 * resolucion))
		esfera.rings = maxi(3, roundi(5 * resolucion))
		_esfera = esfera.get_mesh_arrays()


## La malla de una sola superficie, en la pose original (brazos pensativos).
func construir_completo() -> ArrayMesh:
	_preparar()
	var superficie := SurfaceTool.new()
	superficie.begin(Mesh.PRIMITIVE_TRIANGLES)
	_uniforme(superficie)
	for lado: float in [-1.0, 1.0]:
		_pierna(superficie, lado, 0)
	_brazos(superficie, _esfera)
	_cara(superficie, _esfera)
	superficie.index()
	return superficie.commit()


## Las piezas articuladas (ver Pieza), cada una con origen en su articulación.
func construir_piezas() -> Array[ArrayMesh]:
	_preparar()
	var piezas: Array[ArrayMesh] = []
	piezas.resize(NUM_PIEZAS)
	piezas[Pieza.TORSO] = _pieza(PELVIS, func(st: SurfaceTool) -> void:
		_uniforme(st)
		_cara(st, _esfera))
	for lado: float in [-1.0, 1.0]:
		var der := lado > 0.0
		var hombro := Vector3(HOMBRO.x * lado, HOMBRO.y, HOMBRO.z)
		var codo := hombro + Vector3(BRAZO_LARGO.x * lado, BRAZO_LARGO.y, BRAZO_LARGO.z)
		var punio := codo + Vector3(ANTEBRAZO_LARGO.x * lado, ANTEBRAZO_LARGO.y, ANTEBRAZO_LARGO.z)
		piezas[Pieza.BRAZO_DER if der else Pieza.BRAZO_IZQ] = _pieza(hombro, func(st: SurfaceTool) -> void:
			_brazo_superior(st, _esfera, hombro, codo, not der))
		piezas[Pieza.ANTEBRAZO_DER if der else Pieza.ANTEBRAZO_IZQ] = _pieza(codo, func(st: SurfaceTool) -> void:
			_antebrazo(st, _esfera, codo, punio))
		piezas[Pieza.MUSLO_DER if der else Pieza.MUSLO_IZQ] = _pieza(Vector3(lado * CADERA_X, CADERA_Y, 0),
			func(st: SurfaceTool) -> void: _pierna(st, lado, 1))
		piezas[Pieza.PIERNA_DER if der else Pieza.PIERNA_IZQ] = _pieza(Vector3(lado * CADERA_X, RODILLA.y, RODILLA.z),
			func(st: SurfaceTool) -> void: _pierna(st, lado, 2))
	return piezas


func _pieza(origen: Vector3, dibujar: Callable) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_origen = origen
	dibujar.call(st)
	_origen = Vector3.ZERO
	st.index()
	return st.commit()


func _uniforme(st: SurfaceTool) -> void:
	_perfil(st, Vector3.ZERO, [
		Vector4(0.917, 0.181, 0.128, -0.01),
		Vector4(0.958, 0.173, 0.119, -0.01),
		Vector4(1.017, 0.169, 0.106, -0.006),
		Vector4(1.105, 0.158, 0.107, -0.008),
		Vector4(1.215, 0.170, 0.124, 0.0),
		Vector4(1.324, 0.193, 0.136, 0.0),
		Vector4(1.390, 0.208, 0.111, -0.004),
		Vector4(1.427, 0.079, 0.084, 0.006),
	], camiseta, Basis.IDENTITY, 16)
	_perfil(st, Vector3.ZERO, [
		Vector4(1.409, 0.076, 0.075, 0.006),
		Vector4(1.430, 0.069, 0.072, 0.005),
	], marino)
	_perfil(st, Vector3.ZERO, [
		Vector4(1.424, 0.057, 0.061, 0.007),
		Vector4(1.510, 0.050, 0.050, 0.011),
	], piel_sombra)
	_perfil(st, Vector3.ZERO, [
		Vector4(0.844, 0.171, 0.107, -0.013),
		Vector4(0.892, 0.178, 0.117, -0.013),
		Vector4(0.950, 0.166, 0.110, -0.013),
	], short, Basis.IDENTITY, 16)
	var escudo := Basis(Vector3.BACK, PI * 0.25)
	forzar(Zona.UNIF_MARINO)
	_rectangulo(st, Vector3(-0.100, 1.304, 0.132), Vector2(0.054, 0.054), marino, escudo)
	_dorsal(st)
	soltar()
	_rectangulo(st, Vector3(-0.100, 1.304, 0.133), Vector2(0.028, 0.028), ocre, escudo)


## Pierna de un lado. parte: 0 = completa, 1 = muslo (cadera→rodilla),
## 2 = pierna (rodilla→pie). Muslo y pierna se enciman en la rodilla para que
## no se abra hueco al doblarla.
func _pierna(st: SurfaceTool, lado: float, parte: int) -> void:
	var pierna := Vector3(lado * 0.093, 0, 0)
	if parte != 2:
		_perfil(st, pierna, [
			Vector4(0.652, 0.082, 0.096, 0.011),
			Vector4(0.675, 0.085, 0.097, 0.014),
			Vector4(0.761, 0.090, 0.096, -0.003),
			Vector4(0.851, 0.087, 0.091, -0.013),
			Vector4(0.917, 0.086, 0.089, -0.013),
		], short)
	forzar(Zona.RODILLA)
	if parte == 0:
		_perfil(st, pierna, [
			Vector4(0.413, 0.058, 0.058, 0.004),
			Vector4(0.499, 0.057, 0.062, 0.015),
			Vector4(0.560, 0.064, 0.072, 0.021),
			Vector4(0.685, 0.075, 0.084, 0.005),
		], piel)
	elif parte == 1:
		_perfil(st, pierna, [
			Vector4(0.465, 0.057, 0.060, 0.010),
			Vector4(0.499, 0.057, 0.062, 0.015),
			Vector4(0.560, 0.064, 0.072, 0.021),
			Vector4(0.685, 0.075, 0.084, 0.005),
		], piel)
		# rótula: tapa la articulación al doblar
		_ovalo(st, _esfera, Vector3(pierna.x, RODILLA.y, RODILLA.z), Vector3(0.112, 0.118, 0.118), piel)
		soltar()
		return
	else:
		_perfil(st, pierna, [
			Vector4(0.413, 0.058, 0.058, 0.004),
			Vector4(0.499, 0.057, 0.062, 0.015),
			Vector4(0.535, 0.060, 0.067, 0.018),
		], piel)
	forzar(Zona.CALCETA)
	_perfil(st, pierna, [
		Vector4(0.096, 0.038, 0.039, -0.007),
		Vector4(0.172, 0.041, 0.042, -0.012),
		Vector4(0.276, 0.054, 0.054, -0.008),
		Vector4(0.369, 0.065, 0.062, 0.0),
		Vector4(0.438, 0.060, 0.058, 0.007),
	], camiseta)
	forzar(Zona.CALCETA, 0.7)
	_perfil(st, pierna, [
		Vector4(0.416, 0.063, 0.060, 0.005),
		Vector4(0.439, 0.060, 0.058, 0.007),
	], marino)
	soltar()
	_perfil(st, pierna, [
		Vector4(0.019, 0.058, 0.119, 0.059),
		Vector4(0.054, 0.057, 0.116, 0.058),
		Vector4(0.082, 0.053, 0.103, 0.046),
		Vector4(0.116, 0.045, 0.061, 0.008),
		Vector4(0.137, 0.041, 0.047, -0.006),
	], tela_sombra)
	forzar(Zona.ZAPATO, 0.4)  # suela
	_perfil(st, pierna, [
		Vector4(0.003, 0.060, 0.119, 0.057),
		Vector4(0.026, 0.061, 0.122, 0.057),
	], marino)
	forzar(Zona.ZAPATO, 0.75)
	for z: float in [0.054, 0.077, 0.10]:
		_rectangulo(st, Vector3(pierna.x, 0.112 - z * 0.31, z), Vector2(0.061, 0.010), ocre,
			Basis(Vector3.RIGHT, -0.35))
	soltar()


func _dorsal(st: SurfaceTool) -> void:
	# La X positiva se ve a la izquierda desde la espalda.
	var giro := Basis(Vector3.UP, PI)
	var z := -0.137
	_rectangulo(st, Vector3(0.054, 1.235, z), Vector2(0.026, 0.175), marino, giro)
	_rectangulo(st, Vector3(0.071, 1.302, z), Vector2(0.036, 0.024), marino,
		giro * Basis(Vector3.BACK, 0.4))
	_rectangulo(st, Vector3(0.055, 1.154, z), Vector2(0.064, 0.026), marino, giro)
	for y: float in [1.154, 1.235, 1.315]:
		_rectangulo(st, Vector3(-0.047, y, z), Vector2(0.065, 0.023), marino, giro)
	for x: float in [-0.081, -0.013]:
		_rectangulo(st, Vector3(x, 1.235, z), Vector2(0.019, 0.167), marino, giro)


func _brazos(st: SurfaceTool, ovalo: Array) -> void:
	var hombro_izq := Vector3(-0.186, 1.389, 0.002)
	var codo_izq := Vector3(-0.242, 1.074, 0.066)
	var punio_izq := Vector3(0.118, 1.079, 0.163)
	var hombro_der := Vector3(0.188, 1.389, 0.005)
	var codo_der := Vector3(0.173, 1.089, 0.206)
	var punio_der := Vector3(0.072, 1.436, 0.195)
	_manga(st, ovalo, hombro_izq, codo_izq, punio_izq)
	_manga(st, ovalo, hombro_der, codo_der, punio_der)
	_tubo(st, hombro_izq.lerp(codo_izq, 0.31), hombro_izq.lerp(codo_izq, 0.49), 0.078, 0.074, marino)
	var base_indice := Vector3(0.061, 1.468, 0.186)
	var punta_indice := Vector3(0.023, 1.504, 0.101)
	var eje := punta_indice - base_indice
	_ovalo(st, ovalo, (base_indice + punta_indice) * 0.5, Vector3(0.023, eje.length() + 0.017, 0.024),
		piel, Basis(Quaternion(Vector3.UP, eje.normalized())))


func _manga(st: SurfaceTool, ovalo: Array, hombro: Vector3, codo: Vector3, punio: Vector3) -> void:
	_brazo_superior(st, ovalo, hombro, codo, false)
	_antebrazo(st, ovalo, codo, punio)


## Hombro → codo (con el codo redondo que tapa la articulación).
## franja: la cinta marino que el modelo lleva en el brazo izquierdo.
func _brazo_superior(st: SurfaceTool, ovalo: Array, hombro: Vector3, codo: Vector3, franja: bool) -> void:
	_tubo(st, hombro, codo, 0.079, 0.054, camiseta)
	forzar(Zona.MANGA)  # el codo: con manga corta va de piel
	_ovalo(st, ovalo, codo, Vector3(0.107, 0.115, 0.104), camiseta)
	soltar()
	var vivo_inicio := hombro.lerp(codo, 0.04) + Vector3.BACK * 0.080
	var vivo_fin := hombro.lerp(codo, 0.88) + Vector3.BACK * 0.062
	_tubo(st, vivo_inicio, vivo_fin, 0.006, 0.005, ocre, 6)
	if franja:
		forzar(Zona.UNIF_MARINO)
		_tubo(st, hombro.lerp(codo, 0.31), hombro.lerp(codo, 0.49), 0.078, 0.074, marino)
		soltar()


## Codo → puño, con la mano.
func _antebrazo(st: SurfaceTool, ovalo: Array, codo: Vector3, punio: Vector3) -> void:
	forzar(Zona.MANGA)
	_tubo(st, codo, punio, 0.052, 0.042, camiseta)
	forzar(Zona.PUNO)
	_tubo(st, codo.lerp(punio, 0.91), punio, 0.046, 0.043, marino)
	soltar()
	_tubo(st, codo.lerp(punio, 0.12) + Vector3.BACK * 0.058,
		codo.lerp(punio, 0.84) + Vector3.BACK * 0.057, 0.005, 0.005, ocre, 6)
	var hacia_mano := (punio - codo).normalized()
	_ovalo(st, ovalo, punio + hacia_mano * 0.030, Vector3(0.069, 0.095, 0.052),
		piel, Basis(Quaternion(Vector3.UP, hacia_mano)))


func _cara(st: SurfaceTool, ovalo: Array) -> void:
	_perfil(st, Vector3.ZERO, [
		Vector4(1.479, 0.038, 0.048, 0.021),
		Vector4(1.498, 0.061, 0.065, 0.014),
		Vector4(1.536, 0.079, 0.078, 0.011),
		Vector4(1.575, 0.094, 0.088, 0.009),
		Vector4(1.612, 0.096, 0.082, 0.011),
		Vector4(1.646, 0.096, 0.081, 0.011),
		Vector4(1.682, 0.088, 0.079, 0.004),
		Vector4(1.709, 0.062, 0.063, 0.001),
	], piel, Basis.IDENTITY, 16)
	_perfil(st, Vector3.ZERO, [
		Vector4(1.560, 0.071, 0.031, -0.071),
		Vector4(1.616, 0.094, 0.049, -0.054),
		Vector4(1.664, 0.102, 0.092, 0.0),
		Vector4(1.710, 0.100, 0.104, 0.0),
		Vector4(1.743, 0.079, 0.090, -0.005),
		Vector4(1.757, 0.043, 0.059, -0.008),
	], pelo, Basis.IDENTITY, 16)
	_ovalo(st, ovalo, Vector3(-0.020, 1.733, 0.070), Vector3(0.144, 0.082, 0.117),
		cabello_claro, Basis(Vector3.BACK, 0.21))
	_ovalo(st, ovalo, Vector3(0.035, 1.716, 0.072), Vector3(0.109, 0.068, 0.109),
		pelo, Basis(Vector3.BACK, -0.27))
	for lado: float in [-1.0, 1.0]:
		var x := lado * 0.040
		_ovalo(st, ovalo, Vector3(lado * 0.095, 1.592, -0.004), Vector3(0.032, 0.063, 0.039), piel_sombra)
		_ovalo(st, ovalo, Vector3(lado * 0.088, 1.640, 0.023), Vector3(0.030, 0.072, 0.085), pelo)
		var giro := Basis(Vector3.BACK, lado * 0.07)
		_ovalo(st, ovalo, Vector3(x, 1.610, 0.088), Vector3(0.044, 0.016, 0.021), piel_sombra, giro)
		_ovalo(st, ovalo, Vector3(x, 1.609, 0.095), Vector3(0.039, 0.011, 0.012), Color("ded6c6"), giro)
		forzar(Zona.PUPILA)
		_ovalo(st, ovalo, Vector3(x - 0.003, 1.609, 0.102), Vector3(0.013, 0.013, 0.006), pelo)
		soltar()
		_tubo(st, Vector3(x - 0.023, 1.630 + lado * 0.003, 0.092),
			Vector3(x + 0.022, 1.632 + lado * 0.011, 0.090), 0.004, 0.003, pelo, 6)
	_perfil(st, Vector3.ZERO, [
		Vector4(1.560, 0.005, 0.006, 0.094),
		Vector4(1.568, 0.014, 0.016, 0.102),
		Vector4(1.579, 0.019, 0.021, 0.107),
		Vector4(1.612, 0.010, 0.017, 0.101),
		Vector4(1.637, 0.008, 0.009, 0.092),
	], piel, Basis.IDENTITY, 10)
	_ovalo(st, ovalo, Vector3(-0.007, 1.537, 0.094), Vector3(0.052, 0.006, 0.013), Color("80513f"))


func _tubo(st: SurfaceTool, a: Vector3, b: Vector3, radio_inicio: float, radio_fin: float,
		color: Color, lados: int = 12) -> void:
	var eje := b - a
	var largo := eje.length()
	_perfil(st, a, [
		Vector4(0, radio_inicio, radio_inicio, 0),
		Vector4(largo * 0.53, lerpf(radio_inicio, radio_fin, 0.3), lerpf(radio_inicio, radio_fin, 0.3), 0),
		Vector4(largo, radio_fin, radio_fin, 0),
	], color, Basis(Quaternion(Vector3.UP, eje.normalized())), lados)


## Cada anillo tiene (altura, radio X, radio Z, desplazamiento Z) en coordenadas locales.
func _perfil(st: SurfaceTool, centro: Vector3, anillos: Array[Vector4], color: Color,
		giro: Basis = Basis.IDENTITY, lados: int = 12) -> void:
	lados = maxi(4, roundi(lados * resolucion))
	var puntos := PackedVector3Array()
	var normales := PackedVector3Array()
	for i in anillos.size():
		for lado in lados:
			var angulo := TAU * lado / lados
			var anillo := anillos[i]
			var tangente := Vector3(-sin(angulo) * anillo.y, 0, cos(angulo) * anillo.z)
			var eje := _punto(anillos[mini(i + 1, anillos.size() - 1)], angulo) - _punto(anillos[maxi(i - 1, 0)], angulo)
			puntos.append(centro + giro * _punto(anillo, angulo))
			normales.append(giro * eje.cross(tangente).normalized())
	_pintar(st, color)
	for i in anillos.size() - 1:
		for lado in lados:
			var a := i * lados + lado
			var b := i * lados + (lado + 1) % lados
			for k in [a, b, b + lados, a, b + lados, a + lados]:
				st.set_normal(normales[k])
				st.add_vertex(puntos[k] - _origen)
	var fin := (anillos.size() - 1) * lados
	var base := centro + giro * Vector3(0, anillos[0].x, anillos[0].w)
	var cima := centro + giro * Vector3(0, anillos[-1].x, anillos[-1].w)
	for lado in lados:
		var sig := (lado + 1) % lados
		_triangulo(st, base, puntos[sig], puntos[lado], giro * Vector3.DOWN)
		_triangulo(st, cima, puntos[fin + lado], puntos[fin + sig], giro * Vector3.UP)


func _punto(anillo: Vector4, angulo: float) -> Vector3:
	return Vector3(cos(angulo) * anillo.y, anillo.x, sin(angulo) * anillo.z + anillo.w)


func _rectangulo(st: SurfaceTool, centro: Vector3, tamano: Vector2, color: Color,
		giro: Basis = Basis.IDENTITY) -> void:
	var h := tamano * 0.5
	var a := centro + giro * Vector3(-h.x, -h.y, 0)
	var b := centro + giro * Vector3(-h.x, h.y, 0)
	var c := centro + giro * Vector3(h.x, h.y, 0)
	var d := centro + giro * Vector3(h.x, -h.y, 0)
	_pintar(st, color)
	_triangulo(st, a, b, c, giro * Vector3.BACK)
	_triangulo(st, a, c, d, giro * Vector3.BACK)


func _triangulo(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3) -> void:
	st.set_normal(normal)
	st.add_vertex(a - _origen)
	st.add_vertex(b - _origen)
	st.add_vertex(c - _origen)


func _ovalo(st: SurfaceTool, forma: Array, centro: Vector3, escala: Vector3,
		color: Color, giro: Basis = Basis.IDENTITY) -> void:
	var vertices: PackedVector3Array = forma[Mesh.ARRAY_VERTEX]
	var normales: PackedVector3Array = forma[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = forma[Mesh.ARRAY_INDEX]
	var base := giro.scaled_local(escala)
	var base_normal := base.inverse().transposed()
	_pintar(st, color)
	for i in indices:
		st.set_normal((base_normal * normales[i]).normalized())
		st.add_vertex(centro + base * vertices[i] - _origen)


## Color de vértice + zona de ropa (UV) + accesorio (UV2).
func _pintar(st: SurfaceTool, color: Color) -> void:
	st.set_color(color)
	st.set_uv(_forzada if _forzada.x >= 0.0 else _zonas.get(color, Vector2(Zona.PIEL, 1.0)))
	st.set_uv2(Vector2(_accesorio, 0))


## Lo que se dibuje hasta soltar() va en esa zona (p. ej. la calceta, que es
## del color de la camiseta pero no es playera).
func forzar(zona: int, tono := 1.0) -> void:
	_forzada = Vector2(zona, tono)


func soltar() -> void:
	_forzada = Vector2(-1, 1)
