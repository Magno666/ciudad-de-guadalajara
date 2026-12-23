extends RefCounted
## Letrero «GUADALAJARA GUADALAJARA» de la Plaza de la Reforma (Jardín de San
## José, frente al Templo de San José de Gracia; Av. Alcalde entre San Felipe y
## Reforma). Es la marca de ciudad del Ayuntamiento (2016; la misma de las letras
## de la Plaza de la Liberación): letras blancas de bulto sobre un bloque rosa
## mexicano escalonado (fila de arriba más corta), sobre una base de concreto
## gris. OSM node 14049799401 (historic=monument, name=«Guadalajara,
## Guadalajara»). Foto de Commons «Santuario San José de Gracia (Guadalajara,
## Jalisco)» (2025-08-30, solo referencia): el letrero se lee desde el sur con el
## templo detrás, y a su lado oriente la fuente de cantera de la plaza (OSM node
## 11627587418; plaza de Julio de la Peña, 1950: infojalisco, momogdl): pila de
## una taza gallonada en un vaso redondo. Medidas y color: estimados de la foto
## (no hay medidas publicadas). Las letras usan los trazos de letras_guadalajara.gd.

const ROSA := Color(0.9, 0.3, 0.55)
const BLANCO := Color(0.97, 0.96, 0.95)
const BASE_COL := Color(0.45, 0.45, 0.46)
const CANTERA := Color(0.78, 0.66, 0.52)
const TEXTO := "GUADALAJARA"
const BASE := 0.45
const FONDO := 0.55  # fondo del bloque rosa
const FILAS := [  # [alto de letra, y de la línea base, alto del bloque]
	[0.62, 1.595, 0.95],  # se apila justo sobre el de abajo (sin caras encimadas)
	[0.74, BASE + 0.12, 0.98],
]
const MARGEN := 0.25
const ESPACIO := 0.06
const RELIEVE := 0.07  # letras que salen del bloque
## fuente: centro (local) y medidas
const FUENTE_C := Vector3(6.0, 0, 10.5)
const FUENTE_R := 3.0
const PILA := {"tazas": 1, "alto": 2.2, "r": 1.4, "color": CANTERA}

var _letras: Script = load("res://scripts/monumentos/modelos/letras_guadalajara.gd")


func construir(k: KitMonumento) -> void:
	var l: Object = _letras.new()
	var ancho_max := 0.0
	for i in FILAS.size():
		var f: Array = FILAS[i]
		var s: float = f[0] / 14.0
		var total := 0.0
		for ch in TEXTO:
			total += l._ancho(ch) * s + ESPACIO
		total -= ESPACIO
		var w := total + MARGEN * 2.0
		ancho_max = maxf(ancho_max, w)
		var y0: float = f[1] - (f[2] - f[0]) * 0.5
		k.caja(Vector3(0, y0 + f[2] * 0.5, 0), Vector3(w, f[2], FONDO), "liso", ROSA, 2.0)
		var x := -total * 0.5
		for ch in TEXTO:
			var plano := Transform3D(Basis.from_scale(Vector3(s, s, 1.0)), Vector3(x, f[1], FONDO * 0.5 - 0.01))
			for pol: PackedVector2Array in l._trazos(ch, k.lejos):
				k.extruir(pol, plano, RELIEVE, "liso", BLANCO, 2.0)
			x += l._ancho(ch) * s + ESPACIO
	# base de concreto (entra al piso: el relieve no es plano)
	k.caja(Vector3(0, BASE * 0.5 - 0.3, 0), Vector3(ancho_max + 0.3, BASE + 0.6, FONDO + 0.5), "concreto", BASE_COL, 2.0)
	k.col_caja(Vector3(0, 1.2, 0), Vector3(ancho_max + 0.3, 2.4, FONDO + 0.5))
	# fuente de la plaza
	Fuente.vaso_redondo(k, FUENTE_C, FUENTE_R, 0.6, 0.4, CANTERA, k.lados(28))
	Fuente.pila(k, FUENTE_C, PILA)
