class_name ContenidoModo
extends Resource
## Lo propio de un modo/DLC (recursos/modos/contenido_*.tres), que aplica
## scripts/modo/aplicar_modo.gd al instanciar Mundo. El ConfigModo lo apunta por
## ruta (ConfigModo.contenido) para que el de un modo privado pueda quedarse
## fuera del .pck público (preset "Web publico", herramientas/preset_publico.py).

## Ropa del jugador (cuerpo de MakeHuman + colores). Vacío = la de siempre de
## cuerpo_jugador.gd (uniforme del Vecino).
@export var ropa_jugador: RopaPersonaje
## Cuerpo del jugador (recursos/personajes/cuerpo_<variante>.scn) si no lo da
## `ropa_jugador`. La config común usa uno público (policia) por si falta.
@export var variante_jugador: String = ""
## NPC principal del modo: Misiones y las escenas extra con propiedad
## `vecino` lo reciben.
@export var npc: PackedScene
## Color de su nombre en los diálogos (si el NPC tiene `nombre_visible`).
@export var color_npc := Color(1, 0.8, 0.25)
## Escenas extra (mecánicas propias del modo), se instancian en Mundo.
@export var escenas: Array[PackedScene] = []
## Tipos de peatón que se agregan (al principio) al reparto de la config común.
@export var tipos_peaton: Array[TipoPeaton] = []
## Frases de los criticos de las misiones (vacío = las genéricas de
## config_misiones.tres).
@export var critico_frases: PackedStringArray = PackedStringArray()
## Cambios de este modo a ConfigCombate (recursos/combate/config_combate.tres,
## que es la genérica y seria): {propiedad: valor}, p. ej. texto_muerte,
## imagen_muerte, frases_muerte, color_muerte, texto_arresto, color_arresto,
## frase_arresto, hospitales_nombres. Vacío = la común tal cual.
@export var combate: Dictionary = {}
## Misiones de este modo.
@export var misiones: Array[Mision] = []
## Colores de los nombres en los diálogos de sus misiones.
@export var colores_hablantes: Dictionary = {}
## Estaciones de radio propias con su logo, en esta posición de la vuelta.
@export var radio_estaciones: Array[EstacionRadio] = []
@export var radio_logos: Array[Texture2D] = []
@export var radio_posicion: int = 2
## Marcador de arriba a la derecha: {fama}, {seguidores}, {dinero}.
@export var marcador: String = "Seguidores {seguidores}   ·   ${dinero}"
## Rangos bajo el marcador (null = sin rangos).
@export var rangos: RangosFama
