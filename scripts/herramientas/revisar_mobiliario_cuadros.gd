extends SceneTree
## Revisa si los cuadros del mapa traen las MultiMesh del mobiliario (Mob_*)
## en cero (transformaciones con determinante 0: cuadros guardados con
## --headless, ver docs/colisiones.md). Correr CON ventana (xvfb): en headless
## el servidor de render no guarda los búferes y todo saldría en cero.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script \
##     res://scripts/herramientas/revisar_mobiliario_cuadros.gd -- --lista=/ruta/lista.txt
## --dir=/otra/carpeta (opcional, por omisión res://mapa/cuadros).
## lista.txt: un nombre de cuadro por línea (c_0_0). Imprime por cuadro:
##   MOB <cuadro> multimesh=<n> instancias=<n> en_cero=<n>  y un resumen.

func _initialize() -> void:
	var lista := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lista="):
			lista = a.trim_prefix("--lista=")
		elif a.begins_with("--dir="):
			carpeta = a.trim_prefix("--dir=")
	_correr.call_deferred(lista)


var carpeta := "res://mapa/cuadros"


func _correr(lista: String) -> void:
	var malos := 0
	var total := 0
	for linea in FileAccess.get_file_as_string(lista).split("\n", false):
		var ruta := carpeta.path_join("%s.scn" % linea.strip_edges().get_basename())
		var ps: PackedScene = load(ruta)
		if ps == null:
			print("MOB %s sin_escena" % linea)
			continue
		var raiz := ps.instantiate()
		var n_mm := 0
		var inst := 0
		var cero := 0
		for nodo in raiz.find_children("Mob_*", "MultiMeshInstance3D", true, false):
			var mm := (nodo as MultiMeshInstance3D).multimesh
			if mm == null:
				continue
			n_mm += 1
			for i in mm.instance_count:
				inst += 1
				if absf(mm.get_instance_transform(i).basis.determinant()) < 1e-9:
					cero += 1
		total += 1
		if cero > 0:
			malos += 1
		print("MOB %s multimesh=%d instancias=%d en_cero=%d" % [linea.get_basename(), n_mm, inst, cero])
		raiz.free()
	print("MOB_RESUMEN cuadros=%d con_ceros=%d" % [total, malos])
	quit()
