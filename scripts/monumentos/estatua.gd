class_name Estatua
extends RefCounted
## Generador PARAMÉTRICO de estatuas humanas de bronce (o piedra) para todo el
## juego: Rotonda de los Jaliscienses Ilustres, Colón, Hidalgo, Niños Héroes…
## Arma con KitMonumento (misma malla, mismo material, 0 draw calls extra) una
## figura reconocible como persona: piernas, torso, brazos con codo, manos,
## cuello, cabeza con nariz, pelo/barba, y la ROPA según el personaje.
##
##   Estatua.figura(k, pies, giro_grados, {"atuendo": "levita", "gesto": "libro"})
##   var placa := Estatua.pedestal(k, centro, giro_grados, {"alto": 1.6})
##
## Ejes: la figura mira a +z local (girada `giro` grados en Y); su DERECHA es -x.
## `pies` = punto entre los pies (o el piso bajo la silla si está sentada).
##
## Parámetros (todos opcionales):
##   alto      estatura de pie en m (1.8 natural; 2.2–2.6 en pedestal de plaza)
##   atuendo   "levita" (s. XIX civil) | "traje" (s. XX) | "uniforme_militar" |
##             "sotana" (clero secular, obispo) | "habito" (fraile, con cordón y
##             capucha) | "vestido" (largo, s. XIX) | "vestido_corto" (s. XX) |
##             "toga" (manto largo abierto) | "tunica" (antigua, a media pierna)
##   pose      "de_pie" | "sentado" (en sillón de bronce) | "sentado_borde" (sin
##             silla, piernas colgando: pies = piso del asiento) | "cuclillas" |
##             "paso" (pierna adelantada)
##   gesto     "" (brazos abajo) | "libro" | "mano_pecho" | "brazo_extendido" |
##             "espada" | "baston" | "pergamino" | "paleta" | "brazos_abiertos" |
##             "bendice" | "manos_juntas" | "mano_cadera" | "bandera" | "globo" |
##             "declama" (mano un poco alzada) | "dirige" (brazos abiertos al
##             frente) | "planos" (rollo en la derecha y libro en la izquierda) |
##             "continente" (mano sobre un globo en un pedestalito, libro) |
##             "nino_brazos" (niña cargada en el brazo izquierdo) | "nino_lado"
##             (niño de pie a su derecha) | "andadera" (manzana y andadera)
##             "orina" (manos al frente de la cadera) | "mano_arriba"
##   panza     true: barriga y pompas de niño gordito
##   cabeza    escala de la cabeza (1.0; ~1.35 para niños, con alto ~0.9)
##   atuendo   también "desnudo" (sin ropa: niños de fuente) | "taparrabo"
##   gesto     también "lanza" (lanza/estandarte vertical en la derecha)
##   extra     "" | "taburete" (banquito con un libro a su izquierda)
##   pelo      "corto" | "calvo" | "chongo" | "largo" | "rizado"
##   barba     "" | "barba" | "bigote" | "patillas"
##   tocado    "" | "kepi" | "bicornio" | "solideo" | "sombrero" | "mitra" |
##             "morrion" (casco español s. XVI) | "penacho" (plumas)
##   capa      true: capa/manto sobre la espalda
##   robusto   0..1 (ancho de cuerpo)
##   color     tinte (bronce con pátina por defecto)
##   casilla   casilla del atlas ("bronce" por defecto; "liso" = piedra)
##
## Presupuesto: ~350–600 triángulos por figura (lados chicos; de lejos no se
## dibuja: con `k.lejos` no hace nada). Para muchas figuras, mételas en una
## pieza con su propio rango de visibilidad (ver rotonda.gd → piezas()).

const BRONCE := Color(0.36, 0.33, 0.24)
const BRONCE_CLARO := Color(0.52, 0.47, 0.32)
const CANTERA := KitMonumento.CANTERA


static func figura(k: KitMonumento, pies: Vector3, giro: float, p: Dictionary = {}) -> void:
	if k.lejos:
		return
	var s := float(p.get("alto", 1.8)) / 1.8
	var t := Transform3D(Basis(Vector3.UP, deg_to_rad(giro)).scaled(Vector3.ONE * s), pies)
	k.con(t, func() -> void: _cuerpo(k, p))


## Pedestal de cantera (zócalo, dado, cornisa) con su placa de bronce al frente
## (+z local girado). Devuelve [alto donde pisa la figura, centro LOCAL de la
## placa (en coordenadas del monumento)] para colocar la figura y la Placa.
static func pedestal(k: KitMonumento, c: Vector3, giro: float, p: Dictionary = {}) -> Array:
	var alto := float(p.get("alto", 1.6))
	var ancho := float(p.get("ancho", 1.2))
	var col: Color = p.get("color", CANTERA)
	var b := Basis(Vector3.UP, deg_to_rad(giro))
	k.con(Transform3D(b, c), func() -> void:
		k.caja(Vector3(0, 0.1, 0), Vector3(ancho + 0.5, 0.5, ancho + 0.5), "sillar", col.darkened(0.06), 1.5)
		k.caja(Vector3(0, 0.45, 0), Vector3(ancho + 0.25, 0.2, ancho + 0.25), "liso", col, 1.5)
		k.caja(Vector3(0, (alto - 0.2) * 0.5 + 0.3, 0), Vector3(ancho, alto - 0.5, ancho), "liso", col.lightened(0.03), 1.5)
		k.caja(Vector3(0, alto - 0.1, 0), Vector3(ancho + 0.2, 0.2, ancho + 0.2), "liso", col, 1.5)
		if not k.lejos:
			# placa de bronce (con su marco) donde se lee el texto (sistema de Placas)
			k.caja(Vector3(0, alto * 0.55, ancho * 0.5 + 0.015), Vector3(ancho * 0.62, 0.42, 0.03), "bronce", BRONCE_CLARO, 0.5)
	)
	k.col_caja(c + Vector3(0, alto * 0.5, 0), Vector3(ancho + 0.3, alto, ancho + 0.3), giro)
	return [alto, c + b * Vector3(0, alto * 0.55, ancho * 0.5 + 0.03)]


# ---------------------------------------------------------------- cuerpo

static func _cuerpo(k: KitMonumento, p: Dictionary) -> void:
	var cas: String = p.get("casilla", "bronce")
	var col: Color = p.get("color", BRONCE)
	var claro := col.lightened(0.18)
	var atuendo: String = p.get("atuendo", "levita")
	var pose: String = p.get("pose", "de_pie")
	var gesto: String = p.get("gesto", "")
	var rob := float(p.get("robusto", 0.3))
	var mujer := atuendo.begins_with("vestido")
	var falda_larga := atuendo in ["sotana", "habito", "vestido", "toga"]
	var sentado := pose in ["sentado", "sentado_borde"]
	var cuclillas := pose == "cuclillas"
	var ancho := 1.0 + rob * 0.18 - (0.1 if mujer else 0.0)
	# alturas (de pie): cadera 0.92, cintura 1.05, hombros 1.45, cabeza 1.66
	var yc := 0.5 if sentado else (0.42 if cuclillas else 0.92)  # cadera
	var dy := yc - 0.92                 # lo que baja todo el torso al sentarse

	# --- sillón (sentado; "sentado_borde" = en el borde del pedestal, sin silla)
	if pose == "sentado":
		k.caja(Vector3(0, 0.22, -0.05), Vector3(0.62, 0.44, 0.56), cas, col.darkened(0.1), 0.6)
		k.caja(Vector3(0, 0.9, -0.31), Vector3(0.62, 0.95, 0.08), cas, col.darkened(0.1), 0.6)
		for sx: float in [-1.0, 1.0]:
			k.caja(Vector3(0.34 * sx, 0.62, -0.06), Vector3(0.07, 0.07, 0.5), cas, col.darkened(0.1), 0.6)

	# --- piernas
	var ab := 0.1 * ancho  # separación de las piernas
	var pierna_r := [0.085 * ancho, 0.068, 0.05]
	for lado: float in [-1.0, 1.0]:
		var cad := Vector3(ab * lado, yc, 0.0)
		var rod: Vector3
		var tob: Vector3
		if pose == "sentado_borde":  # piernas colgando por el borde (pies abajo del asiento)
			rod = Vector3(ab * 1.15 * lado, yc + 0.02, 0.42)
			tob = Vector3(ab * 1.2 * lado, yc - 0.4, 0.5)
		elif sentado:
			rod = Vector3(ab * 1.15 * lado, yc + 0.02, 0.44)
			tob = Vector3(ab * 1.2 * lado, 0.08, 0.5)
		elif cuclillas:  # rodillas arriba y al frente, pies abajo de la cadera
			rod = Vector3(ab * 1.6 * lado, 0.62, 0.3)
			tob = Vector3(ab * 1.3 * lado, 0.08, 0.05)
		elif pose == "paso" and lado > 0.0:
			rod = Vector3(ab * lado, 0.5, 0.12)
			tob = Vector3(ab * lado, 0.08, 0.16)
		else:
			rod = Vector3(ab * lado, 0.5, 0.02)
			tob = Vector3(ab * lado, 0.08, 0.0)
		if not falda_larga or sentado:
			k.tubo([cad, rod, tob], pierna_r, 6, cas, col, 0.5, 0.0)
			if atuendo == "uniforme_militar":  # botas altas
				k.tubo([rod.lerp(tob, 0.05), tob], [0.072, 0.064], 6, cas, col.darkened(0.12), 0.5, 0.0)
		# zapato
		k.caja(tob + Vector3(0, -0.045, 0.07), Vector3(0.1, 0.08, 0.25), cas, col.darkened(0.08), 0.5)

	# --- faldones / faldas
	match atuendo:
		"levita", "toga":
			if not sentado:
				var abajo := 0.22 if atuendo == "toga" else 0.5
				k.torno([Vector2(0.24 * ancho, abajo), Vector2(0.21 * ancho, 0.75), Vector2(0.19 * ancho, 1.02)], 9, cas, col, 0.8)
			else:
				k.caja(Vector3(0, yc + 0.03, 0.12), Vector3(0.42 * ancho, 0.1, 0.34), cas, col, 0.6)
		"traje":
			if not sentado:
				k.torno([Vector2(0.2 * ancho, 0.74), Vector2(0.19 * ancho, 1.02)], 9, cas, col, 0.8)
		"uniforme_militar":
			if not sentado:
				k.torno([Vector2(0.22 * ancho, 0.7), Vector2(0.19 * ancho, 1.0)], 9, cas, col, 0.8)
			k.torno([Vector2(0.185 * ancho, 1.0 + dy), Vector2(0.19 * ancho, 1.06 + dy), Vector2(0.18 * ancho, 1.07 + dy)], 9, cas, claro, 0.5)
		"sotana", "habito", "vestido":
			var r_bajo := 0.36 if atuendo == "vestido" else 0.27
			if sentado:
				# la tela cae de las rodillas al piso
				k.caja(Vector3(0, yc + 0.03, 0.16), Vector3(0.44, 0.12, 0.5), cas, col, 0.6)
				k.con(Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.36)), func() -> void:
					k.torno([Vector2(r_bajo * 0.95, 0.0), Vector2(0.24, 0.3), Vector2(0.2, yc - 0.02)], 8, cas, col, 0.8)
				)
			else:
				k.con(Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 0.85)), Vector3.ZERO), func() -> void:
					k.torno([Vector2(r_bajo * ancho, 0.0), Vector2(r_bajo * 0.92 * ancho, 0.08), Vector2(0.24 * ancho, 0.55),
						Vector2(0.17 * ancho, 1.04)], 10, cas, col, 0.8)
				)
			if atuendo == "habito":  # cordón
				k.torno([Vector2(0.17 * ancho, 1.0 + dy), Vector2(0.185 * ancho, 1.04 + dy), Vector2(0.17 * ancho, 1.06 + dy)], 8, cas, claro, 0.5)
				k.barra(Vector3(-0.08, 1.02 + dy, 0.15), Vector3(-0.1, 0.45 + dy * 0.5, 0.2), 0.016, 3, cas, claro)
		"vestido_corto":
			if not sentado:
				k.con(Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 0.85)), Vector3.ZERO), func() -> void:
					k.torno([Vector2(0.27, 0.36), Vector2(0.22, 0.7), Vector2(0.16, 1.04)], 10, cas, col, 0.8)
				)
			else:
				k.caja(Vector3(0, yc + 0.03, 0.16), Vector3(0.42, 0.1, 0.44), cas, col, 0.6)
		"taparrabo":
			k.caja(Vector3(0, 0.84, 0.1), Vector3(0.16, 0.3, 0.03), cas, col.darkened(0.08), 0.4)
			k.torno([Vector2(0.18 * ancho, 0.86), Vector2(0.17 * ancho, 0.96)], 9, cas, col.darkened(0.08), 0.5)
		"tunica":
			if not sentado:
				k.torno([Vector2(0.25, 0.42), Vector2(0.2, 0.75), Vector2(0.17, 1.04)], 9, cas, col, 0.8)

	# --- torso (aplanado de frente a espalda)
	var pecho := 0.18 * ancho + (0.012 if not mujer else 0.0)
	var hombro_y := 1.44 + dy
	k.con(Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 0.66)), Vector3(0, dy, 0)), func() -> void:
		k.torno([Vector2(0.17 * ancho, 0.9), Vector2(0.15 * ancho, 1.06), Vector2(pecho, 1.28), Vector2(0.2 * ancho, 1.4),
			Vector2(0.13, 1.5), Vector2(0.0, 1.52)], 9, cas, col, 0.8)
	)
	if p.get("panza", false):  # niño gordito
		k.con(Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 0.85)), Vector3(0, 1.08 + dy, 0.03)), func() -> void:
			k.esfera(Vector3.ZERO, 0.2 * ancho, 8, cas, col)
		)
		for lado: float in [-1.0, 1.0]:
			k.esfera(Vector3(0.1 * lado, yc - 0.02, -0.06), 0.13, 6, cas, col)  # pompas
	# hombros redondeados
	k.barra(Vector3(-0.2 * ancho, hombro_y - 0.02, -0.01), Vector3(0.2 * ancho, hombro_y - 0.02, -0.01), 0.075, 6, cas, col)
	# solapas / pechera según la ropa
	match atuendo:
		"levita", "traje", "toga":
			for lado: float in [-1.0, 1.0]:
				k.barra(Vector3(0.07 * lado, 1.42 + dy, 0.115), Vector3(0.015 * lado, 1.15 + dy, 0.12), 0.022, 3, cas, claro)
			k.caja(Vector3(0, 1.45 + dy, 0.105), Vector3(0.07, 0.05, 0.03), cas, claro, 0.4)  # corbata / moño
		"uniforme_militar":
			for lado: float in [-1.0, 1.0]:
				# charreteras
				k.caja(Vector3(0.2 * lado * ancho, hombro_y + 0.04, -0.01), Vector3(0.12, 0.035, 0.14), cas, claro, 0.4)
				k.barra(Vector3(0.012 * lado, 1.42 + dy, 0.12), Vector3(0.012 * lado, 1.07 + dy, 0.12), 0.012, 3, cas, claro)
			k.torno([Vector2(0.06, 1.47 + dy), Vector2(0.07, 1.53 + dy)], 7, cas, claro, 0.4)  # cuello alto
		"sotana", "habito":
			# esclavina (capita corta) sobre los hombros
			k.con(Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 0.8)), Vector3(0, dy, 0)), func() -> void:
				k.torno([Vector2(0.27 * ancho, 1.2), Vector2(0.25 * ancho, 1.36), Vector2(0.12, 1.5)], 9, cas, col.darkened(0.04), 0.8)
			)
			if atuendo == "habito":  # capucha caída en la espalda
				k.esfera(Vector3(0, 1.45 + dy, -0.13), 0.1, 6, cas, col.darkened(0.06))
			else:  # cruz pectoral
				k.caja(Vector3(0, 1.28 + dy, 0.14), Vector3(0.025, 0.1, 0.02), cas, claro, 0.3)
				k.caja(Vector3(0, 1.3 + dy, 0.14), Vector3(0.07, 0.022, 0.02), cas, claro, 0.3)
		"vestido", "vestido_corto":
			# rebozo / chal sobre los hombros
			k.con(Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 0.75)), Vector3(0, dy, 0)), func() -> void:
				k.torno([Vector2(0.23, 1.22), Vector2(0.22, 1.38), Vector2(0.11, 1.47)], 9, cas, col.darkened(0.04), 0.8)
			)
	if p.get("capa", false):
		k.con(Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 0.5)), Vector3(0, 0, -0.08)), func() -> void:
			k.tubo([Vector3(0, hombro_y, -0.05), Vector3(0, (hombro_y + 0.1) * 0.6, -0.14), Vector3(0, 0.08 if not sentado else yc, -0.2)],
				[0.24, 0.3, 0.36], 7, cas, col.darkened(0.05), 0.8, 0.0)
		)

	# --- brazos
	var hd := Vector3(-0.22 * ancho, hombro_y - 0.03, 0.0)  # hombro derecho (-x)
	var hi := Vector3(0.22 * ancho, hombro_y - 0.03, 0.0)
	var brazos := _brazos(gesto, hd, hi, sentado, dy)
	var manga := 0.065 * ancho if atuendo != "habito" else 0.085
	for b: Array in brazos:
		k.tubo([b[0], b[1], b[2]], [manga, manga * 0.85, manga * 0.7], 6, cas, col, 0.5, 0.0)
		k.esfera(b[2] + (b[2] - b[1]).normalized() * 0.06, 0.045, 4, cas, col)
	_objeto(k, gesto, brazos, cas, col, claro, sentado)
	if str(p.get("extra", "")) == "taburete":
		k.caja(Vector3(0.55, 0.26, 0.05), Vector3(0.34, 0.04, 0.34), cas, col.darkened(0.06), 0.5)
		k.cilindro(Vector3(0.55, 0.0, 0.05), 0.08, 0.05, 0.0, 0.25, 5, cas, col.darkened(0.06), 0.5)
		k.caja(Vector3(0.55, 0.31, 0.05), Vector3(0.18, 0.05, 0.24), cas, claro, 0.3)

	# --- cuello y cabeza
	var yh := 1.66 + dy
	k.cilindro(Vector3(0, 1.5 + dy, 0.0), 0.055, 0.05, 0.0, 0.1, 6, cas, col, 0.5, false)
	var cs := float(p.get("cabeza", 1.0))  # >1: cabeza de niño
	var tc := Transform3D(Basis.from_scale(Vector3.ONE * cs), Vector3(0, yh, 0)) * Transform3D(Basis.IDENTITY, Vector3(0, -yh, 0))
	k.con(tc, func() -> void: _cabeza(k, p, yh, cas, col, claro, mujer))


static func _cabeza(k: KitMonumento, p: Dictionary, yh: float, cas: String, col: Color, claro: Color, mujer: bool) -> void:
	k.con(Transform3D(Basis.from_scale(Vector3(0.84, 1.08, 0.95)), Vector3(0, yh, 0.01)), func() -> void:
		k.esfera(Vector3.ZERO, 0.112, 8, cas, col)
	)
	# nariz y mentón: el bulto que hace que se lea la cara
	k.cilindro(Vector3(0, yh - 0.03, 0.095), 0.022, 0.0, 0.0, 0.05, 3, cas, col, 0.3, false)
	var pelo: String = p.get("pelo", "chongo" if mujer else "corto")
	match pelo:
		"corto", "rizado":
			k.cupula(Vector3(0, 0, -0.012), 0.104 if pelo == "corto" else 0.115, 0.1, yh + 0.005, 8, 2, cas, claro.darkened(0.1), 0.4)
		"chongo":
			k.cupula(Vector3(0, 0, -0.01), 0.1, 0.1, yh + 0.0, 8, 2, cas, claro.darkened(0.1), 0.4)
			k.esfera(Vector3(0, yh + 0.02, -0.12), 0.06, 6, cas, claro.darkened(0.1))
		"largo":
			k.cupula(Vector3(0, 0, -0.01), 0.108, 0.1, yh, 8, 2, cas, claro.darkened(0.1), 0.4)
			k.caja(Vector3(0, yh - 0.12, -0.07), Vector3(0.2, 0.26, 0.07), cas, claro.darkened(0.1), 0.4)
		"calvo":
			k.caja(Vector3(0, yh - 0.01, -0.05), Vector3(0.2, 0.08, 0.12), cas, claro.darkened(0.1), 0.4)
	match str(p.get("barba", "")):
		"barba":
			k.con(Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-20)), Vector3(0, yh - 0.1, 0.06)), func() -> void:
				k.cilindro(Vector3.ZERO, 0.075, 0.02, 0.0, -0.14, 6, cas, claro.darkened(0.1), 0.3, false)
			)
		"bigote":
			k.caja(Vector3(0, yh - 0.06, 0.098), Vector3(0.09, 0.02, 0.02), cas, claro.darkened(0.1), 0.3)
		"patillas":
			for lado: float in [-1.0, 1.0]:
				k.caja(Vector3(0.085 * lado, yh - 0.04, 0.02), Vector3(0.02, 0.09, 0.06), cas, claro.darkened(0.1), 0.3)
	match str(p.get("tocado", "")):
		"kepi":
			k.cilindro(Vector3(0, yh + 0.07, -0.01), 0.1, 0.09, 0.0, 0.1, 8, cas, col, 0.3)
			k.caja(Vector3(0, yh + 0.075, 0.1), Vector3(0.14, 0.015, 0.07), cas, col, 0.3)
		"bicornio":
			k.con(Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 0.35)), Vector3(0, yh + 0.08, 0)), func() -> void:
				k.cilindro(Vector3.ZERO, 0.2, 0.02, 0.0, 0.13, 6, cas, col, 0.3)
			)
		"solideo":
			k.cupula(Vector3(0, 0, -0.02), 0.07, 0.035, yh + 0.08, 6, 2, cas, claro, 0.3)
		"sombrero":
			k.cilindro(Vector3(0, yh + 0.06, 0), 0.2, 0.2, 0.0, 0.015, 10, cas, col, 0.3)
			k.cilindro(Vector3(0, yh + 0.06, 0), 0.1, 0.09, 0.0, 0.12, 8, cas, col, 0.3)
		"morrion":  # casco español del s. XVI: ala curva y cresta
			k.cupula(Vector3(0, 0, -0.01), 0.12, 0.11, yh + 0.03, 8, 2, cas, claro, 0.3)
			k.con(Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 1.5)), Vector3(0, yh + 0.04, 0)), func() -> void:
				k.cilindro(Vector3.ZERO, 0.17, 0.17, 0.0, 0.012, 8, cas, claro, 0.3, false)
			)
			k.caja(Vector3(0, yh + 0.16, 0), Vector3(0.02, 0.07, 0.24), cas, claro, 0.3)
		"penacho":  # tocado de plumas
			k.cilindro(Vector3(0, yh + 0.06, -0.01), 0.11, 0.11, 0.0, 0.04, 8, cas, claro, 0.3)
			for i in 7:
				var a := deg_to_rad(-60.0 + i * 20.0)
				k.barra(Vector3(sin(a) * 0.08, yh + 0.08, -0.03), Vector3(sin(a) * 0.22, yh + 0.38 - abs(sin(a)) * 0.08, -0.1), 0.018, 3, cas, claro)
		"mitra":
			k.cilindro(Vector3(0, yh + 0.07, 0), 0.1, 0.025, 0.0, 0.3, 4, cas, claro, 0.3, false, 0.0)


## [hombro, codo, mano] de cada brazo según el gesto (derecho = -x primero).
static func _brazos(gesto: String, hd: Vector3, hi: Vector3, sentado: bool, dy: float) -> Array:
	var y := dy
	# brazos caídos por defecto
	var d := [hd, Vector3(-0.25, 1.16 + y, 0.0), Vector3(-0.25, 0.9 + y, 0.06)]
	var i := [hi, Vector3(0.25, 1.16 + y, 0.0), Vector3(0.25, 0.9 + y, 0.06)]
	if sentado:  # manos sobre los brazos del sillón / las piernas
		d = [hd, Vector3(-0.27, 1.12 + y, 0.08), Vector3(-0.26, 0.98 + y, 0.32)]
		i = [hi, Vector3(0.27, 1.12 + y, 0.08), Vector3(0.26, 0.98 + y, 0.32)]
	match gesto:
		"libro":
			i = [hi, Vector3(0.26, 1.16 + y, 0.06), Vector3(0.16, 1.12 + y, 0.26)]
		"mano_pecho":
			d = [hd, Vector3(-0.27, 1.13 + y, 0.12), Vector3(-0.06, 1.3 + y, 0.17)]
		"brazo_extendido":
			d = [hd, Vector3(-0.34, 1.42 + y, 0.2), Vector3(-0.42, 1.6 + y, 0.46)]
		"espada":
			i = [hi, Vector3(0.27, 1.12 + y, 0.02), Vector3(0.2, 0.96 + y, 0.12)]
		"baston":
			d = [hd, Vector3(-0.28, 1.14 + y, 0.08), Vector3(-0.3, 0.95 + y, 0.25)]
		"pergamino":
			d = [hd, Vector3(-0.27, 1.13 + y, 0.12), Vector3(-0.12, 1.1 + y, 0.28)]
			i = [hi, Vector3(0.27, 1.13 + y, 0.12), Vector3(0.12, 1.1 + y, 0.28)]
		"paleta":
			i = [hi, Vector3(0.28, 1.14 + y, 0.08), Vector3(0.24, 1.02 + y, 0.3)]
			d = [hd, Vector3(-0.27, 1.16 + y, 0.08), Vector3(-0.18, 1.14 + y, 0.3)]
		"brazos_abiertos":
			d = [hd, Vector3(-0.48, 1.55 + y, 0.08), Vector3(-0.7, 1.78 + y, 0.16)]
			i = [hi, Vector3(0.48, 1.55 + y, 0.08), Vector3(0.7, 1.78 + y, 0.16)]
		"bendice":
			d = [hd, Vector3(-0.3, 1.3 + y, 0.2), Vector3(-0.3, 1.58 + y, 0.32)]
		"manos_juntas":
			d = [hd, Vector3(-0.22, 1.12 + y, 0.12), Vector3(-0.03, 1.28 + y, 0.24)]
			i = [hi, Vector3(0.22, 1.12 + y, 0.12), Vector3(0.03, 1.28 + y, 0.24)]
		"mano_cadera":
			i = [hi, Vector3(0.36, 1.18 + y, -0.04), Vector3(0.2, 1.02 + y, 0.02)]
		"bandera":
			d = [hd, Vector3(-0.32, 1.35 + y, 0.12), Vector3(-0.3, 1.52 + y, 0.2)]
		"globo":
			i = [hi, Vector3(0.3, 1.14 + y, 0.06), Vector3(0.4, 1.0 + y, 0.16)]
		"declama":
			d = [hd, Vector3(-0.32, 1.2 + y, 0.16), Vector3(-0.36, 1.32 + y, 0.4)]
		"dirige":
			d = [hd, Vector3(-0.38, 1.3 + y, 0.18), Vector3(-0.5, 1.28 + y, 0.4)]
			i = [hi, Vector3(0.38, 1.3 + y, 0.18), Vector3(0.5, 1.28 + y, 0.4)]
		"planos":
			d = [hd, Vector3(-0.27, 1.13 + y, 0.1), Vector3(-0.2, 1.05 + y, 0.3)]
			i = [hi, Vector3(0.26, 1.16 + y, 0.06), Vector3(0.16, 1.12 + y, 0.26)]
		"continente":
			d = [hd, Vector3(-0.3, 1.14 + y, 0.08), Vector3(-0.4, 1.02 + y, 0.24)]
			i = [hi, Vector3(0.26, 1.16 + y, 0.06), Vector3(0.16, 1.12 + y, 0.26)]
		"nino_brazos":
			i = [hi, Vector3(0.26, 1.12 + y, 0.12), Vector3(0.02, 1.16 + y, 0.26)]
			d = [hd, Vector3(-0.22, 1.14 + y, 0.14), Vector3(0.02, 1.28 + y, 0.24)]
		"nino_lado":
			d = [hd, Vector3(-0.3, 1.16 + y, 0.08), Vector3(-0.38, 1.02 + y, 0.18)]
		"lanza":  # lanza/estandarte vertical en la derecha
			d = [hd, Vector3(-0.3, 1.2 + y, 0.08), Vector3(-0.34, 1.3 + y, 0.22)]
		"orina":  # manos al frente de la cadera (niños de fuente)
			d = [hd, Vector3(-0.22, 1.12 + y, 0.08), Vector3(-0.06, 0.95 + y, 0.16)]
			i = [hi, Vector3(0.22, 1.12 + y, 0.08), Vector3(0.06, 0.95 + y, 0.16)]
		"mano_arriba":  # brazo izquierdo sobre la cabeza
			i = [hi, Vector3(0.3, 1.7 + y, 0.02), Vector3(0.08, 1.92 + y, 0.05)]
		"andadera":
			d = [hd, Vector3(-0.27, 1.14 + y, 0.12), Vector3(-0.16, 1.16 + y, 0.32)]
			i = [hi, Vector3(0.28, 1.12 + y, 0.12), Vector3(0.28, 0.92 + y, 0.34)]
	return [d, i]


static func _objeto(k: KitMonumento, gesto: String, brazos: Array, cas: String, col: Color, claro: Color, sentado: bool) -> void:
	var md: Vector3 = brazos[0][2]
	var mi: Vector3 = brazos[1][2]
	match gesto:
		"libro":
			k.caja(mi + Vector3(-0.02, 0.0, 0.05), Vector3(0.05, 0.24, 0.17), cas, claro, 0.3)
		"espada":
			# vaina colgando a la izquierda, del puño al piso
			k.barra(mi + Vector3(0.03, 0.02, 0.0), mi + Vector3(0.12, -0.78, -0.22), 0.022, 4, cas, claro)
			k.caja(mi + Vector3(0.0, 0.06, 0.0), Vector3(0.12, 0.02, 0.03), cas, claro, 0.3)
		"baston":
			k.barra(md + Vector3(0, 0.04, 0), Vector3(md.x - 0.05, 0.02 if not sentado else 0.0, md.z + 0.12), 0.016, 4, cas, claro)
		"lanza":
			k.barra(Vector3(md.x, 0.02, md.z), md + Vector3(0, 1.0, 0), 0.02, 4, cas, claro)
			k.cilindro(md + Vector3(0, 1.0, 0), 0.045, 0.0, 0.0, 0.22, 4, cas, claro, 0.3)
		"pergamino":
			k.barra(md + Vector3(0.0, 0.0, 0.02), mi + Vector3(0.0, 0.0, 0.02), 0.035, 6, cas, claro)
		"paleta":
			k.con(Transform3D(Basis(Vector3.RIGHT, deg_to_rad(70)), mi + Vector3(0.04, 0.02, 0.04)), func() -> void:
				k.cilindro(Vector3.ZERO, 0.15, 0.15, 0.0, 0.015, 8, cas, claro)
			)
			k.barra(md, md + Vector3(0.02, 0.2, 0.08), 0.008, 3, cas, claro)  # pincel
		"bandera":
			k.barra(Vector3(md.x, 0.1, md.z), md + Vector3(0, 1.0, 0), 0.018, 4, cas, claro)
			k.caja(md + Vector3(0.28, 0.75, 0.0), Vector3(0.55, 0.38, 0.02), cas, col, 0.4)
		"globo":
			k.cilindro(Vector3(mi.x + 0.12, 0, mi.z + 0.04), 0.07, 0.06, 0.0, mi.y - 0.16, 6, cas, col, 0.5)
			k.esfera(Vector3(mi.x + 0.12, mi.y - 0.02, mi.z + 0.04), 0.17, 8, cas, claro)
		"planos":
			k.barra(md + Vector3(0.0, -0.18, 0.0), md + Vector3(0.0, 0.18, 0.02), 0.04, 6, cas, claro)
			k.caja(mi + Vector3(-0.02, 0.0, 0.05), Vector3(0.05, 0.24, 0.17), cas, claro, 0.3)
		"continente":
			k.cilindro(Vector3(md.x - 0.08, 0, md.z + 0.08), 0.12, 0.09, 0.0, md.y - 0.2, 6, cas, col, 0.5)
			k.esfera(Vector3(md.x - 0.08, md.y - 0.08, md.z + 0.08), 0.13, 8, cas, claro)
			k.caja(mi + Vector3(-0.02, 0.0, 0.05), Vector3(0.05, 0.24, 0.17), cas, claro, 0.3)
		"nino_brazos":
			# niña cargada: cuerpecito sentado en el antebrazo izquierdo, cabeza al hombro
			k.con(Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 0.8)), Vector3(0.12, mi.y - 0.02, 0.22)), func() -> void:
				k.torno([Vector2(0.11, 0.0), Vector2(0.1, 0.22), Vector2(0.06, 0.32), Vector2(0.0, 0.33)], 7, cas, col.lightened(0.05), 0.5)
			)
			k.esfera(Vector3(0.12, mi.y + 0.4, 0.2), 0.075, 6, cas, col.lightened(0.05))
		"nino_lado":
			figura(k, Vector3(-0.55, 0.0, 0.12), -25.0, {"alto": 1.1, "atuendo": "traje", "pelo": "corto",
				"gesto": "", "casilla": cas, "color": col, "robusto": 0.0})
		"andadera":
			k.esfera(md + Vector3(0.0, 0.05, 0.04), 0.045, 6, cas, Color(0.5, 0.35, 0.2))
			# andadera: marco de tubo a su izquierda, al frente
			var a0 := Vector3(mi.x - 0.05, 0.0, mi.z - 0.05)
			for dx: float in [0.0, 0.3]:
				for dz: float in [0.0, 0.3]:
					k.barra(a0 + Vector3(-dx, 0, dz), a0 + Vector3(-dx, mi.y - 0.02, dz), 0.015, 3, cas, claro)
			k.barra(a0 + Vector3(0, mi.y - 0.02, 0), a0 + Vector3(0, mi.y - 0.02, 0.3), 0.018, 3, cas, claro)
			k.barra(a0 + Vector3(-0.3, mi.y - 0.02, 0), a0 + Vector3(-0.3, mi.y - 0.02, 0.3), 0.018, 3, cas, claro)
