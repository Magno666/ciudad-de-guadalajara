class_name ConfigEconomia
extends Resource
## Todos los números de la economía (recursos/economia/config_economia.tres):
## tiendas, precios, mejoras, ropa, gimnasio, fonda, guaridas y sobornos.

@export_group("Tiendas del mapa")
@export var giros: Array[GiroTienda] = []
## Lugares fijos extra (p. ej. una agencia cerca del Centro).
@export var lugares_fijos: Array[LugarEconomia] = []
@export var radio_pie: float = 3.0               ## m de la puerta para el aviso a pie
@export var radio_carro: float = 8.0             ## m en carro (taller/agencia)
@export var salida_puerta: float = 1.4           ## m que se separa el punto de la fachada (banqueta)
@export var radio_letreros: float = 70.0         ## letreros flotantes a menos de esto
@export var max_letreros: int = 10
@export var tamano_letrero: float = 0.008       ## pixel_size de los letreros (m por pixel de letra)
@export var altura_letrero: float = 3.6
@export var segundos_busqueda: float = 0.2       ## cada cuánto se busca la tienda cercana
@export var cuadros_por_vuelta: int = 1          ## cuadros nuevos indexados por frame

@export_group("Agencia de autos")
@export var carros_venta: PackedStringArray = PackedStringArray(["compacto", "sedan", "taxi", "pickup", "combi"])
@export var nombres_carros: Dictionary = {"compacto": "Compacto", "sedan": "Sedán", "taxi": "Taxi", "pickup": "Pickup", "combi": "Combi"}
@export var precios_carros: Dictionary = {"compacto": 9000, "sedan": 14000, "taxi": 12000, "pickup": 18000, "combi": 22000}
@export var distancia_calle: float = 4.5         ## m de la puerta a donde aparece el carro
@export var separacion_estacionados: float = 6.5 ## m entre carros en la guarida
@export var radio_sacar_carros: float = 160.0    ## tus carros salen en la guarida si estás a menos de esto
@export var radio_guardar_carros: float = 450.0  ## tu carro abandonado más lejos que esto regresa a la guarida
@export var archivo_garaje: String = "user://garaje.cfg"
@export var archivo_jugador: String = "user://economia.cfg"

@export_group("Pintura (agencia y taller)")
@export var colores_pintura: PackedColorArray = PackedColorArray([
	Color(0.75, 0.1, 0.1), Color(0.1, 0.25, 0.6), Color(0.9, 0.9, 0.88), Color(0.12, 0.12, 0.13),
	Color(0.55, 0.57, 0.6), Color(0.15, 0.45, 0.25), Color(0.85, 0.65, 0.15), Color(0.95, 0.4, 0.6)])
@export var nombres_pintura: PackedStringArray = PackedStringArray(
	["Rojo tapatío", "Azul marino", "Blanco", "Negro", "Gris ratón", "Verde botella", "Amarillo taxi", "Rosa mexicano"])
@export var precio_pintura: int = 600

@export_group("Taller (3 niveles; índice 0 = de fábrica)")
@export var precios_motor: PackedInt32Array = PackedInt32Array([0, 2500, 5000, 9000])
@export var precios_frenos: PackedInt32Array = PackedInt32Array([0, 1500, 3000, 5500])
@export var precios_suspension: PackedInt32Array = PackedInt32Array([0, 1500, 3000, 5500])
@export var motor_aceleracion: PackedFloat32Array = PackedFloat32Array([1.0, 1.12, 1.25, 1.4])
@export var motor_velocidad: PackedFloat32Array = PackedFloat32Array([1.0, 1.06, 1.12, 1.2])
@export var frenos_mult: PackedFloat32Array = PackedFloat32Array([1.0, 1.15, 1.3, 1.5])
@export var suspension_agarre: PackedFloat32Array = PackedFloat32Array([1.0, 1.06, 1.12, 1.2])
@export var suspension_dureza: PackedFloat32Array = PackedFloat32Array([1.0, 1.08, 1.16, 1.25])
@export var nombres_nivel: PackedStringArray = PackedStringArray(["De fábrica", "Calle", "Deportivo", "Arrancón"])

@export_group("Ropa")
@export var piezas_ropa: PackedStringArray = PackedStringArray(["camiseta", "short", "tela_sombra", "marino"])
@export var nombres_piezas: PackedStringArray = PackedStringArray(["Playera", "Short", "Tenis", "Número"])
@export var colores_ropa: PackedColorArray = PackedColorArray([
	Color("1e1f24"), Color("eee9d9"), Color("b8322a"), Color("1f4fa0"), Color("2e7d3a"),
	Color("e0b030"), Color("6b2a8c"), Color("e8771e"), Color("c85a8a")])
@export var nombres_colores_ropa: PackedStringArray = PackedStringArray(
	["Negro", "Hueso", "Rojo", "Azul", "Verde", "Amarillo", "Morado", "Naranja", "Rosa"])
@export var precio_ropa: int = 250

@export_group("Gimnasio")
@export var stats: PackedStringArray = PackedStringArray(["resistencia", "genetica_alemana"])
@export var nombres_stats: PackedStringArray = PackedStringArray(["Resistencia", "Genética alemana"])
@export var descripcion_stats: PackedStringArray = PackedStringArray(
	["Más tiempo corriendo.", "Más fuerza para los golpes (cuando haya combate)."])
@export var precio_sesion: int = 150
@export var subida_por_sesion: int = 5           ## puntos (0–stat_max)
@export var stat_max: int = 100

@export_group("Fonda / puesto de tacos")
@export var platillos: PackedStringArray = PackedStringArray(["Orden de tacos de pastor", "Torta ahogada", "Plato de birria", "Agua de horchata"])
@export var precios_platillos: PackedInt32Array = PackedInt32Array([60, 55, 90, 25])
@export var energia_platillos: PackedInt32Array = PackedInt32Array([25, 30, 45, 10])

@export_group("Guaridas")
@export var guaridas: Array[LugarEconomia] = []
@export var color_guarida_venta: Color = Color(0.3, 0.95, 0.4, 0.35)
@export var color_guarida_tuya: Color = Color(0.2, 1.0, 0.5, 0.6)
@export var alto_columna: float = 40.0
@export var radio_columna: float = 1.2
## Al arrancar el juego (sin pruebas) apareces en tu guarida activa.
@export var aparecer_en_guarida: bool = true

@export_group("Soborno")
@export var sobornos: Array[LugarEconomia] = []
@export var precio_por_estrella: int = 800
## Quitar todas de golpe cuesta esto × estrellas × precio_por_estrella.
@export var factor_todas: float = 0.9
@export var color_licenciado: Color = Color(0.25, 0.27, 0.32)

@export_group("UI")
@export var tecla: Key = KEY_E
@export var boton_control: JoyButton = JOY_BUTTON_X
@export var color_panel: Color = Color(0.08, 0.09, 0.11, 0.95)
@export var color_titulo: Color = Color(0.95, 0.85, 0.45)
@export var color_precio: Color = Color(0.55, 0.95, 0.45)
@export var color_caro: Color = Color(1.0, 0.45, 0.4)
@export var letra: float = 0.03                  ## fracción del alto de la ventana
@export var alto_lista: float = 0.55             ## la lista del menú hace scroll pasando esta fracción del alto
@export var escala_tiempo_menu: float = 0.0      ## 0 = pausa; >0 = cámara lenta mientras compras
@export var segundos_aviso: float = 2.5
## Pista bajo la lista. En el cel (sin teclado: no hay Enter ni Esc) se toca
## la opción y un botón hace lo de Esc.
@export var pista_menu := "Enter / clic: elegir   ·   Esc: %s"
@export var pista_menu_tactil := "Toca una opción"
@export var texto_volver := "volver"
@export var texto_salir := "salir"
@export var boton_volver_tactil := "Volver"
@export var boton_salir_tactil := "Salir"
