class_name ConfigMenuDlc
extends Resource
## Parámetros del menú para comenzar (scripts/ui/menu_dlc.gd):
## recursos/ui/config_menu_dlc.tres. Tamaños en fracción del alto de la ventana.

@export_group("Entradas")
## Modos (id de recursos/modos/*.tres) que salen en el menú, en este orden. Los
## que no se puedan jugar (disponible = false, o privados en la versión
## pública) salen grises con candado y su leyenda ("Próximamente").
@export var modos: PackedStringArray = PackedStringArray(["historias_tapatias", "guerra_pandillas", "zombies"])
## Va antes del nombre de cada modo: "Ciudad de Guadalajara: Historias Tapatías".
@export var prefijo := "Ciudad de Guadalajara: "
## Leyenda de los bloqueados en mayúsculas ("PRÓXIMAMENTE").
@export var leyenda_mayusculas := true
## Tarjetas por renglón.
@export var columnas := 2

@export_group("Textos")
@export var titulo := "Elige tu historia"
@export var ayuda := "Flechas  elegir      ·      Enter / clic / A  comenzar"
## Lo mismo en el cel (sin teclado).
@export var ayuda_tactil := "Toca una historia para comenzar"
## Debajo de la tarjeta del modo que ya está cargado (arranca sin recargar).
@export var texto_ultimo := "Lista para jugar"
## Botón de la pestaña de Créditos (solo los obligatorios por licencia).
@export var texto_creditos := "Créditos"

@export_group("Colores")
@export var velo := Color(0.05, 0.05, 0.09, 0.7)
@export var color_titulo := Color(0.99, 0.95, 0.85)
@export var color_encabezado := Color(0.95, 0.75, 0.42)
@export var color_texto := Color(0.92, 0.9, 0.84)
@export var color_tarjeta := Color(0.12, 0.13, 0.19, 0.94)
@export var color_tarjeta_hover := Color(0.18, 0.19, 0.27, 0.96)
@export var color_bloqueada := Color(0.16, 0.16, 0.18, 0.85)
@export var color_texto_bloqueado := Color(0.6, 0.6, 0.62)
@export var color_contorno := Color(0.06, 0.06, 0.09)

@export_group("Tamaños")
@export var letra_titulo := 0.055
@export var letra_etiqueta := 0.022
@export var letra_prefijo := 0.026
@export var letra_nombre := 0.042
@export var letra_descripcion := 0.022
@export var letra_ayuda := 0.022
@export var letra_minima_px := 12
## Tarjeta: ancho y alto (fracción del alto de la ventana), separación y borde.
@export var ancho_tarjeta := 0.78
@export var alto_tarjeta := 0.3
@export var separacion := 0.03
@export var borde_foco := 5
@export var radio_esquinas := 14

@export_group("Animación")
@export var segundos_entrada := 0.35
@export var segundos_fundido := 0.6
