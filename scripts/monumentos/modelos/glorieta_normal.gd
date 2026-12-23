extends RefCounted
## Glorieta de la Normal (Rotonda La Normal: Av. Alcalde y Av. Ávila Camacho,
## frente a la Benemérita y Centenaria Escuela Normal de Jalisco). Hoy es un
## parque redondo (Ø ~137 m, OSM way 155365416, en "plazas_osm") con pista,
## juegos y bici-escuela. Lo que se modela:
##  - "Ave Tototl" (Federico Silva; inscripción "Para Guadalajara de Federico
##    Silva 2024", acero; OSM way 1300282365): escultura monumental geométrica
##    de un ave, hecha de planos de acero. Forma y color APROXIMADOS (estilo
##    del autor: planos angulosos de acero pintado).
##  - El quiosco de sombra redondo (OSM relation 18437762, techo a 5 m).
##  - "Big Big Steps" (Rodrigo de la Sierra, 2024): su personaje cabezón dando
##    un paso largo. Aproximado.
##  - Faroles en el anillo del parque.
## Ancla al centro de la rotonda; rot = 0 (x = este, z = sur).

const ACERO := Color(0.62, 0.2, 0.13)
const ACERO_OSC := Color(0.3, 0.1, 0.07)
const BLANCO := Color(0.95, 0.95, 0.93)
const FAROL := Color(0.18, 0.2, 0.2)
## Posiciones (locales) de lo que hay en la rotonda (de OSM).
const P_AVE := Vector3(37.5, 0, -17.0)
const P_SOMBRA := Vector3(7.0, 0, 5.0)
const P_PASOS := Vector3(9.0, 0, 56.0)


func construir(k: KitMonumento) -> void:
	k.con(Transform3D(Basis(Vector3.UP, deg_to_rad(-30.0)).scaled(Vector3.ONE * 1.35), P_AVE), func() -> void: _ave(k))
	k.col_caja(P_AVE + Vector3(0, 2.7, 0), Vector3(4.0, 5.4, 3.2), -30.0)
	k.con(Transform3D(Basis.IDENTITY, P_SOMBRA), func() -> void: _sombra(k))
	if k.lejos:
		return
	k.con(Transform3D(Basis(Vector3.UP, deg_to_rad(200.0)), P_PASOS), func() -> void: _pasos(k))
	# faroles en el anillo interior del parque
	for i in 16:
		var a := TAU * (i + 0.5) / 16.0
		var p := Vector3(cos(a) * 58.0, 0, sin(a) * 58.0)
		k.cilindro(p, 0.12, 0.08, -0.5, 4.5, 6, "metal", FAROL, 1.0, false)
		k.esfera(p + Vector3(0, 4.7, 0), 0.25, 6, "liso", Color(1.0, 0.97, 0.85))
		k.col_cilindro(p, 0.15, 4.5)


## Ave de planos de acero (~9 m): patas en A, cuerpo inclinado, cuello alto con
## pico, dos alas grandes abiertas hacia arriba y cola. Frente hacia +x.
func _ave(k: KitMonumento) -> void:
	# zócalo de concreto
	k.caja(Vector3(0, -0.3, 0), Vector3(7.0, 0.9, 5.0), "concreto", Color(0.75, 0.74, 0.7), 2.0)
	# patas (placas inclinadas)
	for s: float in [-1.0, 1.0]:
		var pata := PackedVector2Array([Vector2(-1.2, 0), Vector2(-0.3, 0), Vector2(0.6, 3.6), Vector2(-0.2, 3.6)])
		k.extruir(pata, Transform3D(Basis.IDENTITY, Vector3(0, 0.15, 0.9 * s - 0.12)), 0.24, "metal", ACERO, 2.0)
	# cuerpo: prisma de perfil romboidal, a lo ancho en z
	var cuerpo := PackedVector2Array([Vector2(-3.2, 4.6), Vector2(-0.6, 3.2), Vector2(2.4, 4.0), Vector2(1.4, 5.6), Vector2(-1.2, 5.8)])
	k.extruir(cuerpo, Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.8)), 1.6, "metal", ACERO, 2.0)
	# cuello y cabeza con pico
	var cuello := PackedVector2Array([Vector2(1.4, 5.2), Vector2(2.4, 4.2), Vector2(3.2, 7.6), Vector2(2.4, 8.2)])
	k.extruir(cuello, Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.35)), 0.7, "metal", ACERO, 2.0)
	var cabeza := PackedVector2Array([Vector2(2.2, 8.0), Vector2(3.0, 7.4), Vector2(4.9, 7.9), Vector2(3.0, 8.9)])
	k.extruir(cabeza, Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.3)), 0.6, "metal", ACERO_OSC, 2.0)
	# cola: placa en abanico hacia atrás
	var cola := PackedVector2Array([Vector2(-2.8, 4.6), Vector2(-5.2, 3.4), Vector2(-5.4, 5.6), Vector2(-2.6, 5.4)])
	k.extruir(cola, Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.15)), 0.3, "metal", ACERO, 2.0)
	# alas: dos placas triangulares grandes abiertas hacia arriba y afuera
	for s: float in [-1.0, 1.0]:
		var ala := PackedVector2Array([Vector2(-1.8, 0), Vector2(1.6, 0), Vector2(-0.4, 4.6), Vector2(-3.2, 3.2)])
		var giro := Basis(Vector3.RIGHT, deg_to_rad(-62.0 * s))
		k.extruir(ala, Transform3D(giro, Vector3(0, 5.3, 0.7 * s)), 0.22, "metal", ACERO, 2.0)


## Quiosco de sombra redondo (Ø ~9.6 m, techo a 5 m) sobre columnas.
func _sombra(k: KitMonumento) -> void:
	k.torno([Vector2(4.8, 4.6), Vector2(4.8, 5.0), Vector2(1.0, 5.6), Vector2(0.0, 5.65)], k.lados(16), "liso", BLANCO, 2.0)
	k.torno([Vector2(4.8, 4.6), Vector2(0.0, 4.6)], k.lados(16), "liso", BLANCO.darkened(0.15), 2.0)
	k.cilindro(Vector3.ZERO, 0.3, 0.3, -0.5, 4.6, 8, "liso", BLANCO, 1.0, false)
	k.col_cilindro(Vector3.ZERO, 0.3, 4.6)
	for i in 6:
		var a := TAU * i / 6.0
		var p := Vector3(cos(a) * 3.8, 0, sin(a) * 3.8)
		k.cilindro(p, 0.12, 0.12, -0.5, 4.6, 6, "metal", Color(0.85, 0.85, 0.85), 1.0, false)
		k.col_cilindro(p, 0.15, 4.6)


## "Big Big Steps": figura blanca cabezona (~3.5 m) dando un paso largo.
func _pasos(k: KitMonumento) -> void:
	k.caja(Vector3(0, -0.2, 0), Vector3(3.2, 0.6, 1.6), "concreto", Color(0.7, 0.7, 0.68), 2.0)
	# piernas abiertas (paso largo) y cuerpo
	k.barra(Vector3(-0.9, 0.1, 0), Vector3(-0.15, 1.2, 0), 0.22, 6, "liso", BLANCO)
	k.barra(Vector3(0.95, 0.1, 0), Vector3(0.15, 1.2, 0), 0.22, 6, "liso", BLANCO)
	k.torno([Vector2(0.35, 1.1), Vector2(0.48, 1.5), Vector2(0.42, 2.0), Vector2(0.2, 2.2), Vector2(0.0, 2.25)], 8, "liso", BLANCO, 1.0)
	k.esfera(Vector3(0, 2.75, 0), 0.75, 10, "liso", BLANCO)
	k.barra(Vector3(0.35, 1.95, 0), Vector3(0.75, 1.4, 0.2), 0.11, 5, "liso", BLANCO)
	k.barra(Vector3(-0.35, 1.95, 0), Vector3(-0.7, 1.5, -0.2), 0.11, 5, "liso", BLANCO)
	k.col_caja(Vector3(0, 1.5, 0), Vector3(2.4, 3.0, 1.2))
