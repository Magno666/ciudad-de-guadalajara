extends RefCounted
## Rotonda de los Jaliscienses Ilustres (1952, arq. Vicente Mendiola), al norte
## de la Catedral. Huella OSM way 562057473 (Ø ~19 m); plaza OSM relation
## 15777069 (~76 × 66 m, entre Alcalde, Hidalgo, Liceo e Independencia).
## - 17 columnas ESTRIADAS de cantera, sin basa ni capitel (es.wikipedia), sobre
##   basamento de tres escalones; las une arriba un anillo de cantera con la
##   leyenda «JALISCO A SUS HIJOS ESCLARECIDOS»; al centro, el pebetero.
## - Alrededor, en la plaza, las estatuas de bronce de los ilustres sobre
##   pedestales de cantera, cada una con su placa (sistema de Placas: textos en
##   recursos/placas/placas.json). Quiénes y cómo se modelan:
##   mapa/monumentos/rotonda_estatuas.json (el ORDEN en la plaza es aproximado).
##   Las figuras las arma el generador Estatua (estatua.gd) en una pieza aparte
##   con su propio rango de visibilidad (solo de cerca).
## - Jardín en anillo con andadores en cruz, andador perimetral, bancas, faroles
##   y reja baja de herrería (disposición aproximada).
## Local: x = este, z = sur (la Catedral queda al sur, +z).

const C := KitMonumento.CANTERA
const GRIS := KitMonumento.CANTERA_GRIS
const PISO := Color(0.8, 0.76, 0.68)
const VERDE := Color(0.45, 0.6, 0.32)
const HIERRO := Color(0.12, 0.13, 0.12)
const N := 17
const R := 7.8               ## radio del círculo de columnas
const ALTO_COL := 15.0
const Y0 := 0.75             ## piso de la rotonda (arriba del basamento)
const R_ANILLO := 9.05       ## radio exterior (vértices) del anillo de 17 lados
const R_INT := 14.0          ## andador circular alrededor del basamento
## Orillas de los jardines (la plaza OSM llega a x -36..+38, z -31..+32; queda
## un andador perimetral de ~3 m para la banqueta de enfrente)
const JARDIN_O := -32.0
const JARDIN_E := 34.5
const JARDIN_N := -27.5
const JARDIN_S := 28.5
const ANDADOR := 5.0         ## ancho de los andadores en cruz
const ALTO_PED := 1.7
const ANCHO_PED := 1.15
const LISTA := "res://mapa/monumentos/rotonda_estatuas.json"
const LOD_ESTATUAS := 170.0


func construir(k: KitMonumento) -> void:
	_basamento(k)
	_columnas(k)
	_anillo(k)
	if k.lejos:
		return
	_pebetero(k)
	_plaza(k)
	for e: Dictionary in estatuas():
		Estatua.pedestal(k, e["pos"], e["giro"], {"alto": ALTO_PED, "ancho": ANCHO_PED})


## Las figuras de bronce, aparte (1 draw call más, visibles a < LOD_ESTATUAS m).
func piezas() -> Array:
	return [{"nombre": "Estatuas", "lod_m": LOD_ESTATUAS, "construir": func(k: KitMonumento) -> void:
		for e: Dictionary in estatuas():
			var d: Dictionary = e["datos"]
			var p := {"alto": 2.25}
			for clave in ["atuendo", "pose", "gesto", "pelo", "barba", "tocado", "capa", "robusto"]:
				if d.has(clave):
					p[clave] = d[clave]
			Estatua.figura(k, e["pos"] + Vector3(0, ALTO_PED, 0), e["giro"], p)
	}]


## Placas de este monumento (sistema de Placas): id -> {"pos", "normal"} locales.
func placas() -> Dictionary:
	var r := {}
	for e: Dictionary in estatuas():
		var b := Basis(Vector3.UP, deg_to_rad(e["giro"]))
		r[str(e["datos"]["id"])] = {"pos": e["pos"] + b * Vector3(0, ALTO_PED * 0.55, ANCHO_PED * 0.5 + 0.03),
			"normal": b * Vector3.BACK}
	# placa general en la estela del andador sur, frente a la Catedral
	r["rotonda"] = {"pos": Vector3(-ANDADOR * 0.5 - 1.1, 1.0, JARDIN_S - 0.5 + 0.28), "normal": Vector3.BACK}
	return r


## Pedestales en los cuatro flancos de la plaza (Alcalde = poniente, Hidalgo =
## sur, Liceo = oriente, Independencia = norte), en la orilla de los jardines,
## mirando hacia afuera (a la banqueta), como en la plaza real; dos en esquinas.
## El orden dentro de cada flanco es el de la lista (aproximado).
func estatuas() -> Array:
	var lista: Array = []
	if FileAccess.file_exists(LISTA):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(LISTA))
		if d is Dictionary:
			lista = d.get("estatuas", [])
	var por_flanco := {}
	for e: Dictionary in lista:
		var f := str(e.get("flanco", "norte"))
		if not por_flanco.has(f):
			por_flanco[f] = []
		por_flanco[f].append(e)
	var r: Array = []
	var x_o := JARDIN_E - 1.1   # línea de pedestales oriente (x)
	var x_p := JARDIN_O + 1.1
	var z_n := JARDIN_N + 1.1
	var z_s := JARDIN_S - 1.1
	# [flanco, inicio, fin, dirección de "afuera"]; el recorrido de cada flanco
	# va de una esquina a la otra saltando el andador del centro
	var flancos := [
		["poniente", Vector3(x_p, 0, z_n + 2.0), Vector3(x_p, 0, z_s - 2.0), Vector3.LEFT],
		["sur", Vector3(x_p + 2.0, 0, z_s), Vector3(x_o - 4.0, 0, z_s), Vector3.BACK],
		["oriente", Vector3(x_o, 0, z_s - 4.0), Vector3(x_o, 0, z_n + 4.0), Vector3.RIGHT],
		["norte", Vector3(x_o - 4.0, 0, z_n), Vector3(x_p + 2.0, 0, z_n), Vector3.FORWARD],
	]
	for f: Array in flancos:
		var es: Array = por_flanco.get(f[0], [])
		var ini: Vector3 = f[1]
		var fin: Vector3 = f[2]
		var afuera: Vector3 = f[3]
		var largo := ini.distance_to(fin)
		var eje := (fin - ini) / largo
		# posiciones a lo largo del flanco, fuera del andador central (|t - c| > ANDADOR/2 + 1.3)
		var util := largo - (ANDADOR + 2.6)
		for j in es.size():
			var t := util * (j + 0.5) / es.size()
			var pos := ini + eje * t
			var c := _centro_andador(ini, eje)
			if t > c - (ANDADOR * 0.5 + 1.3):
				pos += eje * (ANDADOR + 2.6)
			r.append({"pos": pos, "giro": rad_to_deg(atan2(afuera.x, afuera.z)), "datos": es[j]})
	# esquinas (diagonal hacia afuera)
	for f: Array in [["esquina_se", Vector3(x_o - 0.6, 0, z_s - 0.6), Vector3(1, 0, 1)],
			["esquina_ne", Vector3(x_o - 0.6, 0, z_n + 0.6), Vector3(1, 0, -1)],
			["esquina_so", Vector3(x_p + 0.6, 0, z_s - 0.6), Vector3(-1, 0, 1)],
			["esquina_no", Vector3(x_p + 0.6, 0, z_n + 0.6), Vector3(-1, 0, -1)]]:
		for e: Dictionary in por_flanco.get(f[0], []):
			r.append({"pos": f[1], "giro": rad_to_deg(atan2(f[2].x, f[2].z)), "datos": e})
	return r


## Distancia, a lo largo de un flanco que empieza en `ini` con dirección `eje`,
## hasta el cruce con el andador central (x = 0 o z = 0).
static func _centro_andador(ini: Vector3, eje: Vector3) -> float:
	if absf(eje.x) > 0.5:
		return -ini.x / eje.x
	return -ini.z / eje.z


func _basamento(k: KitMonumento) -> void:
	# tres escalones de 25 cm
	k.torno([Vector2(10.3, -0.8), Vector2(10.3, 0.25), Vector2(9.75, 0.25), Vector2(9.75, 0.5), Vector2(9.2, 0.5),
		Vector2(9.2, Y0), Vector2(0.0, Y0)], k.lados(48), "piso", GRIS, 2.0)
	for e: Array in [[10.3, 0.25], [9.75, 0.5], [9.2, Y0]]:
		k.col_cilindro(Vector3(0, -0.6, 0), e[0], e[1] + 0.6, true)


## Fustes estriados: prisma de planta en estrella (aristas y estrías).
func _columnas(k: KitMonumento) -> void:
	var estrias := 4 if k.lejos else 12
	var pol := PackedVector2Array()
	for j in estrias * 2:
		var a := TAU * j / (estrias * 2)
		pol.append(Vector2(cos(a), sin(a)) * (0.6 if j % 2 == 0 else 0.53))
	for i in N:
		var a := TAU * i / N
		var p := Vector3(cos(a) * R, Y0, sin(a) * R)
		var fuste := PackedVector2Array()
		for q in pol:
			fuste.append(q + Vector2(p.x, p.z))
		k.prisma(fuste, Y0 - 0.05, Y0 + ALTO_COL, "liso", C, 2.0)
		k.col_cilindro(p, 0.62, ALTO_COL)


## Anillo de 17 lados (vértices sobre las columnas, una cara plana entre cada
## par) con la leyenda en las caras que miran a la Catedral.
func _anillo(k: KitMonumento) -> void:
	var y := Y0 + ALTO_COL
	k.torno([Vector2(R - 1.25, y), Vector2(R_ANILLO, y), Vector2(R_ANILLO, y + 1.25), Vector2(R_ANILLO + 0.25, y + 1.4),
		Vector2(R_ANILLO + 0.25, y + 1.75), Vector2(R - 1.45, y + 1.75), Vector2(R - 1.25, y)], N, "liso", C.lightened(0.04), 2.0, 0.0, false)
	if k.lejos:
		return
	# filete bajo la leyenda
	k.torno([Vector2(R_ANILLO, y + 0.05), Vector2(R_ANILLO + 0.07, y + 0.12), Vector2(R_ANILLO, y + 0.19)], N, "liso",
		C.darkened(0.05), 1.0, 0.0, false)
	# de poniente a oriente (izquierda a derecha visto desde el sur): caras
	# centradas en (i + 0.5)·TAU/N; el sur (+z) es el ángulo PI/2
	var palabras := ["JALISCO", "A SUS", "HIJOS", "ESCLARECIDOS"]
	var apotema := R_ANILLO * cos(PI / N)
	var i0 := int(round((PI * 0.5) / (TAU / N) - 0.5)) + 1
	for j in palabras.size():
		var a := (i0 - j + 0.5) * TAU / N
		var nrm := Vector3(cos(a), 0, sin(a))
		k.texto(nrm * apotema + Vector3(0, y + 0.64, 0), nrm, palabras[j], 0.3)


func _pebetero(k: KitMonumento) -> void:
	# basa cuadrada, fuste torneado y copa de bronce
	k.caja(Vector3(0, Y0 + 0.2, 0), Vector3(2.0, 0.4, 2.0), "sillar", GRIS, 1.5)
	k.torno([Vector2(0.75, Y0 + 0.4), Vector2(0.75, Y0 + 0.6), Vector2(0.45, Y0 + 0.75), Vector2(0.35, Y0 + 1.6),
		Vector2(0.5, Y0 + 1.75), Vector2(0.0, Y0 + 1.75)], 14, "liso", C.lightened(0.04), 1.5)
	k.torno([Vector2(0.2, Y0 + 1.75), Vector2(0.85, Y0 + 2.05), Vector2(1.0, Y0 + 2.3), Vector2(0.95, Y0 + 2.35),
		Vector2(0.0, Y0 + 2.15)], 16, "bronce", Estatua.BRONCE_CLARO, 1.0)
	k.col_cilindro(Vector3(0, Y0, 0), 1.0, 2.4)


func _plaza(k: KitMonumento) -> void:
	var y := 0.04
	# andador circular de cantera alrededor del basamento y andador perimetral
	k.torno([Vector2(R_INT, y), Vector2(10.3, y)], 48, "piso", PISO, 3.0)
	var perim := KitMonumento.rect(JARDIN_O - 3.2, JARDIN_N - 3.2, JARDIN_E + 3.2, JARDIN_S + 3.2)
	k.tapa_plana(perim, y - 0.01, "piso", PISO, 3.0)
	var a2 := ANDADOR * 0.5
	var r_borde := sqrt(R_INT * R_INT - a2 * a2)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			# jardín del cuadrante: rectángulo hasta la orilla menos el arco del andador circular
			var xo := JARDIN_E if sx > 0.0 else JARDIN_O
			var zo := JARDIN_S if sz > 0.0 else JARDIN_N
			var pol := PackedVector2Array([Vector2(sx * a2, zo), Vector2(xo, zo), Vector2(xo, sz * a2), Vector2(sx * r_borde, sz * a2)])
			var a_ini := atan2(sz * a2, sx * r_borde)
			var a_fin := atan2(sz * r_borde, sx * a2)
			for j in range(1, 9):
				var ang := lerp_angle(a_ini, a_fin, j / 9.0)
				pol.append(Vector2(cos(ang), sin(ang)) * R_INT)
			pol.append(Vector2(sx * a2, sz * r_borde))
			k.prisma(pol, -0.3, 0.16, "sillar", GRIS, 1.0, "pasto", VERDE)
			# reja baja de herrería por las dos orillas de afuera del jardín
			_reja(k, Vector3(sx * (a2 + 0.4), 0, zo - sz * 0.15), Vector3(xo - sx * 0.15, 0, zo - sz * 0.15))
			_reja(k, Vector3(xo - sx * 0.15, 0, zo - sz * 0.15), Vector3(xo - sx * 0.15, 0, sz * (a2 + 0.4)))
			# bancas en los andadores en cruz, de cara al andador
			_banca(k, Vector3(sx * (a2 + 0.5), 0, sz * 19.0), 90.0 * -sx)
			_banca(k, Vector3(sx * 22.0, 0, sz * (a2 + 0.5)), 90.0 - 90.0 * sz)
			# farol en la esquina del jardín junto al andador circular
			_farol(k, Vector3(sx * (a2 + 1.0), 0, sz * (r_borde + 1.2)))
	# estela con la placa general junto al andador sur (frente a la Catedral)
	var e := Vector3(-a2 - 1.1, 0, JARDIN_S - 0.5)
	k.caja(e + Vector3(0, 0.6, 0), Vector3(1.6, 1.2, 0.5), "liso", C, 1.5)
	k.caja(e + Vector3(0, 1.0, 0.26), Vector3(1.1, 0.6, 0.03), "bronce", Estatua.BRONCE_CLARO, 0.5)
	k.col_caja(e + Vector3(0, 0.6, 0), Vector3(1.6, 1.2, 0.5))


func _reja(k: KitMonumento, a: Vector3, b: Vector3) -> void:
	var largo := a.distance_to(b)
	if largo < 0.5:
		return
	for alto: float in [0.45, 0.8]:
		k.barra(a + Vector3(0, alto, 0), b + Vector3(0, alto, 0), 0.022, 4, "metal", HIERRO)
	# colisión: tabla delgada a lo largo (antes no tenía: se cruzaba como si no estuviera)
	var dir := (b - a) / largo
	k.col_caja((a + b) * 0.5 + Vector3(0, 0.5, 0), Vector3(largo, 1.0, 0.12), rad_to_deg(atan2(-dir.z, dir.x)))
	var n := int(largo / 1.6)
	for j in n + 1:
		var v := a.lerp(b, float(j) / n)
		k.barra(v + Vector3(0, 0.16, 0), v + Vector3(0, 0.95, 0), 0.025, 3, "metal", HIERRO)


func _banca(k: KitMonumento, c: Vector3, giro: float) -> void:
	k.con(KitMonumento.giro_y(giro, c), func() -> void:
		k.caja(Vector3(0, 0.42, 0), Vector3(2.0, 0.1, 0.5), "liso", C, 1.0)
		for x: float in [-0.75, 0.75]:
			k.caja(Vector3(x, 0.19, 0), Vector3(0.22, 0.38, 0.42), "liso", C.darkened(0.06), 1.0)
	)
	k.col_caja(c + Vector3(0, 0.23, 0), Vector3(1.2, 0.46, 1.2))


func _farol(k: KitMonumento, c: Vector3) -> void:
	k.cilindro(c, 0.18, 0.14, 0.0, 0.5, 6, "metal", HIERRO, 1.0)
	k.cilindro(c, 0.07, 0.05, 0.5, 3.6, 5, "metal", HIERRO, 1.0, false)
	k.torno([Vector2(0.12, 3.55), Vector2(0.26, 3.8), Vector2(0.22, 4.25), Vector2(0.3, 4.3), Vector2(0.0, 4.5)], 6,
		"vidrio", Color(1.0, 0.95, 0.8), 0.5)
	k.col_cilindro(c, 0.2, 3.6)
