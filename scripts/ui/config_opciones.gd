class_name ConfigOpciones
extends Resource
## Textos, tamaños y colores del menú de opciones (escenas/ui/Opciones.tscn).
## Se editan en recursos/config_opciones.tres. Tamaños = fracción del alto de la
## ventana (se lee igual en PC que en celular).

@export_group("Textos")
@export var texto_boton: String = "Opciones"
@export var titulo: String = "Opciones"
@export var texto_calidad: String = "Calidad / distancia de vista"
@export var texto_cerrar: String = "Cerrar"
## %d cuadros por lado, %d m de neblina, %s sombras, %d km de silueta.
@export var formato_detalle: String = "Ciudad cargada: %d×%d cuadros de 250 m · neblina desde %d m · sombras: %s · silueta hasta %s"
@export var texto_si: String = "sí"
@export var texto_no: String = "no"
@export var texto_sin_silueta: String = "sin silueta"
@export var texto_volumen: String = "Volumen"
@export var texto_volumen_general: String = "General"
@export var texto_volumen_efectos: String = "Efectos"
@export var texto_volumen_radio: String = "Radio"
@export var texto_modo: String = "Modo de juego"
## Modo deshabilitado: %s nombre, %s leyenda ("Próximamente").
@export var formato_modo_no_disponible: String = "%s · %s"

@export_group("Tamaños (fracción del alto de la ventana)")
@export_range(0.005, 0.1, 0.001) var letra: float = 0.032
@export_range(0.005, 0.15, 0.001) var letra_titulo: float = 0.05
@export_range(0.005, 0.1, 0.001) var letra_detalle: float = 0.024
## Ancho del panel como fracción del ancho de la ventana.
@export_range(0.2, 1.0, 0.01) var ancho_panel: float = 0.6
## Alto máximo del panel (fracción del alto de la ventana); si el contenido no
## cabe (celular acostado), el panel se recorre con el dedo o la rueda.
@export_range(0.3, 1.0, 0.01) var alto_max_panel: float = 0.94
@export_range(0.0, 0.2, 0.001) var margen: float = 0.03
@export var letra_minima_px: int = 12

@export_group("Colores")
@export var color_fondo: Color = Color(0, 0, 0, 0.6)
@export var color_panel: Color = Color(0.08, 0.09, 0.11, 0.95)
@export var color_detalle: Color = Color(0.72, 0.75, 0.8, 1)
@export var color_boton: Color = Color(0.2, 0.22, 0.26, 1)
@export var color_boton_hover: Color = Color(0.28, 0.3, 0.35, 1)
## Calidad elegida ahora.
@export var color_seleccion: Color = Color(0.85, 0.55, 0.15, 1)
@export var color_foco: Color = Color(1, 1, 1, 0.9)
@export var color_boton_deshabilitado: Color = Color(0.14, 0.15, 0.17, 1)
@export var color_texto_deshabilitado: Color = Color(0.5, 0.52, 0.56, 1)
