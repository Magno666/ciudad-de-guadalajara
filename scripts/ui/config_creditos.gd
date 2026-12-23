class_name ConfigCreditos
extends Resource
## Parámetros de la pestaña de Créditos (solo los créditos obligatorios por
## licencia; en el juego NO hay aviso de fuentes de datos en pantalla).
## Se editan en recursos/config_creditos.tres, no en el código.
## Los tamaños van como fracción del alto de la ventana para que se lean
## igual en una PC que en un celular de alta densidad.

@export_group("Textos")
## Texto junto al botón «Créditos» abajo; vacío = solo el botón (decisión de
## Autor: nada de fuentes de datos en pantalla, solo la pestaña Créditos).
@export var texto_aviso: String = ""
@export var texto_boton: String = "Créditos"
@export var titulo: String = "Créditos"
@export var texto_cerrar: String = "Cerrar"
## Solo lo obligatorio por licencia (la lista completa de assets es
## recursos/CREDITOS.md, para el repo).
@export_file("*.md") var ruta_creditos: String = "res://recursos/CREDITOS_JUEGO.md"
## Se muestra si el .md no viene en la exportación (la atribución ODbL nunca debe faltar).
@export_multiline var texto_respaldo: String = "Datos del mapa © colaboradores de OpenStreetMap (ODbL 1.0). Relieve: Copernicus WorldDEM-30 © DLR e.V. 2010-2014 y © Airbus Defence and Space GmbH 2014-2018, COPERNICUS (UE y ESA). Edificios: Google Open Buildings (CC BY 4.0) y Microsoft (ODbL 1.0). Fuente: INEGI. Carros de Daniel Zhabotinsky (CC BY 4.0). Godot Engine (MIT)."

@export_group("Tamaños (fracción del alto de la ventana)")
@export_range(0.005, 0.1, 0.001) var letra_aviso: float = 0.022
@export_range(0.005, 0.1, 0.001) var letra_pantalla: float = 0.03
@export_range(0.005, 0.15, 0.001) var letra_titulo: float = 0.05
@export_range(0.0, 0.2, 0.001) var margen_aviso: float = 0.012
@export_range(0.0, 0.3, 0.001) var margen_pantalla: float = 0.06
@export var letra_minima_px: int = 12

@export_group("Colores")
@export var color_aviso: Color = Color(1, 1, 1, 0.85)
@export var color_contorno_aviso: Color = Color(0, 0, 0, 0.7)
@export var contorno_aviso_px: int = 3
@export var color_fondo: Color = Color(0, 0, 0, 0.6)
@export var color_panel: Color = Color(0.08, 0.09, 0.11, 0.95)
