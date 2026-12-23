extends RefCounted
## Antimonumenta contra los feminicidios, Plaza de Armas de Guadalajara (esquina
## de Paseo Alcalde y Pedro Moreno, frente al Palacio de Gobierno). La colocaron
## la Red #YoVoy8deMarzo, familias de víctimas y colectivas feministas el 25 de
## noviembre de 2020; ese día rebautizaron la plaza «Plaza Imelda Virgen».
## Memorial: solo su forma y su placa, sin mecánicas encima.
## Fuentes: es.wikipedia «Antimonumenta (Guadalajara)» (acero, 3.8 m, violeta y
## rosa, coordenadas 20.676019, -103.347267); Informador 2020-11-25 (300 kg,
## ~3 m); foto de Commons «Antimonumenta contra el feminicidio en Jalisco 04»
## (CC BY-SA 4.0, solo como referencia): signo de Venus de placa de acero
## morado-índigo con un puño en alto dentro del círculo, canto interior del
## círculo color cobre, «NI PERDÓN, NI OLVIDO» siguiendo el arco y
## «NO+FEMINICIDIOS» en el travesaño, sobre una placa baja al ras del piso.
## Medidas tomadas de la foto con el alto de Wikipedia (estimadas): círculo de
## 1.7 m por fuera y 0.96 m por dentro, poste de 0.48 m, travesaño de 1.46 × 0.44 m.
## La cara con las letras mira al poniente (hacia Paseo Alcalde): en la foto el
## Palacio de Gobierno (oriente) queda detrás. El texto del arco no se pone
## (Label3D no se curva y cada letra sería un draw call); va en la placa.

const MORADO := Color(0.38, 0.2, 0.52)  # violeta (Wikipedia: «violeta y rosa»)
const COBRE := Color(0.86, 0.53, 0.42)
const ACERO := Color(0.22, 0.22, 0.24)

const ALTO := 3.8
const GROSOR := 0.12
const R_FUERA := 0.85
const R_DENTRO := 0.48
const CANTO := 0.03  # banda cobre del canto interior
const POSTE := 0.48
const TRAVESANO := [1.46, 1.12, 1.56]  # ancho, y0, y1


func construir(k: KitMonumento) -> void:
	var cy := ALTO - R_FUERA
	var plano := Transform3D(Basis.IDENTITY, Vector3(0, 0, -GROSOR * 0.5))
	var n := 10 if k.lejos else 28
	# placa baja al ras del piso (con zócalo bajo: el relieve no es plano)
	k.caja(Vector3(0, -0.2, 0), Vector3(1.3, 0.46, 0.7), "metal", ACERO, 1.0)
	# poste hasta el círculo y travesaño
	k.extruir(KitMonumento.rect(-POSTE * 0.5, 0.0, POSTE * 0.5, cy - R_FUERA + 0.05), plano, GROSOR, "liso", MORADO, 2.0)
	var t: Array = TRAVESANO
	k.extruir(KitMonumento.rect(-t[0] * 0.5, t[1], t[0] * 0.5, t[2]), Transform3D(Basis.IDENTITY, Vector3(0, 0, -GROSOR * 0.5 - 0.005)),
		GROSOR + 0.01, "liso", MORADO, 2.0)
	# círculo: dos medias coronas (el perfil de extruir no admite huecos)
	for lado: float in [0.0, PI]:
		k.extruir(_media_corona(R_DENTRO + CANTO, R_FUERA, cy, lado, n), plano, GROSOR, "liso", MORADO, 2.0)
		if not k.lejos:
			k.extruir(_media_corona(R_DENTRO, R_DENTRO + CANTO, cy, lado, n), Transform3D(Basis.IDENTITY, Vector3(0, 0, -GROSOR * 0.5 + 0.004)),
				GROSOR - 0.008, "metal", COBRE, 1.0)
	_puno(k, cy)
	k.col_caja(Vector3(0, cy * 0.5, 0), Vector3(POSTE, cy, GROSOR + 0.1))
	k.col_caja(Vector3(0, (t[1] + t[2]) * 0.5, 0), Vector3(t[0], t[2] - t[1], GROSOR + 0.1))
	if not k.lejos:
		k.texto(Vector3(0, (t[1] + t[2]) * 0.5, GROSOR * 0.5 + 0.005), Vector3.BACK, "NO+FEMINICIDIOS", 0.17, COBRE)


## Puño en alto con el antebrazo, que sale del canto de abajo del círculo.
func _puno(k: KitMonumento, cy: float) -> void:
	var y0 := cy - R_DENTRO - 0.02
	var p := PackedVector2Array([
		Vector2(-0.12, y0), Vector2(0.12, y0), Vector2(0.13, y0 + 0.36),  # antebrazo
		Vector2(0.24, y0 + 0.44), Vector2(0.25, y0 + 0.62),  # canto del puño (meñique)
		Vector2(0.21, y0 + 0.7), Vector2(0.16, y0 + 0.66), Vector2(0.12, y0 + 0.72),  # nudillos
		Vector2(0.05, y0 + 0.69), Vector2(0.0, y0 + 0.74), Vector2(-0.07, y0 + 0.7),
		Vector2(-0.13, y0 + 0.73), Vector2(-0.2, y0 + 0.68),
		Vector2(-0.25, y0 + 0.56), Vector2(-0.3, y0 + 0.5), Vector2(-0.27, y0 + 0.43),  # pulgar
		Vector2(-0.17, y0 + 0.42), Vector2(-0.13, y0 + 0.36)])
	k.extruir(p, Transform3D(Basis.IDENTITY, Vector3(0, 0, -GROSOR * 0.4)), GROSOR * 0.8, "liso", MORADO, 1.0)


static func _media_corona(r0: float, r1: float, cy: float, a0: float, n: int) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in n + 1:
		var a := a0 + PI * i / n
		p.append(Vector2(cos(a) * r1, cy + sin(a) * r1))
	for i in n + 1:
		var a := a0 + PI - PI * i / n
		p.append(Vector2(cos(a) * r0, cy + sin(a) * r0))
	return p
