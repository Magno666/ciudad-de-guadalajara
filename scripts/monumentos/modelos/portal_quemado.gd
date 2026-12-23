extends RefCounted
## Portal Quemado (nombre oficial Portal Bravo), lado sur de la Plaza de Armas
## sobre Pedro Moreno, entre 16 de Septiembre y Av. Ramón Corona. Lo construyó
## Diego de Porres Baranda en 1604 (es.wikipedia «Portal Quemado»;
## guadalajaraayeryhoy.blogspot.com 2011). Foto pública (Wikimedia Commons,
## «Portales jalisiences - panoramio.jpg»): arcos de medio punto sobre columnas
## toscanas de cantera gris y dos pisos arriba con balcones de herrería.
## En el mapa eran casas genéricas de huellas ML sin portal.
## Aproximado: huella (toda la cuadra, ~78 × 19 m), número de arcos (paso ~4.1 m),
## altos (portal 5.4 m, pisos de 4.3 m), fondo del portal (4.5 m).

const C := Color(0.68, 0.65, 0.6)
const AP := 5.4
const ALTO := 14.2

## Ancla (-4, 123.5) real, rot 0. Borde 0 = fachada norte, a la plaza.
const HUELLA := [Vector2(-39.0, -9.5), Vector2(39.5, -9.5), Vector2(39.5, 9.5), Vector2(-39.0, 9.5)]


func construir(k: KitMonumento) -> void:
	var niveles := [{"y": AP + 2.3, "h": 2.6, "w": 1.4, "cas": "puerta", "balcon": true},
		{"y": AP + 6.6, "h": 2.4, "w": 1.3, "cas": "puerta", "balcon": true}]
	Portal.edificio(k, PackedVector2Array(HUELLA), [0], {"alto": ALTO, "alto_portal": AP, "prof": 4.5, "paso": 4.1,
		"pilar": 0.8, "columnas": true, "col": C, "col_arcada": C.darkened(0.1), "cas": "sillar", "niveles": niveles,
		"paso_vanos": 4.1, "impostas": [AP + 4.3]})
