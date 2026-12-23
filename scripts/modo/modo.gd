extends Node
## Autoload "Modo": el modo de juego actual = el DLC que se eligió en el menú
## para comenzar (Historias Tapatías, Modo libre; a futuro
## Guerra de pandillas, Zombies…). Cada mecánica consulta:
##     if not Modo.tiene("economia"): return
## Los modos se definen en recursos/modos/modos.tres (ConfigModo + ListaModos).
## Se guarda en user://modo.cfg. Cambiar de modo recarga la escena para que
## ningún módulo del modo anterior se quede prendido; lo propio de cada modo
## (NPC, misiones, peatones, ropa del jugador…) lo pone scripts/modo/aplicar_modo.gd.
##
## Cómo se elige, de más fuerte a más débil:
##   --dlc=historias | --dlc=fama (o el id) en los argumentos de usuario;
##   ?dlc=historias | ?dlc=fama en la URL (web, vía JavaScriptBridge);
##   el menú para comenzar (scripts/ui/menu_dlc.gd, después del título);
##   lo guardado en user://modo.cfg; `por_defecto`.
## Con la feature de exportación "publico" los modos `privado` están bloqueados.

signal modo_cambiado(modo: ConfigModo)

const RUTA_LISTA := "res://recursos/modos/modos.tres"

var lista: ListaModos
var actual: ConfigModo
## Ya se eligió (menú, URL o argumento): el título y el menú no vuelven a salir
## al recargar la escena.
var comenzado := false
## Se eligió por la URL o por argumento: el título sale, pero sin menú.
var elegido_fuera := false


func _enter_tree() -> void:
	iniciar()


## Carga la lista y decide el modo (una sola vez). Público porque la escena
## principal se instancia (y Mundo aplica el modo, ver aplicar_modo.gd) antes de
## que los autoloads entren al árbol.
func iniciar() -> void:
	if lista != null:
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	lista = load(RUTA_LISTA)
	var id := lista.por_defecto
	var c := ConfigFile.new()
	if c.load(lista.archivo) == OK:
		id = str(c.get_value("modo", "actual", id))
	actual = buscar(id)
	if actual == null or not se_puede(actual):
		actual = _arranque()
	var pedido := _pedido_fuera()
	if pedido != "":
		var m := buscar(pedido)
		if m and se_puede(m):
			actual = m
			elegido_fuera = true
		else:
			push_warning("Modo: «%s» no existe o está bloqueado aquí" % pedido)


## ¿El modo actual prende este módulo? Sin modo cargado, todo prendido (escenas de prueba).
func tiene(modulo: String) -> bool:
	return actual == null or actual.modulos.has(modulo)


## Busca por id o por alias (historias, fama).
func buscar(id: String) -> ConfigModo:
	for m in lista.modos:
		if m.id == id or (m.alias != "" and m.alias == id):
			return m
	return null


func modos() -> Array[ConfigModo]:
	return lista.modos


## Los que salen como tarjeta en el menú para comenzar.
func modos_menu() -> Array[ConfigModo]:
	var r: Array[ConfigModo] = []
	for m in lista.modos:
		if m.en_menu:
			r.append(m)
	return r


## ¿Es la versión pública (feature de exportación "publico")? En pruebas se
## simula con --simular-publico.
func es_publico() -> bool:
	return OS.has_feature(lista.feature_publico) or OS.get_cmdline_user_args().has("--simular-publico")


## ¿Está bloqueado por ser privado en la versión pública?
func bloqueado(m: ConfigModo) -> bool:
	return m.privado and es_publico()


## ¿Se puede jugar aquí? (disponible y no bloqueado).
func se_puede(m: ConfigModo) -> bool:
	return m != null and m.disponible and not bloqueado(m)


## Leyenda para un modo que no se puede elegir ("Próximamente", "Capítulo privado").
func leyenda(m: ConfigModo) -> String:
	return lista.leyenda_privado if bloqueado(m) else m.leyenda


## Cambia de modo (solo a uno que se pueda), lo guarda y recarga la escena.
func elegir(id: String) -> bool:
	var m := buscar(id)
	if not se_puede(m):
		return false
	comenzado = true
	if m == actual:
		return true
	actual = m
	var c := ConfigFile.new()
	c.set_value("modo", "actual", m.id)
	c.save(lista.archivo)
	modo_cambiado.emit(m)
	get_tree().paused = false
	get_tree().reload_current_scene()
	return true


func _arranque() -> ConfigModo:
	var m := buscar(lista.por_defecto_publico if es_publico() else lista.por_defecto)
	if se_puede(m):
		return m
	for otro in lista.modos:
		if se_puede(otro):
			return otro
	return null


## --dlc=… en los argumentos o ?dlc=… en la URL (web). "" = nada pedido.
func _pedido_fuera() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dlc="):
			return a.trim_prefix("--dlc=")
	if OS.has_feature("web") and ClassDB.class_exists("JavaScriptBridge"):
		var js := "(new URLSearchParams(window.location.search).get(%s) || '')" % JSON.stringify(lista.parametro_url)
		var v: Variant = JavaScriptBridge.eval(js, true)
		if v is String:
			return (v as String).strip_edges().to_lower()
	return ""
