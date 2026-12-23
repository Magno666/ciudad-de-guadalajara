class_name ConfigDetallesCasas
extends Resource
## Parámetros de los detalles de las casas (scripts/casas/detalles_casas.gd,
## docs/casas.md). Recurso del proyecto: recursos/casas/config_detalles_casas.tres.

## Distancia (m) a la cámara hasta la que se ve cada tipo de detalle. Más lejos
## no se dibuja (la silueta y el atlas de la fachada bastan).
@export var radios: Dictionary = {
	"pretil": 180.0, "cornisa": 150.0, "canal": 60.0, "alero": 130.0,
	"marco": 70.0, "balcon": 80.0, "proteccion": 50.0,
	"varilla": 80.0, "tendedero": 90.0, "antena": 120.0, "parabolica": 80.0,
	"calentador": 120.0, "cuarto": 150.0, "cable": 100.0,
}
## En el cel (PerfilCelular) los radios se multiplican por esto.
@export var factor_celular: float = 0.55
## Tipos que proyectan sombra (los demás son chicos: no vale la pena).
@export var con_sombra: PackedStringArray = ["pretil", "cuarto"]
## Partir cada tipo en 4 sectores (cuadrantes alrededor de la cámara): el motor
## descarta los que quedan fuera de la vista (menos vértices) a cambio de hasta
## 4× draw calls de detalles.
@export var sectores: bool = false
## Se rearman las MultiMesh al moverse la cámara esto (m).
@export var paso_m: float = 20.0
## Los detalles de un cuadro se sueltan (memoria) cuando queda a más del radio
## mayor + esto de la cámara; se calculan otra vez si vuelve a acercarse.
@export var margen_soltar_m: float = 250.0
## Lado (m) de las celdas en que se agrupan los detalles para escoger los cercanos.
@export var celda_m: float = 50.0
## Cables: distancia máxima entre postes (m) y del poste a la fachada.
@export var cable_max_m: float = 48.0
@export var acometida_max_m: float = 16.0
## Pisos más altos que esto no llevan marcos/balcones/protecciones (torres: ahorro).
@export var pisos_max_ventanas: int = 5

## Estilo por colonia (nombre del DENUE/OSM en el intermedio, "zona"). Se compara
## en MAYÚSCULAS sin acentos y por PREFIJO; "NOMBRE|MUNICIPIO" exige el municipio.
@export var colonias_colonial: PackedStringArray = [
	"CENTRO", "ZONA CENTRO", "CENTRO HISTORICO", "ANALCO", "MEXICALTZINGO", "LAS NUEVE ESQUINAS",
	"SAN JUAN DE DIOS", "AMERICANA", "LAFAYETTE", "MODERNA", "ARTESANOS", "SANTA TERESITA",
	"EL RETIRO", "LA PERLA|GUADALAJARA", "SAN FELIPE DE JESUS", "SAN MIGUEL DE MEZQUITAN|GUADALAJARA",
]
@export var colonias_residencial: PackedStringArray = [
	"CHAPALITA", "PROVIDENCIA", "JARDINES DEL BOSQUE", "COLINAS DE SAN JAVIER", "COUNTRY CLUB",
	"VALLARTA NORTE", "VALLARTA PONIENTE", "VALLARTA SAN JORGE", "VALLARTA SAN LUCAS", "CIUDAD DEL SOL",
	"JARDINES DE LOS ARCOS", "LOMAS DEL VALLE", "PUERTA DE HIERRO", "JARDINES UNIVERSIDAD",
	"ARCOS VALLARTA", "LADRON DE GUEVARA", "MONRAZ", "SAN JAVIER", "PRADOS PROVIDENCIA",
	"LOMAS DE GUEVARA", "CHAPULTEPEC", "JARDINES DE GUADALUPE", "RINCONADA", "COLOMOS PROVIDENCIA",
	"JARDINES DEL COUNTRY", "LAS AGUILAS", "BOSQUES DE LA VICTORIA", "LOMA BONITA", "CIUDAD GRANJA",
	"ITALIA PROVIDENCIA", "SANTA RITA", "LOMAS DE PROVIDENCIA", "VALLE REAL", "ANDARES",
	"JARDINES DE SAN IGNACIO", "PRADOS TEPEYAC", "TEPEYAC CASINO", "CHAPALITA ORIENTE", "LA CALMA",
]
## Edificios de este número de pisos o más usan el estilo "edificio" (salvo en el Centro).
@export var pisos_edificio: int = 5
## Huellas de más de esto (m²) y de 2 pisos o menos: "bodega" (naves, fábricas).
@export var area_bodega_m2: float = 900.0

## Probabilidad (0..1) de cada rasgo por estilo. Rasgos: pretil, cornisa,
## entrepiso (impostas entre pisos), canal, alero, marco, balcon, proteccion,
## varilla (castillos sin terminar; solo sin pretil), tendedero, antena,
## parabolica, calentador, cuarto.
@export var estilos: Dictionary = {
	"colonial": {"pretil": 0.85, "cornisa": 0.9, "entrepiso": 0.35, "canal": 0.75, "alero": 0.0,
		"marco": 0.9, "balcon": 0.85, "proteccion": 0.12, "varilla": 0.0, "tendedero": 0.15,
		"antena": 0.3, "parabolica": 0.12, "calentador": 0.05, "cuarto": 0.06},
	"popular": {"pretil": 0.5, "cornisa": 0.04, "entrepiso": 0.05, "canal": 0.0, "alero": 0.06,
		"marco": 0.12, "balcon": 0.25, "proteccion": 0.7, "varilla": 0.45, "tendedero": 0.55,
		"antena": 0.45, "parabolica": 0.35, "calentador": 0.15, "cuarto": 0.28},
	"residencial": {"pretil": 0.75, "cornisa": 0.2, "entrepiso": 0.1, "canal": 0.0, "alero": 0.5,
		"marco": 0.45, "balcon": 0.2, "proteccion": 0.3, "varilla": 0.0, "tendedero": 0.18,
		"antena": 0.12, "parabolica": 0.2, "calentador": 0.55, "cuarto": 0.08},
	"edificio": {"pretil": 0.95, "cornisa": 0.15, "entrepiso": 0.2, "canal": 0.0, "alero": 0.0,
		"marco": 0.15, "balcon": 0.2, "proteccion": 0.2, "varilla": 0.05, "tendedero": 0.35,
		"antena": 0.5, "parabolica": 0.3, "calentador": 0.3, "cuarto": 0.3},
	"bodega": {"pretil": 0.6, "cornisa": 0.0, "entrepiso": 0.0, "canal": 0.0, "alero": 0.0,
		"marco": 0.0, "balcon": 0.0, "proteccion": 0.2, "varilla": 0.05, "tendedero": 0.0,
		"antena": 0.15, "parabolica": 0.05, "calentador": 0.0, "cuarto": 0.05},
}
## Alto del pretil (m) por estilo: [mínimo, máximo].
@export var alto_pretil: Dictionary = {
	"colonial": [0.7, 1.1], "popular": [0.3, 0.9], "residencial": [0.4, 0.8],
	"edificio": [0.9, 1.2], "bodega": [0.4, 0.8],
}
@export var grueso_pretil_m: float = 0.16

## Ventanas pintadas en el atlas (casillas «ventana» y «ventana_colonial" de
## mapa/generar_texturas.py): x = fracción de la bahía (centrada), y = metros
## sobre el piso del nivel [abajo, arriba]. Si cambia el atlas, cambiar aquí.
@export var ventana_x: Vector2 = Vector2(0.25, 0.75)
@export var ventana_y: Vector2 = Vector2(0.85, 2.63)
@export var colonial_x: Vector2 = Vector2(0.328, 0.672)
@export var colonial_y: Vector2 = Vector2(0.47, 2.91)

## Colores (se multiplican por la textura del material).
@export var color_cantera: Color = Color(0.86, 0.74, 0.66)      # cantera rosa de GDL
@export var color_cantera_gris: Color = Color(0.78, 0.76, 0.72)
@export var color_marco_residencial: Color = Color(0.93, 0.92, 0.88)
