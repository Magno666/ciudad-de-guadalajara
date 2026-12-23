class_name RasgosPersonaje
extends Resource
## Rasgos fijos de un personaje esquelético que NO son ropa: tono de piel y de
## pelo forzados, acné (granos activos, cicatrices y pozos) y lentes. Los usa
## Personaje (scripts/personajes/personaje.gd) según su variante de cuerpo
## (ConfigPersonaje.rasgos_por_variante): hoy, todos los Protagonistas
## (recursos/personajes/rasgos_protagonista.tres). Los demás cuerpos no tienen
## rasgos: el shader deja la capa apagada (acne = 0) y no hay lentes.
## La máscara del acné y la malla de los lentes las arma
## scripts/herramientas/preparar_rasgos.gd (los parámetros de abajo, grupo
## «Generar», son de esa herramienta).

@export_group("Piel y pelo")
## Tono de piel de destino (se tiñe conservando el detalle de la textura) y
## cuánto. Se aplica después de la ropa/paleta: así todos salen del mismo tono.
@export var piel_color := Color("9c6a4b")
@export_range(0, 1) var tenir_piel: float = 1.0
@export var pelo_color := Color("1d1712")
@export_range(0, 1) var tenir_pelo: float = 1.0

@export_group("Acné")
## Máscara en el espacio UV de la piel de MakeHuman (solo el rectángulo de la
## cara, `acne_rect`): R = granos activos (abultados y rojos), G = cicatrices
## (manchas planas), B = pozos (hundimiento, 1 = lo más hondo).
@export var acne_mascara: Texture2D
## Rectángulo (x, y, ancho, alto) de la UV de la piel que cubre la máscara.
@export var acne_rect := Rect2(0.0, 0.0, 1.0, 1.0)
## 0 = sin acné; 1 = la máscara tal cual.
@export_range(0, 2) var acne: float = 1.0
## Color de los granos activos (se multiplica por la luz de la piel).
@export var acne_activo := Color("8a2f26")
@export_range(0, 1) var acne_activo_fuerza: float = 0.85
## Color de las cicatrices planas (más oscuras y rojizas que la piel morena).
@export var acne_cicatriz := Color("5e3527")
@export_range(0, 1) var acne_cicatriz_fuerza: float = 0.55
## Cuánto se oscurece el fondo de los pozos (sombra de la depresión).
@export_range(0, 1) var acne_pozo_oscuro: float = 0.45
## Relieve (bump por derivadas de pantalla, sin tangentes): granos hacia
## afuera y pozos hacia adentro. 0 = sin relieve.
@export_range(0, 4) var acne_relieve: float = 1.2

@export_group("Lentes")
## Malla de los lentes en el espacio del hueso `lentes_hueso` (2 superficies:
## armazón y cristales). Vacío = sin lentes.
@export var lentes: Mesh
@export var lentes_hueso := "Head"
## Ajuste fino sobre la malla (coordenadas del hueso; metros y grados).
@export var lentes_posicion := Vector3.ZERO
@export var lentes_rotacion := Vector3.ZERO
@export var lentes_escala := Vector3.ONE
@export var armazon_color := Color("0b0b0d")
@export_range(0, 1) var armazon_rugosidad: float = 0.35
@export var cristal_color := Color(0.55, 0.62, 0.7, 0.16)
@export_range(0, 1) var cristal_rugosidad: float = 0.05
## Más lejos (m) no se dibujan (0 = siempre).
@export var lentes_hasta: float = 60.0
@export var lentes_cristales := true

@export_group("Generar (scripts/herramientas/preparar_rasgos.gd)")
@export var gen_semilla: int = 18
## Lado (px) de la máscara.
@export var gen_lado: int = 512
## Cuántos de cada uno y su radio (mm, mínimo y máximo).
@export var gen_activos: int = 46
@export var gen_radio_activo := Vector2(1.3, 2.6)
@export var gen_cicatrices: int = 46
@export var gen_radio_cicatriz := Vector2(1.4, 3.2)
## Pozos: picahielo (chicos y hondos), de caja (bordes rectos) y ondulados.
@export var gen_pozos_picahielo: int = 40
@export var gen_radio_picahielo := Vector2(0.5, 0.9)
@export var gen_pozos_caja: int = 26
@export var gen_radio_caja := Vector2(1.3, 2.3)
@export var gen_pozos_ondulados: int = 12
@export var gen_radio_ondulado := Vector2(2.8, 4.5)
## Zonas de la cara donde salen (cajas en metros, relativas al centro de los
## ojos en reposo: x a los lados, y arriba, z adelante) y su peso.
@export var gen_zonas: Array[AABB] = [
	AABB(Vector3(-0.075, -0.075, -0.07), Vector3(0.05, 0.06, 0.08)),   # mejilla der.
	AABB(Vector3(0.025, -0.075, -0.07), Vector3(0.05, 0.06, 0.08)),    # mejilla izq.
	AABB(Vector3(-0.06, 0.025, -0.06), Vector3(0.12, 0.05, 0.08)),     # frente
	AABB(Vector3(-0.045, -0.135, -0.06), Vector3(0.09, 0.05, 0.08)),   # mentón
	AABB(Vector3(-0.08, -0.12, -0.09), Vector3(0.16, 0.05, 0.06)),     # quijada
]
@export var gen_pesos := PackedFloat32Array([1.0, 1.0, 0.8, 0.5, 0.35])
## Donde NO (ojos, cejas, nariz, labios).
@export var gen_excluir: Array[AABB] = [
	AABB(Vector3(-0.065, -0.016, -0.05), Vector3(0.13, 0.04, 0.1)),    # ojos y cejas
	AABB(Vector3(-0.019, -0.06, -0.05), Vector3(0.038, 0.06, 0.12)),   # nariz
	AABB(Vector3(-0.03, -0.098, -0.05), Vector3(0.06, 0.028, 0.12)),   # labios
]
## Isla de la cara en la UV de la piel de MakeHuman (fuera de aquí no salen:
## cuello, interior de la boca).
@export var gen_isla_uv := Rect2(0.6, 0.2, 0.4, 0.6)
## a esta cabeza: escala por el ancho de los ojos y las patillas al ancho de
## la cabeza (+ `gen_lentes_holgura` m de cada lado).
@export var gen_lentes_glb := "res://recursos/personajes/fuente/lentes.glb"
@export var gen_lentes_armazon := "Armazón"
@export var gen_lentes_cristales := "Cristales"
@export var gen_lentes_ojos := "Ojos"
## Separación extra hacia adelante (m) para que el armazón no toque la cara.
@export var gen_lentes_adelante: float = 0.004
@export var gen_lentes_holgura: float = 0.004
## Engorda el armazón (m, a lo largo de las normales) para que se vea de lejos.
@export var gen_lentes_grosor: float = 0.0008
