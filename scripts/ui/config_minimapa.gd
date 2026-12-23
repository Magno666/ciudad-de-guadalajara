class_name ConfigMinimapa
extends Resource
## Parámetros del minimapa (scripts/ui/minimapa.gd). El recurso del proyecto es
## recursos/ui/config_minimapa.tres.

@export var marco: Texture2D                 ## recursos/ui/marco_minimapa.png (arte propio)
@export var tam := 0.27                      ## lado, fracción del alto de la ventana
@export var margen_izq := 0.02               ## fracción del alto
@export var margen_abajo := 0.065            ## fracción del alto (deja ver la línea de créditos)
@export var resolucion := 256                ## px de la textura donde se dibuja
@export_range(0.3, 0.5) var radio_mascara := 0.43  ## radio visible dentro del marco (fracción del lado)
@export var gira_con_camara := true          ## arriba = hacia donde ve la cámara (el marco gira y su N apunta al norte)

@export_group("Escala")
@export var metros_a_pie := 160.0            ## del centro al borde visible
@export var metros_en_carro := 280.0
@export var suavizado_zoom := 2.0            ## 1/s
@export var intervalo := 0.05                ## s entre redibujos (20 por segundo)

@export_group("Colores")
@export var color_fondo := Color(0.16, 0.18, 0.2, 0.92)
@export var color_edificio := Color(0.33, 0.33, 0.36)
@export var color_calle := Color(0.86, 0.85, 0.8)
@export var color_avenida := Color(0.97, 0.78, 0.38)
@export var color_peatonal := Color(0.62, 0.6, 0.55)
## Tipos de "areas" del mapa → color (las que no estén aquí no se dibujan).
@export var colores_area := {"parque": Color(0.3, 0.5, 0.3), "plaza": Color(0.5, 0.48, 0.44)}
## Tipos de calle que van con color de avenida / de peatonal.
@export var tipos_avenida: PackedStringArray = ["motorway", "motorway_link", "trunk", "trunk_link", "primary", "primary_link", "secondary", "secondary_link"]
@export var tipos_peatonal: PackedStringArray = ["pedestrian", "footway", "service", "living_street", "busway"]
@export var ancho_extra_calle := 2.0         ## m que se le suman al ancho real (que se lean de lejos)

@export_group("Jugador e íconos")
@export var color_jugador := Color(0.98, 0.3, 0.25)
@export var tam_flecha := 0.07               ## fracción del lado
@export var tam_icono := 0.12                ## fracción del lado
@export var iconos_economia := true          ## tiendas, guaridas y Licenciado (Economia.lugares_cerca)
## Tipos de lugar con ícono en el mapa (fondas y ropa hay cientos: solo los
## de `tipos_cercanos`, y esos solo a menos de `metros_cercanos`).
@export var tipos_iconos: PackedStringArray = ["agencia", "taller", "gimnasio", "guarida", "soborno", "tren"]
@export var tipos_cercanos: PackedStringArray = ["fonda", "ropa"]
@export var metros_cercanos := 60.0
@export var max_iconos := 10                 ## los más cercanos
