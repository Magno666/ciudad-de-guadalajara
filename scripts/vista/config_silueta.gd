class_name ConfigSilueta
extends Resource
## Parámetros de la silueta lejana de la ciudad (LOD muy simplificado de todo el
## mapa). Los usa la herramienta scripts/herramientas/generar_silueta.gd al
## generarla y scripts/vista/silueta.gd al cargarla. Se editan en
## recursos/config_silueta.tres.

@export_group("Generación")
@export_dir var carpeta_salida: String = "res://mapa/silueta"
## Lado de cada bloque de silueta (1 archivo / 1 draw call por bloque).
@export var bloque_m: float = 1000.0
## Lo bajo se resume en una rejilla de celdas de este lado (m) por cuadro.
@export var celda_m: float = 25.0
## Fracción de la celda cubierta por edificios para que cuente como construida.
@export_range(0.0, 1.0, 0.01) var cobertura_min: float = 0.35
## Las alturas de la rejilla se redondean a este paso (menos pasos = cajas más grandes).
@export var paso_altura_m: float = 3.3
## Hueco entre cajas vecinas (cada caja se encoge esto por lado): deja ver calles.
@export var margen_m: float = 3.0
## Separación de los puntos con que se mide qué celdas cubre un edificio grande.
@export var muestreo_m: float = 5.0
## Edificios con esta altura o más van como caja propia (orientada a su planta).
@export var alto_torre_m: float = 23.0
## Mezcla la altura de la celda: 0 = promedio por área, 1 = la máxima.
@export_range(0.0, 1.0, 0.05) var peso_altura_max: float = 0.35

@export_group("Nivel lejano")
## Segundo juego de bloques, aún más simple, para lo que está lejos (lo usa la
## calidad de vista pasando silueta_detalle_m): celdas grandes, sin parques ni
## avenidas; las torres sí van (son el perfil de la ciudad).
@export var celda_lejana_m: float = 125.0
## El nivel lejano va en superbloques de este lado (m; múltiplo de bloque_m):
## 4 km = 16 bloques de 1 km en un solo draw call.
@export var superbloque_m: float = 4000.0

@export_group("Suelo, parques y avenidas")
@export var parques: bool = true
@export var parque_area_min_m2: float = 1500.0
@export var avenidas: bool = true
@export var tipos_avenida: PackedStringArray = PackedStringArray(["motorway", "trunk", "primary"])
@export var y_suelo: float = 0.0
@export var y_parque: float = 0.04
@export var y_avenida: float = 0.08
## Con relieve (mapa/relieve/): superbloques de puro terreno hasta esta distancia
## de la Catedral donde no hay ciudad (cerros, La Primavera, la Barranca). 0 = ninguno.
@export var terreno_radio_km: float = 40.0

@export_group("Colores (sin textura)")
## Los colores planos salen del promedio de cada casilla del atlas de la ciudad
## (mismo cálculo que el shader de la ciudad: textura × tinte donde alfa = 1),
## para que la silueta tenga el mismo tono que los cuadros reales.
## Del material se leen el atlas, cuántas casillas tiene (columnas × filas) y su
## relleno: así no se desincronizan si el atlas cambia (antes había un 8 fijo
## y el atlas es de 16×8: los colores salían de las casillas equivocadas).
@export_file("*.tres") var material_ciudad: String = "res://recursos/mat_ciudad.tres"
## Ajuste fino: <1 oscurece muros / azoteas / suelo de la silueta.
@export_range(0.0, 2.0, 0.01) var tono_muro: float = 1.0
@export_range(0.0, 2.0, 0.01) var tono_azotea: float = 1.0
@export_range(0.0, 2.0, 0.01) var tono_suelo: float = 1.0

@export_group("Carga en el juego")
## Cada cuánto (s) revisa qué bloques entran o salen del radio.
@export var intervalo_s: float = 0.5
@export var material: Material = preload("res://recursos/mat_silueta.tres")
