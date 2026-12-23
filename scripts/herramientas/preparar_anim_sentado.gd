extends SceneTree
## Arma recursos/interacciones/anim_sentado.res: la biblioteca de animaciones
## para sentarse en bancas (scripts/interacciones/). Usa las de la Universal
## Animation Library 1 de Quaternius (CC0) que trae recursos/personajes/fuente/:
##   sentarse ← Sitting_Enter, sentado ← Sitting_Idle_Loop, pararse ← Sitting_Exit
## Mismo "retarget" que scripts/herramientas/preparar_personajes.gd (_limpiar):
## pistas "Esqueleto:<hueso>", solo rotaciones y la posición de la pelvis
## escalada a los cuerpos de MakeHuman (sin raíz ni dedos). La escala de la
## pelvis se saca de la biblioteca común (animaciones.res, "manejar" contra
## Driving_Loop), así no hace falta rehacer los cuerpos.
## Va aparte de animaciones.res para no tocar el árbol compartido de Personaje.
##   godot --headless --path . --script res://scripts/herramientas/preparar_anim_sentado.gd

const FUENTE := "res://recursos/personajes/fuente/UAL1_Standard.glb"
const COMUN := "res://recursos/personajes/animaciones.res"
const SALIDA := "res://recursos/interacciones/anim_sentado.res"
const ANIMS := [["sentarse", "Sitting_Enter", false], ["sentado", "Sitting_Idle_Loop", true], ["pararse", "Sitting_Exit", false]]


func _init() -> void:
	var doc := GLTFDocument.new()
	var est := GLTFState.new()
	var e := doc.append_from_file(ProjectSettings.globalize_path(FUENTE), est)
	assert(e == OK, "no cargó " + FUENTE)
	var esc := doc.generate_scene(est)
	var sk: Skeleton3D = esc.find_children("*", "Skeleton3D", true, false)[0]
	var ap: AnimationPlayer = esc.find_children("*", "AnimationPlayer", true, false)[0]
	var comun: AnimationLibrary = load(COMUN)
	var escala := _escala_pelvis(ap.get_animation("Driving_Loop"), comun.get_animation("manejar"))
	print("escala de la pelvis: ", escala)
	var lib := AnimationLibrary.new()
	for a in ANIMS:
		var nueva := _limpiar(ap.get_animation(a[1]), a[2], sk, escala)
		lib.add_animation(a[0], nueva)
		var i := nueva.find_track(NodePath("Esqueleto:pelvis"), Animation.TYPE_POSITION_3D)
		print("  %s: %.2f s, %d pistas, pelvis %s → %s" % [a[0], nueva.length, nueva.get_track_count(),
			nueva.position_track_interpolate(i, 0.0), nueva.position_track_interpolate(i, nueva.length)])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SALIDA.get_base_dir()))
	ResourceSaver.save(lib, SALIDA, ResourceSaver.FLAG_COMPRESS)
	esc.free()
	print("listo: ", SALIDA)
	quit()


static func _escala_pelvis(cruda: Animation, hecha: Animation) -> float:
	var a := Vector3.ZERO
	for t in cruda.get_track_count():
		if cruda.track_get_type(t) == Animation.TYPE_POSITION_3D and \
				String(cruda.track_get_path(t).get_concatenated_subnames()) == "pelvis":
			a = cruda.position_track_interpolate(t, 0.0)
	var i := hecha.find_track(NodePath("Esqueleto:pelvis"), Animation.TYPE_POSITION_3D)
	var b := hecha.position_track_interpolate(i, 0.0)
	return b.length() / a.length() if a.length() > 0.001 else 1.0


static func _es_dedo(hueso: String) -> bool:
	for d in ["index", "middle", "ring", "pinky", "thumb"]:
		if hueso.begins_with(d):
			return true
	return false


static func _limpiar(a: Animation, ciclo: bool, sk: Skeleton3D, escala: float) -> Animation:
	var b := Animation.new()
	b.length = a.length
	b.loop_mode = Animation.LOOP_LINEAR if ciclo else Animation.LOOP_NONE
	for t in a.get_track_count():
		var hueso := String(a.track_get_path(t).get_concatenated_subnames())
		var tipo := a.track_get_type(t)
		if hueso == "root" or sk.find_bone(hueso) < 0 or _es_dedo(hueso):
			continue
		if tipo == Animation.TYPE_POSITION_3D and hueso != "pelvis":
			continue
		if tipo != Animation.TYPE_ROTATION_3D and tipo != Animation.TYPE_POSITION_3D:
			continue
		var nt := b.add_track(tipo)
		b.track_set_path(nt, NodePath("Esqueleto:" + hueso))
		b.track_set_interpolation_type(nt, Animation.INTERPOLATION_LINEAR)
		b.track_set_interpolation_loop_wrap(nt, ciclo)
		for k in a.track_get_key_count(t):
			var val: Variant = a.track_get_key_value(t, k)
			if tipo == Animation.TYPE_POSITION_3D:
				val = (val as Vector3) * escala
			b.track_insert_key(nt, a.track_get_key_time(t, k), val)
	return b
