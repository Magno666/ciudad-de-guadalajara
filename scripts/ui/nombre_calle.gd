extends CanvasLayer
## Letrero con el nombre de la calle donde va el jugador:
## aparece al cambiar de calle y se desvanece. Lee el campo "n" de "calles" en
## mapa/intermedio/c_I_J.json (si el importador no lo trae, no muestra nada).
## Si el cuadro trae las capas de mapa/fuentes/ (ver mapa/fuentes/LEEME.md), agrega
## el número aproximado ("num" del tramo) y una segunda línea con la colonia, el CP
## y el municipio ("zona" del cuadro, rejilla de 50 m).
## Cerca de una esquina (otra calle con nombre que cruza a la tuya a menos de
## `radio_cruce_m`) el renglón dice «Av. Juárez esq. Av. Alcalde»: se calcula con
## los mismos tramos, en la misma consulta de cada `cada_s` (no cada cuadro).

@export var ciudad: Ciudad
@export var jugador: Node3D
@export var cada_s := 0.5            ## cada cuánto se busca la calle
@export var distancia_max_m := 25.0  ## más lejos de esto no cuenta como "en la calle"
@export var visible_s := 3.5         ## segundos que se ve el letrero
@export var desvanecer_s := 1.0
@export var olvidar_s := 3.0           ## sin calle con nombre cerca este tiempo: se quita el letrero
@export var siempre_visible := true  ## true: se queda fijo (más chico) mientras haya nombre
@export var opacidad_fija := 0.85    ## opacidad del letrero fijo después del destello
@export var tamano_letra := 0.045    ## fracción del alto de la ventana
@export var tamano_zona := 0.6       ## letra de la línea de colonia/CP, relativa a la del nombre
@export var mostrar_numero := true
@export var mostrar_zona := true
@export var mostrar_monumento := true  ## línea extra con el monumento cercano (nodo Monumentos)
@export var mostrar_cruce := true      ## «… esq. …» cerca de una esquina
@export var radio_cruce_m := 25.0      ## la esquina tiene que estar a menos de esto del jugador
@export var tolerancia_cruce_m := 2.0  ## tramos que casi se tocan (nodos compartidos) cuentan como cruce
@export var angulo_min_cruce := 25.0   ## grados: más paralelo que esto es continuación, no cruce
## Abreviaturas para que «… esq. …» quepa en un renglón.
@export var abreviaturas := {"Avenida ": "Av. ", "Calzada ": "Calz. ", "Boulevard ": "Blvd. ", "Bulevar ": "Blvd. ",
	"Privada ": "Priv. ", "Prolongación ": "Prol. ", "Periférico ": "Perif. "}

const RUTA := "res://mapa/intermedio/c_%d_%d.json"

var _letrero: Label
var _cache := {}                     ## Vector2i -> {"tramos": [[x0,z0,x1,z1,nombre,num]], "zona": {}}
var _zona: Label
var _monumento: Label                 ## "Catedral de Guadalajara" arriba del nombre de la calle
var _monumentos: Node                 ## nodo Monumentos (grupo "monumentos"), si hay
var _actual := ""
var _t := 0.0
var _mostrado := 0.0
var _sin_nombre := 0.0
## Calle que cruza cerca (o "") y el punto de la esquina (coordenadas reales).
var cruce := ""
var punto_cruce := Vector2.INF


func _ready() -> void:
	layer = 5
	_letrero = Label.new()
	_letrero.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_letrero.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_letrero.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_letrero.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_letrero.add_theme_color_override("font_color", Color(0.95, 0.85, 0.45))
	_letrero.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.05))
	_letrero.add_theme_constant_override("outline_size", 8)
	_letrero.modulate.a = 0.0
	add_child(_letrero)
	_zona = Label.new()
	_zona.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_zona.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_zona.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_zona.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_zona.add_theme_color_override("font_color", Color(0.92, 0.9, 0.82))
	_zona.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.05))
	_zona.add_theme_constant_override("outline_size", 6)
	_zona.modulate.a = 0.0
	add_child(_zona)
	_monumento = Label.new()
	_monumento.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_monumento.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_monumento.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_monumento.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_monumento.add_theme_color_override("font_color", Color(1.0, 0.95, 0.75))
	_monumento.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.05))
	_monumento.add_theme_constant_override("outline_size", 7)
	_monumento.modulate.a = 0.0
	add_child(_monumento)
	get_viewport().size_changed.connect(_ajustar)
	_ajustar()


func _ajustar() -> void:
	var alto := get_viewport().get_visible_rect().size.y
	_letrero.add_theme_font_size_override("font_size", maxi(16, int(alto * tamano_letra)))
	_letrero.offset_right = -alto * 0.04
	_letrero.offset_bottom = -alto * 0.08
	_zona.add_theme_font_size_override("font_size", maxi(12, int(alto * tamano_letra * tamano_zona)))
	_zona.offset_right = -alto * 0.04
	_zona.offset_bottom = -alto * 0.08
	_letrero.offset_bottom -= alto * tamano_letra * tamano_zona * 1.5  # el nombre, arriba de la colonia
	_monumento.add_theme_font_size_override("font_size", maxi(13, int(alto * tamano_letra * 0.75)))
	_monumento.offset_right = -alto * 0.04
	_monumento.offset_bottom = _letrero.offset_bottom - alto * tamano_letra * 1.35  # arriba de la calle


func _process(delta: float) -> void:
	_mostrado += delta
	var a := 1.0
	if _mostrado > visible_s:
		a = clampf(1.0 - (_mostrado - visible_s) / desvanecer_s, 0.0, 1.0)
		if siempre_visible:
			a = maxf(a, opacidad_fija)
	_letrero.modulate.a = a if not _actual.is_empty() else 0.0
	_zona.modulate.a = a if not _zona.text.is_empty() else 0.0
	_monumento.modulate.a = maxf(a, opacidad_fija) if not _monumento.text.is_empty() else 0.0
	_t += delta
	if _t < cada_s or ciudad == null or jugador == null:
		return
	_t = 0.0
	var foco: Node3D = jugador
	var carro = jugador.get("carro")
	if carro:
		foco = carro
	var real := ciudad.a_real(foco.global_position)
	var zona := _zona_en(real) if mostrar_zona else ""
	if zona != _zona.text:
		_zona.text = zona
	# losa caminable con calle abajo (Plaza Tapatía sobre la Calzada Independencia):
	# arriba el letrero dice la plaza; abajo, la calle y sin el monumento de arriba
	var losa := _losa_en(real)
	var mon := _monumento_en(real) if mostrar_monumento and not (not losa.is_empty() and not losa["arriba"]) else ""
	if mon != _monumento.text:
		_monumento.text = mon
		if not mon.is_empty():
			_mostrado = 0.0  # destello al llegar al monumento
	var calle := {"nombre": losa["nombre"]} if not losa.is_empty() and losa["arriba"] else _calle_en(real)
	var nombre: String = calle.get("nombre", "")
	if nombre.is_empty():
		_sin_nombre += cada_s
		if _sin_nombre >= olvidar_s:
			_actual = ""  # ya no estás en esa calle (antes se quedaba el último nombre)
		return
	_sin_nombre = 0.0
	if nombre != _actual:
		_actual = nombre
		_mostrado = 0.0
	cruce = calle.get("cruce", "")
	punto_cruce = calle.get("punto_cruce", Vector2.INF)
	var texto := nombre
	if not cruce.is_empty():
		texto = "%s esq. %s" % [_abreviar(nombre), _abreviar(cruce)]
	elif mostrar_numero and calle.has("num"):
		texto += "  ~%d" % calle["num"]
	_letrero.text = texto


## Texto del letrero de la calle (para pruebas).
func texto_calle() -> String:
	return _letrero.text if not _actual.is_empty() else ""


func _abreviar(n: String) -> String:
	for largo: String in abreviaturas:
		if n.begins_with(largo):
			return abreviaturas[largo] + n.substr(largo.length())
	return n


func _calle_en(p: Vector3) -> Dictionary:
	var tam := ciudad.tamano_cuadro()
	var c := Vector2i(floori(p.x / tam), floori(p.z / tam))
	var mejor: Array = []
	var mejor_q := Vector2.ZERO
	var dmin := distancia_max_m
	var punto := Vector2(p.x, p.z)
	var cerca: Array = []   # tramos a menos de radio_cruce_m (candidatos a esquina)
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			for s in _datos(c + Vector2i(dx, dz))["tramos"]:
				var q := Geometry2D.get_closest_point_to_segment(punto, Vector2(s[0], s[1]), Vector2(s[2], s[3]))
				var d := q.distance_to(punto)
				if d < radio_cruce_m:
					cerca.append(s)
				if d < dmin:
					dmin = d
					mejor = s
					mejor_q = q
	if mejor.is_empty():
		return {}
	var r := {"nombre": mejor[4]}
	if mostrar_cruce:
		var esq := _cruce_en(punto, mejor[4], cerca)
		if not esq.is_empty():
			r["cruce"] = esq["nombre"]
			r["punto_cruce"] = esq["punto"]
	var num = mejor[5]
	if num is Array and num.size() >= 2:
		# número aproximado: se interpola entre el inicio y el fin del tramo
		var a := Vector2(mejor[0], mejor[1])
		var b := Vector2(mejor[2], mejor[3])
		var t := 0.0 if a.distance_to(b) < 0.01 else a.distance_to(mejor_q) / a.distance_to(b)
		var n := int(round(lerpf(float(num[0]), float(num[1]), t)))
		var pares := int(num[2]) if num.size() > 2 else 0
		if pares != 0:
			# de qué lado vas: izquierda = (-dz, dx) del tramo, como en el importador
			var dir := b - a
			var lado := signi(int(signf((punto - mejor_q).dot(Vector2(-dir.y, dir.x)))))
			if lado != 0 and ((n % 2 == 0) != (lado == pares)):
				n += 1
		if n > 0:
			r["num"] = n
	return r


## La esquina más cercana a `punto` (a menos de radio_cruce_m) entre un tramo
## de la calle `nombre` y uno de otra calle con nombre que la cruza:
## {"nombre", "punto"} o {}. `cerca` son los tramos cercanos (ya filtrados).
func _cruce_en(punto: Vector2, nombre: String, cerca: Array) -> Dictionary:
	var mios: Array = []
	var otros: Array = []
	for s in cerca:
		(mios if s[4] == nombre else otros).append(s)
	var mejor := {}
	var dmin := radio_cruce_m
	var sen_min := sin(deg_to_rad(angulo_min_cruce))
	for a in mios:
		var a0 := Vector2(a[0], a[1])
		var a1 := Vector2(a[2], a[3])
		var da := (a1 - a0).normalized()
		for b in otros:
			var b0 := Vector2(b[0], b[1])
			var b1 := Vector2(b[2], b[3])
			if absf(da.cross((b1 - b0).normalized())) < sen_min:
				continue  # casi paralelas: es la continuación o una lateral
			var q = Geometry2D.segment_intersects_segment(a0, a1, b0, b1)
			if q == null:
				# se tocan en un nodo compartido (o casi): punta contra tramo
				var pq := Geometry2D.get_closest_points_between_segments(a0, a1, b0, b1)
				if pq[0].distance_to(pq[1]) > tolerancia_cruce_m:
					continue
				q = (pq[0] + pq[1]) * 0.5
			var d := (q as Vector2).distance_to(punto)
			if d < dmin:
				dmin = d
				mejor = {"nombre": b[4], "punto": q}
	return mejor


## Nombre del monumento cercano (Catedral de Guadalajara, La Minerva…) o "".
func _monumento_en(p: Vector3) -> String:
	if _monumentos == null or not is_instance_valid(_monumentos):
		_monumentos = get_tree().get_first_node_in_group("monumentos")
		if _monumentos == null:
			return ""
	return _monumentos.call("nombre_cerca", p)


## Losa caminable bajo/sobre la que vas ({"nombre", "arriba"} o {}): Monumentos.losa_en.
func _losa_en(p: Vector3) -> Dictionary:
	if _monumentos == null or not is_instance_valid(_monumentos):
		_monumentos = get_tree().get_first_node_in_group("monumentos")
	if _monumentos == null or not _monumentos.has_method("losa_en"):
		return {}
	return _monumentos.call("losa_en", p)


## "Col. Centro · CP 44100 · Guadalajara" según la rejilla de 50 m del cuadro.
func _zona_en(p: Vector3) -> String:
	var tam := ciudad.tamano_cuadro()
	var c := Vector2i(floori(p.x / tam), floori(p.z / tam))
	var z: Dictionary = _datos(c)["zona"]
	if z.is_empty():
		return ""
	var paso := float(z.get("paso", 50.0))
	var n := int(round(tam / paso))
	var i := clampi(floori((p.x - c.x * tam) / paso), 0, n - 1)
	var j := clampi(floori((p.z - c.y * tam) / paso), 0, n - 1)
	var celdas: Array = z.get("celdas", [])
	var k := int(celdas[j * n + i]) if j * n + i < celdas.size() else -1
	if k < 0:
		return ""
	var t: Array = z["nombres"][k]
	var partes: Array[String] = []
	if str(t[0]) != "":
		partes.append("Col. " + str(t[0]))
	if t.size() > 1 and str(t[1]) != "":
		partes.append("CP " + str(t[1]))
	if t.size() > 2 and str(t[2]) != "":
		partes.append(str(t[2]))
	return " · ".join(partes)


func _datos(k: Vector2i) -> Dictionary:
	if _cache.has(k):
		return _cache[k]
	var lista := []
	var zona := {}
	var ruta := FuenteMapa.ruta(RUTA % [k.x, k.y])
	if ruta.is_empty():
		return {"tramos": [], "zona": {}}  # web: se está bajando; no se guarda vacío
	if FileAccess.file_exists(ruta):
		var d = JSON.parse_string(FileAccess.get_file_as_string(ruta))
		if d is Dictionary:
			for c in d.get("calles", []):
				if c.has("n") and c.has("s") and str(c["n"]) != "":
					var s: Array = c["s"]
					for i in range(0, s.size() - 3, 2):
						lista.append([s[i], s[i + 1], s[i + 2], s[i + 3], str(c["n"]), c.get("num", null)])
			if d.get("zona") is Dictionary:
				zona = d["zona"]
	if _cache.size() > 30:
		_cache.clear()
	_cache[k] = {"tramos": lista, "zona": zona}
	return _cache[k]
