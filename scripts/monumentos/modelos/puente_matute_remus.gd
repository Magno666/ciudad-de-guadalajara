extends RefCounted
## Puente Matute Remus (Av. Lázaro Cárdenas sobre Av. López Mateos;
## inaugurado el 31 de enero de 2011; arqs. Miguel Echauri y Álvaro Morales,
## Metroarquitectura; ing. Fernando Zamorano Bernal; Wikipedia,
## metroarquitectura.mx). Tramo atirantado de 165 m con DOS pilones blancos en
## forma de «A» de 40 m, separados del tablero; dos puentes paralelos (3
## carriles por sentido, 26 m) que se juntan en el tramo atirantado; tirantes de
## acero (78 según Wikipedia); amortiguadores azules en los apoyos; de noche,
## LED de colores.
## OJO: el mapa dibuja Lázaro Cárdenas a nivel de piso (el tablero elevado y
## sus rampas son infraestructura vial: queda para el agente de transporte,
## ver docs/tablero.md). Aquí van los pilones, los tirantes en abanico, las
## vigas de borde y los pretiles a lo largo del tramo atirantado, a nivel de la
## calle, para que el puente se RECONOZCA de lejos; la colisión es solo de las
## patas de los pilones (fuera de los carriles).
## Eje local x = eje de Lázaro Cárdenas (rot = -30, de suroeste a noreste);
## ancla en el cruce con López Mateos. Separación de pilones y tirantes por
## pilón: aproximados.

const BLANCO := Color(0.95, 0.95, 0.93)
const AZUL := Color(0.15, 0.35, 0.75)
const ALTO := 40.0
const MEDIO := 17.5      # medio ancho entre las patas de cada «A»
const PILONES := [-48.0, 48.0]
const TRAMO := 165.0
## medio ancho del cruce con López Mateos (sin vigas ni tirantes)
const CRUCE := 24.0


func construir(k: KitMonumento) -> void:
	# vigas de borde y pretiles del tramo atirantado (a nivel de calle)
	# (sin el tramo de en medio: por ahí pasa López Mateos a nivel en el mapa)
	var l := TRAMO * 0.5 - CRUCE
	for s: float in [-1.0, 1.0]:
		for lado: float in [-1.0, 1.0]:
			var cx := lado * (CRUCE + l * 0.5)
			k.caja(Vector3(cx, 0.55, s * 15.2), Vector3(l, 1.1, 0.6), "concreto", BLANCO, 3.0)
			k.col_caja(Vector3(cx, 0.55, s * 15.2), Vector3(l, 1.1, 0.6))
			if not k.lejos:
				k.barra(Vector3(cx - l * 0.5, 1.4, s * 15.2), Vector3(cx + l * 0.5, 1.4, s * 15.2), 0.07, 4, "metal", Color(0.7, 0.7, 0.7))
	for xp: float in PILONES:
		_pilon(k, xp)
		_tirantes(k, xp)


func _pilon(k: KitMonumento, xp: float) -> void:
	var apice := Vector3(xp, ALTO, 0)
	for s: float in [-1.0, 1.0]:
		var pie := Vector3(xp, -1.0, s * MEDIO)
		# pata de sección variable (1.7 m de radio al pie, 0.9 arriba): con 0.9
		# parejo se leía como un alambre a 300 m
		k.tubo([pie, (pie + apice) * 0.5 + Vector3(0, 0, s * 0.4), apice + Vector3(0, 0, s * 0.8)], [1.7, 1.3, 0.9], 8,
			"concreto", BLANCO, 3.0)
		k.caja(Vector3(xp, 0.6, s * MEDIO), Vector3(4.2, 1.2, 4.2), "concreto", BLANCO.darkened(0.05), 2.0)
		k.col_cilindro(Vector3(xp, 0, s * MEDIO), 1.9, 8.0)
		if not k.lejos:
			# amortiguador azul (pirámide) en el apoyo
			k.cilindro(Vector3(xp, 1.2, s * MEDIO), 1.2, 0.2, 0.0, 1.4, 4, "metal", AZUL, 1.0, true, 45.0)
	# travesaño a media altura y capitel del vértice
	var y := ALTO * 0.55
	var w := MEDIO * (1.0 - y / ALTO)
	k.caja(Vector3(xp, y, 0), Vector3(2.0, 1.8, w * 2.0), "concreto", BLANCO, 2.0)
	k.cilindro(Vector3(xp, ALTO - 1.5, 0), 1.8, 0.7, 0.0, 4.0, 8, "concreto", BLANCO, 2.0)
	if not k.lejos:
		k.esfera(Vector3(xp, ALTO + 2.2, 0), 0.5, 6, "metal", Color(0.85, 0.2, 0.6))


## Tirantes en abanico desde el vértice a las dos vigas de borde.
func _tirantes(k: KitMonumento, xp: float) -> void:
	var n := 4 if k.lejos else 10
	var gris := Color(0.85, 0.86, 0.88)
	var dir := 1.0 if xp > 0.0 else -1.0
	for s: float in [-1.0, 1.0]:
		for i in n:
			var y := ALTO - 1.5 - i * 0.9
			var desde := Vector3(xp, y, s * 0.6)
			# hacia el centro del claro y hacia la orilla
			for lado: float in [-1.0, 1.0]:
				var x := xp + lado * dir * (8.0 + i * 3.9)
				if absf(x) > TRAMO * 0.5 or absf(x) < CRUCE:
					continue
				k.barra(desde, Vector3(x, 1.1, s * 15.2), 0.07 if not k.lejos else 0.12, 3, "metal", gris, 4.0)
