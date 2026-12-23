extends RefCounted
## Pedestal del Mercurio desaparecido, en el antiguo «Jardín del Comercio» del
## camellón de Av. Chapultepec, entre Morelos e Hidalgo (guadalajara.cc): la
## réplica renacentista de Mercurio se perdió; quedan el pedestal y la placa.
## Ubicación exacta sin verificar (punto medio del tramo); medidas estimadas.

const C := KitMonumento.CANTERA


func construir(k: KitMonumento) -> void:
	k.caja(Vector3(0, 0.15, 0), Vector3(2.2, 0.3, 2.2), "sillar", C, 1.5)
	k.caja(Vector3(0, 0.4, 0), Vector3(1.9, 0.2, 1.9), "liso", C, 1.5)
	k.cilindro(Vector3(0, 0.5, 0), 0.6, 0.55, 0.0, 1.6, k.lados(12), "liso", C.lightened(0.04), 1.5)
	k.cilindro(Vector3(0, 2.1, 0), 0.8, 0.8, 0.0, 0.18, k.lados(12), "liso", C, 1.0)
	k.col_caja(Vector3(0, 1.1, 0), Vector3(2.2, 2.3, 2.2))
	# la placa conmemorativa (al sur)
	k.vano(Vector3(0, 1.2, 0.57), Vector3.BACK, 0.6, 0.4, "bronce", Estatua.BRONCE_CLARO)


func placas() -> Dictionary:
	return {"chapultepec_mercurio": {"pos": Vector3(0, 1.2, 0.6), "normal": Vector3.BACK}}
