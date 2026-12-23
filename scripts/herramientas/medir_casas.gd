extends SceneTree
## Mide sin juego (headless) los detalles de las casas de unos cuadros: instancias
## por tipo, triángulos que suman y ms de cálculo por cuadro (docs/casas.md).
##   godot --headless --path . --script res://scripts/herramientas/medir_casas.gd -- c_0_0 c_24_-7 …
## Además arma una escena con la malla del cuadro y sus detalles en
## /tmp/medir_casas_<cuadro>.scn si se pasa --escena (para verla en el editor).

func _init() -> void:
	var det := DetallesCasas.new()
	det.config = load("res://recursos/casas/config_detalles_casas.tres")
	det.preparar_datos()
	var tris := {}
	for tipo: String in KitCasas.TIPOS:
		var m := KitCasas.malla(tipo)
		tris[tipo] = m.surface_get_array_len(0) / 3
	print("triángulos por pieza: ", tris)
	var args := OS.get_cmdline_user_args()
	for a in args:
		if not a.begins_with("c_"):
			continue
		var partes := a.trim_prefix("c_").split("_")
		var k := Vector2i(int(partes[0]), int(partes[1]))
		var alturas := {}
		if Relieve.activo():
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					var h := Relieve.cuadro(k + Vector2i(dx, dz))
					if not h.is_empty():
						alturas[Vector2i(dx, dz)] = h
		var r := det.calcular_ya(k, "res://mapa/intermedio/c_%d_%d.json" % [k.x, k.y], alturas)
		var por_tipo := {}
		var total_i := 0
		var total_t := 0
		var bytes := 0
		for cel: Vector2i in r["celdas"]:
			for tipo: String in r["celdas"][cel]:
				var n: int = (r["celdas"][cel][tipo] as PackedFloat32Array).size() / DetallesCasas.FLOTANTES
				por_tipo[tipo] = int(por_tipo.get(tipo, 0)) + n
				total_i += n
				total_t += n * int(tris[tipo])
				bytes += n * DetallesCasas.FLOTANTES * 4
		print("%s: %.1f ms, %d instancias, %d triángulos, %.0f KB en memoria | %s" % [a, r["ms"], total_i, total_t, bytes / 1024.0, por_tipo])
	det.free()
	quit()
