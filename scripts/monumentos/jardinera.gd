class_name Jardinera
extends RefCounted
## Jardinera-banca de las plazas del Centro: murete de cantera con la orilla a
## altura de asiento (~0.45 m), tierra adentro y UN árbol en medio. Todo en la
## malla del monumento (1 draw call) salvo el árbol, que es el árbol realista de
## la ciudad (recursos/props/reales/arbol.res) repetido en una pieza "malla"
## (ver hornear_monumentos.gd y scripts/monumentos/arboles_monumento.gd).
##
##   var arboles := []                       # transformaciones de los árboles
##   Jardinera.poner(k, c, {"r": 1.6, "lados": 0}, arboles)
##   … y en piezas(): Jardinera.pieza_arboles(arboles)
##
## forma: "r" = radio exterior (redonda) o apotema (poligonal); "lados" 0 =
## redonda, 4 = cuadrada, 8 = octagonal; "giro" grados; "alto" del asiento;
## "ancho" de la orilla; "col" color de la cantera; "cas" casilla del atlas
## ("liso": concreto/cantera lisa; "sillar": de bloques); "arbol_alto" (m), "copa"
## (ancho relativo); "maceta_r"/"maceta_alto": cuerpo central más alto y angosto
## (la tierra va arriba de la maceta y el asiento es el escalón de alrededor).
## Colisión: el murete (cilindro o caja, capa 1: choca a pie y en carro) y el
## tronco. Asientos (KitMonumento.asiento_*) en la orilla: «E · Sentarte».

const MALLA_ARBOL := "res://recursos/props/reales/arbol.res"
const ALTO_MALLA_ARBOL := 6.0  ## recursos/props/reales/config_arboles_osm.tres (alto_malla)
const TIERRA := Color(0.33, 0.25, 0.18)


static func poner(k: KitMonumento, c: Vector3, forma: Dictionary, arboles: Array) -> void:
	var r := float(forma.get("r", 1.5))
	var lados := int(forma.get("lados", 0))
	var giro := float(forma.get("giro", 0.0))
	var alto := float(forma.get("alto", 0.45))
	var ancho := float(forma.get("ancho", 0.32))
	var col: Color = forma.get("col", KitMonumento.CANTERA_ROSA)
	# maceta: cuerpo más alto y angosto encima del asiento (Plaza Guadalajara, 2021)
	var mr := float(forma.get("maceta_r", 0.0))
	var ma := float(forma.get("maceta_alto", alto * 2.0))
	var redonda := lados < 3
	var n := k.lados(22) if redonda else lados
	# poligonal: el torno pone los vértices en el radio; r es la apotema
	var esc := 1.0 if redonda else 1.0 / cos(PI / lados)
	var ang0 := 0.0 if redonda else 180.0 / lados + giro
	var re := r * esc
	var labio := 0.04 * esc
	var perfil: Array
	var ri: float
	var y_tierra: float
	if mr > 0.0:
		ri = (mr - 0.12) * esc
		y_tierra = ma - 0.12
		perfil = [Vector2(re, -0.3), Vector2(re, alto - 0.07), Vector2(re + labio, alto - 0.07), Vector2(re + labio, alto),
			Vector2(mr * esc, alto), Vector2(mr * esc, ma), Vector2(ri, ma), Vector2(ri, y_tierra)]
	else:
		ri = (r - ancho) * esc
		y_tierra = alto - 0.12
		perfil = [Vector2(re, -0.3), Vector2(re, alto - 0.07), Vector2(re + labio, alto - 0.07),
			Vector2(re + labio, alto), Vector2(ri - labio * 0.5, alto), Vector2(ri, alto - 0.05), Vector2(ri, y_tierra)]
	k.con(Transform3D(Basis(), c), func() -> void:
		k.torno(perfil, n, str(forma.get("cas", "liso")), col, 1.2, ang0, redonda)
		k.torno([Vector2(ri, y_tierra), Vector2(0.0, y_tierra + 0.04)], n, "liso", TIERRA, 2.0, ang0, true)
	)
	# colisión: el asiento (choca a pie y en carro), la maceta y el tronco
	if redonda:
		k.col_cilindro(c, r, alto)
		if mr > 0.0:
			k.col_cilindro(c, mr, ma)
	else:
		k.col_caja(c + Vector3(0, alto * 0.5, 0), Vector3(r * 2.0, alto, r * 2.0), giro)
		if mr > 0.0:
			k.col_caja(c + Vector3(0, ma * 0.5, 0), Vector3(mr * 2.0, ma, mr * 2.0), giro)
	k.col_cilindro(c, 0.28, 3.2)
	# asientos en la orilla (mirando hacia afuera)
	var r_asiento := r - (minf(0.26, (r - mr) * 0.5) if mr > 0.0 else ancho * 0.5)
	if redonda:
		k.asiento_aro(c, r_asiento, alto)
	else:
		for i in lados:
			var a := deg_to_rad(giro) + TAU * i / lados
			var nrm := Vector3(cos(a), 0, sin(a))
			var lado := Vector3(-nrm.z, 0, nrm.x) * maxf(0.2, r * tan(PI / lados) - 0.3)
			var m := c + nrm * r_asiento
			k.asiento_recto(m - lado, m + lado, nrm, alto)
	# el árbol
	var alto_arbol := float(forma.get("arbol_alto", 7.0))
	var s := alto_arbol / ALTO_MALLA_ARBOL
	var ancho_copa := s * float(forma.get("copa", 0.75))
	var giro_arbol := fposmod(c.x * 12.9898 + c.z * 78.233, TAU)
	arboles.append(k.xf * Transform3D(Basis(Vector3.UP, giro_arbol).scaled(Vector3(ancho_copa, s, ancho_copa)),
		c + Vector3(0, 0.05, 0)))


## Pieza de hornear_monumentos.gd con los árboles de las jardineras.
static func pieza_arboles(arboles: Array, lod_m := 350.0) -> Dictionary:
	return {"nombre": "Arboles", "malla": MALLA_ARBOL, "instancias": arboles, "lod_m": lod_m,
		"script": "res://scripts/monumentos/arboles_monumento.gd"}
