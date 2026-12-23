class_name AccesoriosPeaton
extends ModeloVecino
## Piezas extra de los peatones (sombrero, mochila, bolsa del mandado…), todas
## en DOS mallas: las que van pegadas al torso y las que lleva la mano derecha.
## Cada accesorio marca sus vértices con UV2.x = bit + 1; el shader de los
## peatones aplasta los que la persona no trae (INSTANCE_CUSTOM.y = máscara).
## Así son 2 MultiMesh (2 draw calls) para todos los accesorios de todos los
## tipos. Colores: zonas ACC_A / ACC_B / PELO / PANTALON… de la paleta de cada
## persona (ver Zona en el modelo).
## Low-poly a propósito: esfera de 8×4 y perfiles de 8 lados.

## Accesorios del torso (bit = índice). Máximo 11 por grupo: la máscara viaja
## en INSTANCE_CUSTOM, que GL Compatibility guarda en media precisión.
const TORSO := ["sombrero", "gorra", "mochila", "corbata", "falda", "delantal",
	"pelo_largo", "chongo", "panza", "lentes"]
## Accesorios de la mano derecha (van en la pieza ANTEBRAZO_DER).
const MANO := ["bolsa_mandado", "hielera", "periodico"]

var _bola: Array


## {"torso": ArrayMesh (origen en PELVIS), "mano": ArrayMesh (origen en el codo derecho)}
func construir_accesorios() -> Dictionary:
	_preparar()
	var esfera := SphereMesh.new()
	esfera.radius = 0.5
	esfera.height = 1.0
	esfera.radial_segments = 8
	esfera.rings = 4
	_bola = esfera.get_mesh_arrays()
	var torso := _pieza(PELVIS, _dibujar_torso)
	var hombro := Vector3(HOMBRO.x, HOMBRO.y, HOMBRO.z)
	var codo := hombro + BRAZO_LARGO
	var mano := _pieza(codo, _dibujar_mano.bind(codo + ANTEBRAZO_LARGO))
	return {"torso": torso, "mano": mano}


## Máscara (bits) de una lista de nombres de accesorios para un grupo.
static func mascara(nombres: PackedStringArray, grupo: Array) -> int:
	var m := 0
	for n in nombres:
		var i := grupo.find(n)
		if i >= 0:
			m |= 1 << i
	return m


func _acc(nombre: String) -> void:
	_accesorio = TORSO.find(nombre) + 1


func _dibujar_torso(st: SurfaceTool) -> void:
	var c := Color.WHITE
	# sombrero de palma: ala ancha y copa
	_acc("sombrero")
	forzar(Zona.ACC_A)
	_perfil(st, Vector3.ZERO, [
		Vector4(1.690, 0.215, 0.225, 0.01), Vector4(1.705, 0.215, 0.225, 0.01)], c, Basis.IDENTITY, 10)
	_perfil(st, Vector3.ZERO, [
		Vector4(1.700, 0.112, 0.118, 0.008), Vector4(1.790, 0.100, 0.106, 0.008),
		Vector4(1.830, 0.072, 0.080, 0.008)], c, Basis.IDENTITY, 8)
	forzar(Zona.ACC_B)
	_perfil(st, Vector3.ZERO, [
		Vector4(1.705, 0.114, 0.120, 0.008), Vector4(1.728, 0.112, 0.118, 0.008)], c, Basis.IDENTITY, 8)
	# gorra: casquete + visera
	_acc("gorra")
	forzar(Zona.ACC_A)
	_ovalo(st, _bola, Vector3(0, 1.722, 0.0), Vector3(0.226, 0.15, 0.236), c)
	forzar(Zona.ACC_A, 0.8)
	_ovalo(st, _bola, Vector3(0, 1.708, 0.125), Vector3(0.18, 0.02, 0.15), c)
	# mochila en la espalda con tirantes
	_acc("mochila")
	forzar(Zona.ACC_A)
	_perfil(st, Vector3.ZERO, [
		Vector4(1.03, 0.12, 0.055, -0.205), Vector4(1.06, 0.14, 0.075, -0.215),
		Vector4(1.33, 0.14, 0.072, -0.21), Vector4(1.37, 0.11, 0.05, -0.195)], c, Basis.IDENTITY, 8)
	forzar(Zona.ACC_A, 0.75)  # bolsillo
	_ovalo(st, _bola, Vector3(0, 1.13, -0.262), Vector3(0.20, 0.13, 0.04), c)
	forzar(Zona.ACC_A, 0.7)
	for lado: float in [-1.0, 1.0]:
		var x := lado * 0.105
		_tubo(st, Vector3(x, 1.10, -0.15), Vector3(x, 1.40, -0.07), 0.016, 0.016, c, 4)
		_tubo(st, Vector3(x, 1.40, -0.07), Vector3(x, 1.38, 0.10), 0.016, 0.016, c, 4)
		_tubo(st, Vector3(x, 1.38, 0.10), Vector3(x * 1.1, 1.16, 0.125), 0.016, 0.016, c, 4)
	# corbata: nudo y hoja sobre el pecho
	_acc("corbata")
	forzar(Zona.ACC_B)
	_ovalo(st, _bola, Vector3(0, 1.395, 0.105), Vector3(0.045, 0.04, 0.035), c)
	_ovalo(st, _bola, Vector3(0, 1.29, 0.140), Vector3(0.055, 0.19, 0.022), c, Basis(Vector3.RIGHT, -0.12))
	_ovalo(st, _bola, Vector3(0, 1.15, 0.122), Vector3(0.072, 0.15, 0.022), c, Basis(Vector3.RIGHT, 0.18))
	# falda (del color del pantalón: la "ropa de abajo")
	_acc("falda")
	forzar(Zona.PANTALON)
	_perfil(st, Vector3.ZERO, [
		Vector4(0.985, 0.188, 0.134, -0.010), Vector4(0.88, 0.210, 0.155, -0.010),
		Vector4(0.62, 0.255, 0.215, 0.0), Vector4(0.60, 0.25, 0.21, 0.0)], c, Basis.IDENTITY, 10)
	# delantal: peto al frente + cintas
	_acc("delantal")
	forzar(Zona.ACC_B)
	# (perfil de 4 lados sin girar = rombo muy delgado: una tabla)
	_perfil(st, Vector3.ZERO, [
		Vector4(0.62, 0.15, 0.012, 0.135), Vector4(0.98, 0.17, 0.012, 0.125),
		Vector4(1.02, 0.12, 0.012, 0.125), Vector4(1.30, 0.10, 0.012, 0.150)], c, Basis.IDENTITY, 4)
	# pelo largo (cae por la espalda) y chongo
	_acc("pelo_largo")
	forzar(Zona.PELO)
	_ovalo(st, _bola, Vector3(0, 1.53, -0.072), Vector3(0.225, 0.42, 0.125), c)
	_acc("chongo")
	forzar(Zona.PELO)
	_ovalo(st, _bola, Vector3(0, 1.735, -0.118), Vector3(0.12, 0.115, 0.11), c)
	# panza (de la playera)
	_acc("panza")
	forzar(Zona.PLAYERA)
	_ovalo(st, _bola, Vector3(0, 1.03, 0.045), Vector3(0.34, 0.30, 0.25), c)
	# lentes oscuros
	_acc("lentes")
	forzar(Zona.LENTES)
	var oscuro := Color("1b1c1f")
	for lado: float in [-1.0, 1.0]:
		_ovalo(st, _bola, Vector3(lado * 0.041, 1.612, 0.103), Vector3(0.048, 0.032, 0.01), oscuro)
	_tubo(st, Vector3(-0.02, 1.618, 0.106), Vector3(0.02, 1.618, 0.106), 0.004, 0.004, oscuro, 4)
	soltar()
	_accesorio = 0


func _dibujar_mano(st: SurfaceTool, punio: Vector3) -> void:
	var c := Color.WHITE
	var asa := punio + Vector3(0, -0.04, 0.0)
	# bolsa del mandado (de rafia): cuerpo y asas hasta la mano
	_accesorio = MANO.find("bolsa_mandado") + 1
	forzar(Zona.ACC_A)
	var centro := Vector3(punio.x + 0.03, 0, punio.z)
	_perfil(st, centro, [
		Vector4(0.45, 0.07, 0.15, 0.0), Vector4(0.47, 0.08, 0.17, 0.0),
		Vector4(0.66, 0.085, 0.175, 0.0), Vector4(0.67, 0.08, 0.17, 0.0)], c, Basis.IDENTITY, 6)
	forzar(Zona.ACC_B)
	_perfil(st, centro, [
		Vector4(0.53, 0.083, 0.173, 0.0), Vector4(0.57, 0.084, 0.174, 0.0)], c, Basis.IDENTITY, 6)
	forzar(Zona.ACC_A, 0.8)
	for z: float in [-0.12, 0.12]:
		_tubo(st, centro + Vector3(0, 0.665, z), asa, 0.01, 0.01, c, 4)
	# hielera: caja con tapa de otro color
	_accesorio = MANO.find("hielera") + 1
	forzar(Zona.ACC_A)
	var caja := Vector3(punio.x + 0.07, 0, punio.z)
	var giro := Basis(Vector3.UP, PI * 0.25)
	_perfil(st, caja, [
		Vector4(0.46, 0.12, 0.19, 0.0), Vector4(0.64, 0.12, 0.19, 0.0)], c, giro, 4)
	forzar(Zona.ACC_B)
	_perfil(st, caja, [
		Vector4(0.64, 0.125, 0.195, 0.0), Vector4(0.68, 0.125, 0.195, 0.0)], c, giro, 4)
	_tubo(st, caja + Vector3(0, 0.68, -0.08), asa, 0.012, 0.012, c, 4)
	_tubo(st, caja + Vector3(0, 0.68, 0.08), asa, 0.012, 0.012, c, 4)
	# periódico doblado en la mano
	_accesorio = MANO.find("periodico") + 1
	forzar(Zona.OJO)  # papel: casi el blanco de los ojos
	_ovalo(st, _bola, punio + Vector3(0.012, -0.06, 0.02), Vector3(0.025, 0.24, 0.17), Color("d9d6cc"),
		Basis(Vector3.RIGHT, 0.2))
	soltar()
	_accesorio = 0
