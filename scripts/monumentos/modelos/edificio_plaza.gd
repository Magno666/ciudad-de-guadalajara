extends RefCounted
## Edificio Plaza (Av. 16 de Septiembre / Paseo Alcalde, esquina Morelos, frente
## a la Plaza de Armas y al Palacio de Gobierno). Del arq. Ignacio Díaz Morales
## (el de la Cruz de Plazas): planta baja con PORTAL —rehaciendo el portal del
## Casino Jalisciense— y seis pisos (Informador, «El maltrecho edificio Plaza»,
## 2021-07-03); reforzado en 2021 por la Línea 3 («apuntalamiento de los
## portales», portales y accesos por 16 de Septiembre). Fotos públicas (Wikimedia
## Commons: «Paseo Alcalde por Catedral Guadalajara», «Plaza de Armas … 2026»):
## fachada de cantera beige-rosada con ventanas chicas en retícula, arcos de
## medio punto sobre pilares en la planta baja por 16 de Septiembre y por
## Morelos. En OSM es way 680242017 (nombre del hotel que lo ocupa; aquí va el
## nombre del edificio, regla 3) con building:levels=9: el mapa lo hacía de
## 29.7 m, amarillo y sin portal; aquí PB + 6 = 7 niveles (~26 m).
## Aproximado: número de arcos (paso ~4.2 m), alto del portal (5.4 m),
## fondo (4 m).
## Color (2026-12-20, monumentos-faltantes; se veía amarillo): NO está
## pintado; es recubrimiento de piedra en sillares, beige con piezas ocre y
## tostadas, que al sol se lee amarillento (fotos de Commons «Segunda Marcha
## Masiva por el agua contaminada en Jalisco, Mexico, 2026 69/74 - Plaza de
## Armas», 18-oct-2026). La versión anterior (0.78, 0.68, 0.6) salía gris-rosa.
## Los pilares y arcos del portal son de la misma piedra, algo más gris.

const C := Color(0.86, 0.75, 0.52)
const C_ARCADA := Color(0.76, 0.7, 0.58)
const ALTO := 25.8
const AP := 5.4

## Huella OSM (ancla (-77, 72) real, rot 0). Bordes 8 (Morelos) y 9 (16 de Septiembre) con portal.
const HUELLA := [Vector2(15.76, 35.21), Vector2(0.01, 37.55), Vector2(-0.88, 12.59), Vector2(-4.21, 12.71),
	Vector2(-4.54, 3.30), Vector2(-16.76, 3.73), Vector2(-17.45, -15.98), Vector2(-0.38, -16.58),
	Vector2(-0.82, -36.52), Vector2(12.59, -36.91)]


func construir(k: KitMonumento) -> void:
	var niveles := []
	for i in 6:
		niveles.append({"y": AP + 0.2 + 1.75 + 3.3 * i, "h": 1.6, "w": 1.3, "cas": "vidrio"})
	Portal.edificio(k, PackedVector2Array(HUELLA), [8, 9], {"alto": ALTO, "alto_portal": AP, "prof": 4.0, "paso": 4.2,
		"pilar": 0.9, "col": C, "col_arcada": C_ARCADA, "cas": "sillar", "niveles": niveles, "paso_vanos": 3.2,
		"impostas": [ALTO - 3.5]})
