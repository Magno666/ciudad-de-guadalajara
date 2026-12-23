class_name AplicarModo
extends RefCounted
## Pone en Mundo lo propio del modo actual (ConfigModo.contenido → ContenidoModo,
## recursos/modos/contenido_*.tres): ropa del jugador, NPC principal y escenas
## extra, tipos de peatón extra y misiones. Lo llama mundo.gd en
## NOTIFICATION_SCENE_INSTANTIATED: los nodos ya existen pero ninguno corrió
## `_ready`, así todos arrancan ya con lo del modo. Mundo.tscn no depende de
## nada privado: la versión pública (feature "publico") no trae el contenido de
## los modos privados en el .pck.


static func aplicar(mundo: Node, modo: ConfigModo) -> void:
	var c := modo.cargar_contenido() if modo else null
	if c == null:
		if modo and modo.contenido != "":
			push_warning("AplicarModo: no está «%s» (¿versión pública?)" % modo.contenido)
		return
	_ropa_jugador(mundo, c)
	var npc := _extras(mundo, c)
	_peatones(mundo, c)
	_misiones(mundo, c, npc)
	_combate(mundo, c)


static func _ropa_jugador(mundo: Node, c: ContenidoModo) -> void:
	var cuerpo := mundo.get_node_or_null("Jugador/Modelo/Cuerpo")
	if cuerpo == null:
		return
	if c.ropa_jugador:
		cuerpo.set("ropa", c.ropa_jugador)
	if c.variante_jugador != "":
		cuerpo.set("variante", c.variante_jugador)


## Instancia el NPC y las escenas extra antes de «Busqueda» (donde iban fijos en
## Mundo.tscn) y les pasa ciudad/jugador/busqueda/carreras y el NPC.
static func _extras(mundo: Node, c: ContenidoModo) -> Node:
	var antes := mundo.get_node_or_null("Busqueda")
	var npc: Node = c.npc.instantiate() if c.npc else null
	var nuevos: Array[Node] = []
	if npc:
		nuevos.append(npc)
	for escena in c.escenas:
		if escena:
			nuevos.append(escena.instantiate())
	for n in nuevos:
		mundo.add_child(n)
		if antes:
			mundo.move_child(n, antes.get_index())
		for prop in ["ciudad", "jugador", "busqueda", "carreras"]:
			if prop in n and n.get(prop) == null:
				n.set(prop, mundo.get_node_or_null(String(prop).capitalize()))
		if n != npc and "vecino" in n:
			n.set("vecino", npc)
	return npc


static func _peatones(mundo: Node, c: ContenidoModo) -> void:
	var peatones := mundo.get_node_or_null("Peatones")
	if peatones == null or c.tipos_peaton.is_empty():
		return
	var cfg: ConfigPeatones = (peatones.get("config") as ConfigPeatones).duplicate()
	var tipos: Array[TipoPeaton] = c.tipos_peaton.duplicate()  # al principio, en su orden
	tipos.append_array(cfg.tipos)
	cfg.tipos = tipos
	peatones.set("config", cfg)


static func _misiones(mundo: Node, c: ContenidoModo, npc: Node) -> void:
	var misiones := mundo.get_node_or_null("Misiones")
	if misiones == null:
		return
	if "vecino" in misiones:
		misiones.set("vecino", npc)
	var cfg: ConfigMisiones = (misiones.get("config") as ConfigMisiones).duplicate()
	var lista: Array[Mision] = cfg.misiones.duplicate()
	lista.append_array(c.misiones)
	cfg.misiones = lista
	var colores: Dictionary = cfg.colores_hablantes.duplicate()
	colores.merge(c.colores_hablantes, true)
	if npc and "nombre_visible" in npc and str(npc.get("nombre_visible")) != "":
		colores[str(npc.get("nombre_visible"))] = c.color_npc
	cfg.colores_hablantes = colores
	if not c.critico_frases.is_empty():
		cfg.critico_frases = c.critico_frases
	misiones.set("config", cfg)


## Letreros de muerte/arresto, frases y hospitales propios del modo
## (ContenidoModo.combate: {propiedad de ConfigCombate: valor}).
static func _combate(mundo: Node, c: ContenidoModo) -> void:
	var combate := mundo.get_node_or_null("Combate")
	if combate == null or c.combate.is_empty() or not "config" in combate or combate.get("config") == null:
		return
	var cfg: Resource = (combate.get("config") as Resource).duplicate()
	for k in c.combate:
		if String(k) in cfg:
			cfg.set(String(k), c.combate[k])
		else:
			push_warning("AplicarModo: ConfigCombate no tiene «%s»" % k)
	combate.set("config", cfg)
