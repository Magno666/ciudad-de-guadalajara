class_name AtlasMonumentos
extends RefCounted
## Atlas de texturas de los monumentos, generado POR CÓDIGO (propio, sin fotos):
## recursos/texturas/atlas_monumentos.png, 4×7 casillas de 256 px con 16 px de
## relleno repetido por lado (para el mipmapping del shader de la ciudad).
## Orden = KitMonumento.CASILLAS. Alfa = máscara de tinte (1 = se pinta con el
## color del vértice: piedra, aplanado, metal; 0 = color propio: azulejo, vidrio).
## Lo llama scripts/herramientas/hornear_monumentos.gd -- --atlas.

const T := 256
const P := 16
const C := T - 2 * P

static var _ruido: Image
static var _ruido_fino: Image


static func generar() -> Image:
	var img := Image.create(T * KitMonumento.COLUMNAS, T * KitMonumento.FILAS, false, Image.FORMAT_RGBA8)
	var n := FastNoiseLite.new()
	n.seed = 7
	n.frequency = 0.02
	n.fractal_octaves = 4
	_ruido = n.get_seamless_image(C, C, false, false, 0.1, true)
	var nf := FastNoiseLite.new()
	nf.seed = 11
	nf.frequency = 0.15
	_ruido_fino = nf.get_seamless_image(C, C, false, false, 0.1, true)
	var funcs := {
		"sillar": _sillar, "liso": _liso, "azulejo_amarillo": _azulejo_amarillo, "azulejo_azul": _talavera,
		"bronce": _bronce, "vidrio": _vidrio, "teja": _teja, "ventana_arco": _ventana,
		"puerta": _puerta, "concreto": _concreto, "agua": _agua, "piso": _piso,
		"pasto": _pasto, "metal": _metal, "cupula": _cupula, "arcada": _arcada,
		"roseton": _roseton, "reloj": _reloj, "ojival": _ojival, "mosaico": _mosaico}
	for i in KitMonumento.CASILLAS.size():
		var nombre: String = KitMonumento.CASILLAS[i]
		var contenido := _textura_propia(nombre)
		if contenido == null:
			var f: Callable = funcs[nombre]
			contenido = Image.create(C, C, false, Image.FORMAT_RGBA8)
			for y in C:
				for x in C:
					contenido.set_pixel(x, y, f.call(float(x) / C, float(y) / C, x, y))
		var ox := (i % KitMonumento.COLUMNAS) * T
		var oy := (i / KitMonumento.COLUMNAS) * T
		for y in T:
			for x in T:
				img.set_pixel(ox + x, oy + y, contenido.get_pixel(posmod(x - P, C), posmod(y - P, C)))
	return img


## trae orilla oscura y se nota la junta al repetirlo: se queda el procedural); el bronce
## como detalle gris (alfa 1: el tinte de cada pieza sigue mandando).
const PROPIAS := {
	"roseton": ["res://recursos/texturas/monumentos/roseton_gotico.png", false],
	"reloj": ["res://recursos/texturas/monumentos/reloj_torre.png", false],
	"bronce": ["res://recursos/texturas/monumentos/bronce_patina.png", true],
	"cantera_rosa": ["res://recursos/texturas/monumentos/cantera_rosa_muro.png", false],
	"cantera_gris": ["res://recursos/texturas/monumentos/cantera_gris_muro.png", false],
	"madera": ["res://recursos/texturas/monumentos/madera_portada.png", false],
	"concreto_aparente": ["res://recursos/texturas/monumentos/concreto_aparente.png", false],
	"cantera_rosa_piso": ["res://recursos/texturas/monumentos/cantera_rosa_piso.png", false],
	"cantera_gris_piso": ["res://recursos/texturas/monumentos/cantera_gris_piso.png", false],
	"bronce_patina": ["res://recursos/texturas/monumentos/bronce_patina.png", false],
	"azulejo_aa": ["res://recursos/texturas/monumentos/azulejo_amarillo_azul.png", false],
}


static func _textura_propia(nombre: String) -> Image:
	if not PROPIAS.has(nombre):
		return null
	var ruta: String = PROPIAS[nombre][0]
	var img := Image.load_from_file(ProjectSettings.globalize_path(ruta))
	if img == null or img.is_empty():
		return null
	img.convert(Image.FORMAT_RGBA8)
	img.resize(C, C, Image.INTERPOLATE_LANCZOS)
	if PROPIAS[nombre][1]:
		# solo el detalle: luminancia normalizada alrededor de 0.8, con tinte
		var suma := 0.0
		for y in C:
			for x in C:
				suma += img.get_pixel(x, y).get_luminance()
		var media := maxf(suma / float(C * C), 0.01)
		for y in C:
			for x in C:
				var l := clampf(0.8 * img.get_pixel(x, y).get_luminance() / media, 0.0, 1.0)
				img.set_pixel(x, y, Color(l, l, l, 1.0))
	else:
		for y in C:
			for x in C:
				var c := img.get_pixel(x, y)
				img.set_pixel(x, y, Color(c.r, c.g, c.b, 0.0))
	return img


static func _r(x: int, y: int) -> float:
	return _ruido.get_pixel(x, y).r


static func _rf(x: int, y: int) -> float:
	return _ruido_fino.get_pixel(x, y).r


static func _gris(v: float, a := 1.0) -> Color:
	return Color(v, v, v, a)


static func _hash(a: int, b: int) -> float:
	return float(absi(hash(Vector2i(a, b))) % 1000) / 1000.0


## Sillares de cantera: 4 hiladas, 2 bloques por hilada, juntas oscuras.
static func _sillar(u: float, v: float, x: int, y: int) -> Color:
	var fila := int(v * 4.0)
	var uu := u * 2.0 + (0.5 if fila % 2 == 1 else 0.0)
	var col := int(floor(uu)) % 2
	var fu := fposmod(uu, 1.0)
	var fv := fposmod(v * 4.0, 1.0)
	var junta := fu < 0.018 or fu > 0.982 or fv < 0.035 or fv > 0.965
	var tono := 0.86 + 0.1 * _hash(fila, col) + 0.12 * (_r(x, y) - 0.5) + 0.05 * (_rf(x, y) - 0.5)
	return _gris(tono * (0.68 if junta else 1.0))


static func _liso(_u: float, _v: float, x: int, y: int) -> Color:
	return _gris(0.93 + 0.08 * (_r(x, y) - 0.5) + 0.03 * (_rf(x, y) - 0.5))


## Azulejo amarillo en rombos (agujas de la Catedral): amarillo, filetes
## blancos y uno que otro azul.
static func _azulejo_amarillo(u: float, v: float, x: int, y: int) -> Color:
	var a := (u + v) * 6.0
	var b := (u - v) * 6.0
	var fa := fposmod(a, 1.0)
	var fb := fposmod(b, 1.0)
	var junta := fa < 0.07 or fa > 0.93 or fb < 0.07 or fb > 0.93
	if junta:
		return Color(0.93, 0.92, 0.85, 0)
	var ia := int(floor(a))
	var ib := int(floor(b))
	var brillo := 0.92 + 0.12 * (1.0 - absf(fa - 0.5) * 2.0) * (1.0 - absf(fb - 0.5) * 2.0) + 0.04 * (_rf(x, y) - 0.5)
	if posmod(ia + ib * 3, 7) == 0:
		return Color(0.12, 0.3, 0.65, 0) * brillo
	return Color(0.97, 0.76, 0.1, 0) * brillo


## Talavera: fondo blanco con flor azul en cada azulejo (4×4).
static func _talavera(u: float, v: float, _x: int, _y: int) -> Color:
	var fu := fposmod(u * 4.0, 1.0) - 0.5
	var fv := fposmod(v * 4.0, 1.0) - 0.5
	if absf(fu) > 0.47 or absf(fv) > 0.47:
		return Color(0.85, 0.85, 0.82, 0)
	var r := Vector2(fu, fv).length()
	var ang := atan2(fv, fu)
	var petalo := 0.22 + 0.1 * cos(ang * 4.0)
	if r < 0.08:
		return Color(0.95, 0.75, 0.15, 0)
	if r < petalo or (absf(absf(fu) - absf(fv)) < 0.03 and r > 0.3):
		return Color(0.1, 0.22, 0.6, 0)
	return Color(0.96, 0.95, 0.9, 0)


static func _bronce(_u: float, v: float, x: int, y: int) -> Color:
	return _gris(0.8 + 0.35 * (_r(x, y) - 0.5) + 0.15 * (_rf(x, y * 3 % C) - 0.5) + 0.05 * sin(v * 40.0))


static func _vidrio(u: float, v: float, x: int, y: int) -> Color:
	var fu := fposmod(u * 2.0, 1.0)
	var fv := fposmod(v * 2.0, 1.0)
	if fu < 0.05 or fu > 0.95 or fv < 0.05 or fv > 0.95:
		return Color(0.25, 0.25, 0.27, 0)
	var g := 0.18 + 0.15 * (1.0 - v) + 0.05 * _r(x, y)
	return Color(g * 0.7, g * 0.85, g * 1.1, 0)


static func _teja(u: float, v: float, x: int, y: int) -> Color:
	var fila := int(v * 6.0)
	var fu := fposmod(u * 8.0 + (0.5 if fila % 2 else 0.0), 1.0)
	var fv := fposmod(v * 6.0, 1.0)
	var curva := sin(fu * PI)
	var sombra := 0.65 + 0.35 * curva * (1.0 - fv * 0.5)
	var t := 0.9 + 0.15 * (_r(x, y) - 0.5) + 0.1 * _hash(fila, int(u * 8.0))
	return Color(0.72 * t * sombra, 0.33 * t * sombra, 0.2 * t * sombra, 0)


## Ventana de arco de medio punto con marco de cantera (una por casilla).
static func _ventana(u: float, v: float, x: int, y: int) -> Color:
	return _vano(u, v, x, y, false)


static func _puerta(u: float, v: float, x: int, y: int) -> Color:
	return _vano(u, v, x, y, true)


static func _vano(u: float, v: float, x: int, y: int, puerta: bool) -> Color:
	var x0 := 0.2
	var x1 := 0.8
	var r := (x1 - x0) * 0.5
	var arranque := 0.12 + r
	var abajo := 1.0 if puerta else 0.9
	var dentro := u > x0 and u < x1 and v < abajo and (v > arranque or Vector2(u - 0.5, v - arranque).length() < r)
	var marco_r := r + 0.07
	var en_marco := u > x0 - 0.07 and u < x1 + 0.07 and v < abajo + (0.0 if puerta else 0.05) and (v > arranque or Vector2(u - 0.5, v - arranque).length() < marco_r)
	if dentro:
		if puerta:
			var tabla := fposmod(u * 10.0, 1.0) < 0.1
			var w := 0.3 + 0.08 * _rf(x, y) - (0.08 if tabla else 0.0)
			return Color(w * 1.1, w * 0.68, w * 0.4, 0)
		var mainel := absf(u - 0.5) < 0.012 or absf(v - (arranque + 0.25)) < 0.012
		if mainel:
			return Color(0.2, 0.2, 0.2, 0)
		var g := 0.12 + 0.12 * (1.0 - v) + 0.04 * _r(x, y)
		return Color(g * 0.8, g * 0.9, g * 1.15, 0)
	var base := 0.9 + 0.08 * (_r(x, y) - 0.5)
	if en_marco:
		return _gris(base * 1.06)
	return _gris(base)


static func _concreto(u: float, v: float, x: int, y: int) -> Color:
	var junta := fposmod(u * 2.0, 1.0) < 0.01 or fposmod(v * 3.0, 1.0) < 0.012
	return _gris((0.86 + 0.12 * (_r(x, y) - 0.5) + 0.06 * (_rf(x, y) - 0.5)) * (0.85 if junta else 1.0))


static func _agua(u: float, v: float, x: int, y: int) -> Color:
	var o := 0.5 + 0.5 * sin((u * 9.0 + _r(x, y) * 3.0) * TAU * 0.5) * cos((v * 7.0 + _rf(x, y)) * TAU * 0.5)
	return Color(0.18 + 0.12 * o, 0.42 + 0.15 * o, 0.55 + 0.12 * o, 0)


static func _piso(u: float, v: float, x: int, y: int) -> Color:
	var fu := fposmod(u * 4.0, 1.0)
	var fv := fposmod(v * 4.0, 1.0)
	var junta := fu < 0.025 or fv < 0.025
	var t := 0.86 + 0.1 * _hash(int(u * 4.0), int(v * 4.0)) + 0.08 * (_rf(x, y) - 0.5)
	return _gris(t * (0.75 if junta else 1.0))


static func _pasto(_u: float, _v: float, x: int, y: int) -> Color:
	var g := 0.8 + 0.3 * (_r(x, y) - 0.5) + 0.25 * (_rf(x, y) - 0.5)
	return Color(0.28 * g, 0.48 * g, 0.18 * g, 0)


static func _metal(_u: float, v: float, x: int, y: int) -> Color:
	return _gris(0.95 + 0.04 * (_r(x, y) - 0.5) - 0.03 * absf(sin(v * 30.0)) * _rf(x, y))


## Cúpula de azulejo: gajos amarillos y azules en escamas.
static func _cupula(u: float, v: float, x: int, y: int) -> Color:
	var gajo := int(floor(u * 4.0))
	var fv := fposmod(v * 8.0 + (0.5 if int(u * 16.0) % 2 else 0.0), 1.0)
	var fu := fposmod(u * 16.0, 1.0)
	var escama := Vector2(fu - 0.5, fv).length() < 0.62
	var brillo := (0.9 if escama else 0.75) + 0.06 * (_rf(x, y) - 0.5)
	var filete := fposmod(u * 4.0, 1.0) < 0.06
	if filete:
		return Color(0.93, 0.9, 0.82, 0)
	if gajo % 2 == 0:
		return Color(0.97, 0.75, 0.12, 0) * brillo
	return Color(0.14, 0.3, 0.62, 0) * brillo


## Arcada: dos arcos oscuros (portal de un patio) en muro de piedra.
static func _arcada(u: float, v: float, x: int, y: int) -> Color:
	var fu := fposmod(u * 2.0, 1.0)
	var r := 0.33
	var arranque := 0.35 + r
	var dentro := absf(fu - 0.5) < r and v > 0.35 and (v > arranque or Vector2(fu - 0.5, v - arranque).length() < r)
	if dentro:
		var g := 0.16 + 0.1 * v + 0.03 * _r(x, y)
		return Color(g, g * 0.95, g * 0.9, 0)
	var base := 0.9 + 0.08 * (_r(x, y) - 0.5)
	var moldura := absf(Vector2(fu - 0.5, v - arranque).length() - r - 0.03) < 0.025 and v < arranque
	return _gris(base * (1.08 if moldura else 1.0))


## Rosetón gótico (Expiatorio, templos): vitral redondo con tracería radial
## de piedra, centro dorado y pétalos rojos/azules; esquinas de cantera.
static func _roseton(u: float, v: float, x: int, y: int) -> Color:
	var d := Vector2(u - 0.5, v - 0.5)
	var r := d.length() * 2.0
	var base := 0.9 + 0.08 * (_r(x, y) - 0.5)
	if r > 0.98:
		return _gris(base)
	if r > 0.9:
		return _gris(base * 1.08)  # moldura
	var ang := atan2(d.y, d.x)
	var rayo := absf(fposmod(ang / TAU * 12.0, 1.0) - 0.5) > 0.44
	var anillo := absf(r - 0.42) < 0.025 or absf(r - 0.16) < 0.025
	if (rayo and r > 0.16) or anillo:
		return _gris(base * 0.95)
	var luz := 0.8 + 0.25 * _rf(x, y)
	if r < 0.16:
		return Color(0.95, 0.72, 0.2, 0) * luz
	var gajo := int(floor(fposmod(ang / TAU * 12.0, 12.0)))
	if r < 0.42:
		return (Color(0.62, 0.12, 0.14, 0) if gajo % 2 == 0 else Color(0.14, 0.24, 0.6, 0)) * luz
	return (Color(0.16, 0.3, 0.62, 0) if gajo % 2 == 0 else Color(0.5, 0.18, 0.4, 0)) * luz


## Carátula de reloj: blanca con números romanos sugeridos (12 marcas),
## manecillas negras y aro de bronce dorado; esquinas de cantera.
static func _reloj(u: float, v: float, x: int, y: int) -> Color:
	var d := Vector2(u - 0.5, v - 0.5)
	var r := d.length() * 2.0
	if r > 0.96:
		return _gris(0.9 + 0.08 * (_r(x, y) - 0.5))
	if r > 0.86:
		return Color(0.78, 0.62, 0.28, 0)
	var ang := atan2(d.y, d.x)
	var marca := r > 0.66 and r < 0.8 and absf(fposmod(ang / TAU * 12.0 + 0.5, 1.0) - 0.5) < 0.06
	# manecillas a las 12:10 (horaria) y en el 2 (minutero)
	var horaria := _segmento(d, Vector2(0.0, -0.26)) < 0.022
	var minutero := _segmento(d, Vector2(0.34, -0.2)) < 0.014
	if marca or horaria or minutero:
		return Color(0.08, 0.08, 0.1, 0)
	return Color(0.95, 0.94, 0.88, 0)


static func _segmento(p: Vector2, b: Vector2) -> float:
	var t := clampf(p.dot(b) / b.length_squared(), 0.0, 1.0)
	return p.distance_to(b * t)


## Ventana ojival gótica (arco apuntado) con vitral de colores y parteluz:
## una por casilla, marco de cantera (tinte).
static func _ojival(u: float, v: float, x: int, y: int) -> Color:
	var x0 := 0.25
	var x1 := 0.75
	var w := x1 - x0
	var arranque := 0.42
	var dentro := u > x0 and u < x1 and v < 0.94
	if dentro and v < arranque:
		# arco apuntado: dos arcos de radio w centrados en los lados opuestos
		dentro = Vector2(u - x0, v - arranque).length() < w and Vector2(u - x1, v - arranque).length() < w and v > arranque - w * 0.866
	var base := 0.9 + 0.08 * (_r(x, y) - 0.5)
	if not dentro:
		var marco := u > x0 - 0.05 and u < x1 + 0.05 and v < 0.97 and v > arranque - w * 0.866 - 0.05
		return _gris(base * (1.07 if marco else 1.0))
	if absf(u - 0.5) < 0.012 or absf(v - 0.62) < 0.01 or absf(v - 0.8) < 0.01:
		return Color(0.15, 0.15, 0.16, 0)
	var luz := 0.75 + 0.3 * _rf(x, y)
	var k := posmod(int(u * 10.0) + int(v * 14.0) * 3, 5)
	var tonos := [Color(0.2, 0.3, 0.62), Color(0.55, 0.14, 0.16), Color(0.85, 0.65, 0.2), Color(0.18, 0.45, 0.35), Color(0.3, 0.22, 0.5)]
	var c: Color = tonos[k] * luz
	c.a = 0
	return c


## Mosaico dorado (tímpanos, fondos de nichos): teselas doradas con brillo
## irregular y una cruz/cordero sugerido al centro en blanco.
static func _mosaico(u: float, v: float, x: int, y: int) -> Color:
	var fu := fposmod(u * 32.0, 1.0)
	var fv := fposmod(v * 32.0, 1.0)
	if fu < 0.08 or fv < 0.08:
		return Color(0.35, 0.28, 0.12, 0)
	var t := 0.8 + 0.35 * _hash(int(u * 32.0), int(v * 32.0)) + 0.08 * (_rf(x, y) - 0.5)
	var centro := Vector2(u - 0.5, v - 0.55)
	if (absf(centro.x) < 0.04 and absf(centro.y) < 0.28) or (absf(centro.y + 0.1) < 0.04 and absf(centro.x) < 0.16):
		return Color(0.95, 0.94, 0.9, 0) * t
	return Color(0.86, 0.66, 0.22, 0) * t
