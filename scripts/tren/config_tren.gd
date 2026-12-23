class_name ConfigTren
extends Resource
## Parámetros del Tren Ligero como viaje rápido (scripts/tren/tren_ligero.gd).
## El recurso del proyecto es recursos/tren/config_tren.tres. Distancias en m,
## tiempos en s. Ver docs/tren_ligero.md.

@export_group("Datos y modo")
## Líneas y estaciones (las genera mapa/tren_ligero/extraer_tren.py desde OSM).
@export_file("*.json") var datos := "res://mapa/tren_ligero/tren_ligero.json"
## Bandera del autoload Modo (Modo.tiene) que prende el tren.
@export var bandera_modo := "tren"
## El pasaje solo se cobra si el modo trae la economía (Modo.tiene(bandera_economia)).
@export var bandera_economia := "economia"

@export_group("Pasaje y reglas")
@export var pasaje: int = 10                    ## $ por viaje (con transbordos incluidos)
## Con estas estrellas de búsqueda o más no te dejan abordar (0 = nunca se bloquea).
@export_range(0, 6) var estrellas_bloqueo: int = 2
@export var texto_bloqueo := "Con la tira encima no te dejan pasar el torniquete"

@export_group("Abordar")
@export var radio_abordar: float = 14.0         ## m al acceso de la estación para el aviso E
@export var tecla: Key = KEY_E
@export var boton_control: JoyButton = JOY_BUTTON_X
@export var prioridad_aviso: int = 3
@export var icono := "tren"                     ## recursos/ui/iconos/<icono>.png

@export_group("Letreros en el mundo")
@export var radio_letreros: float = 450.0       ## se arman los de las estaciones a menos de esto
@export var max_letreros: int = 4               ## los más cercanos (cada uno ~3 draw calls)
@export var alto_poste: float = 4.2
@export var tamano_icono_letrero: float = 1.4   ## m del ícono flotante
@export var pixel_letrero: float = 0.012        ## pixel_size del nombre (m por pixel de letra)
@export var color_poste := Color(0.22, 0.24, 0.27)
@export var distancia_vista_letrero: float = 350.0

@export_group("Viaje")
## El viaje dura segundos_base + segundos_por_km × km (tope segundos_max), y
## además lo que tarde en cargar la ciudad del destino (tope espera_carga_max).
@export var segundos_base: float = 4.0
@export var segundos_por_km: float = 0.35
@export var segundos_max: float = 11.0
@export var espera_carga_max: float = 30.0
## En la web los cuadros y el relieve del destino llegan por HTTP (~1 min la primera vez).
@export var espera_carga_max_web: float = 150.0
@export var fundido: float = 0.6                ## s del fundido a negro al entrar/salir
@export var velocidad_escena: float = 24.0      ## m/s del tren en la escena del viaje
@export var segundos_por_toma: float = 3.2      ## cada cuánto cambia la cámara
## Velocidad promedio real (km/h) para el "tiempo de viaje" que se muestra.
@export var km_h_real: float = 30.0
@export var minutos_transbordo: float = 4.0
@export var escena_tren: PackedScene

@export_group("Llegada")
@export var radio_banqueta: float = 60.0        ## busca banqueta a menos de esto del acceso
@export var alto_aparicion: float = 0.4         ## m sobre el piso encontrado
@export var separacion_letrero: float = 2.5     ## m a lo largo de la banqueta, para no aparecer en el poste

@export_group("Menú y textos")
## Look del menú: se reusa MenuTienda (scripts/economia/menu_tienda.gd) con estos colores.
@export var config_menu: ConfigEconomia
@export var color_letrero := Color(1, 1, 1)
@export var letra_viaje: float = 0.034          ## fracción del alto de la ventana

@export_group("Tren pasando (opcional)")
## Un tren que va y viene por el tramo a nivel de calle más cercano (1 modelo +
## losa con rieles, ~3 draw calls), solo donde una caja de su tamaño no choca
## con la ciudad. APAGADO: el trazo de OSM de la L1 en Colón cae entre muros y
## árboles del mapa generado y casi nunca queda un tramo libre (ver docs).
@export var tren_pasando := false
@export var radio_tren_pasando: float = 700.0
@export var velocidad_tren_pasando: float = 12.0
@export var largo_min_tramo: float = 250.0
## Líneas donde pasa: la 1 va a nivel de calle en Colón y Federalismo Norte; la
## 4 es viaducto aunque OSM no lo marque en todos los tramos (iría por las casas).
@export var lineas_tren_pasando: PackedStringArray = ["L1"]
## m a cada lado de la vía que deben estar libres de muros (si no, ahí no pasa)
@export var holgura_tren_pasando: float = 1.8
@export var alto_vias: float = 0.3                ## m sobre el relieve (arriba de la calle y el camellón)
