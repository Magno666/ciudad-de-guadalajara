class_name ConfigCarro
extends Resource
## Parámetros de un tipo de carro (manejo arcade + cámara). Se editan en
## recursos/vehiculos/config_<tipo>.tres, no en el código.
## Velocidades en km/h (más fáciles de afinar); empujes en m/s² (se multiplican
## por la masa, así un carro pesado arranca parecido); ángulos en grados.

@export_group("Motor y frenos")
@export var masa_kg: float = 1200.0              ## si el modelo trae meta "masa_kg", manda el modelo
@export var aceleracion: float = 7.5             ## m/s² de empuje al arrancar (se reparte entre las llantas de tracción × masa)
@export var velocidad_max_kmh: float = 110.0
@export var velocidad_reversa_kmh: float = 28.0
@export var aceleracion_reversa: float = 4.0     ## m/s²
@export var freno: float = 50.0                  ## "brake" de VehicleBody3D por tonelada al frenar
@export var freno_motor: float = 3.0             ## por tonelada, frenado suave al soltar el acelerador
@export var freno_mano: float = 20.0             ## por tonelada, solo llantas traseras
@export var traccion_delantera: bool = false     ## false = tracción trasera

@export_group("Dirección")
@export var giro_max_bajo: float = 34.0          ## grados de volante parado / lento
@export var aceleracion_lateral_max: float = 16.0 ## m/s²: a más velocidad, menos volante para no pasarse de esto (≈1.3 g, arcade)
@export var giro_min: float = 3.0                ## grados: nunca menos que esto, aun a tope
@export var rapidez_volante: float = 2.5         ## rad/s al girar el volante
@export var rapidez_regreso: float = 5.0         ## rad/s al soltarlo (regresa al centro)

@export_group("Llantas y suspensión")
@export var agarre: float = 2.0                  ## friction_slip de las 4 llantas
@export var agarre_trasero_freno_mano: float = 1.1  ## friction_slip trasero con freno de mano (derrape)
@export var influencia_volcadura: float = 0.05   ## roll_influence (bajo = casi no se ladea)
@export var suspension_recorrido: float = 0.22   ## suspension_travel (m)
@export var suspension_reposo: float = 0.18      ## wheel_rest_length (m)
@export var suspension_dureza: float = 45.0
@export var suspension_fuerza_max: float = 30000.0
@export var amortiguo_compresion: float = 2.2
@export var amortiguo_rebote: float = 2.8
## Moto / bici (modelo con solo Rueda_DI y Rueda_TI): separación (m) entre las
## dos llantas de física que van en cada eje (la malla se ve al centro).
@export var ancho_dos_ruedas: float = 0.5

@export_group("Estabilidad (que no vuele ni se voltee)")
@export var arrastre: float = 0.02              ## linear_damp (el de Godot por defecto, 0.1, frena de más)
@export var arrastre_giro: float = 0.5           ## angular_damp
@export var centro_masa_y: float = 0.25          ## m sobre el piso; bajo = estable
@export var altura_libre: float = 0.36           ## la colisión de la carrocería empieza aquí (pasa banquetas de 0.26)
@export var fuerza_abajo: float = 4.0            ## N por (m/s)² empujando al piso (agarre a alta velocidad)
@export var amortiguo_ladeo: float = 6.0         ## frena giros de volcadura (rad/s → torque)
@export var inclinacion_max: float = 25.0        ## grados; más allá se endereza con fuerza
@export var fuerza_enderezar: float = 30.0       ## torque (×masa) por radián de más
@export var segundos_para_enderezar: float = 1.5 ## volteado y quieto este tiempo → se endereza solo

@export_group("Cámara de manejo")
@export var camara_distancia: float = 5.2
@export var camara_distancia_extra: float = 1.5  ## se aleja hasta esto a velocidad máxima
@export var camara_altura: float = 2.5
@export var camara_mira_altura: float = 1.1      ## a qué altura del carro mira
@export var camara_suavizado: float = 6.0        ## qué tan rápido alcanza su lugar (1/s)
@export var camara_fov: float = 70.0
@export var camara_fov_extra: float = 6.0        ## fov extra a velocidad máxima
@export var camara_regreso_seg: float = 1.5      ## tras mover la cámara a mano, regresa atrás después de esto
@export var sensibilidad_mouse: float = 0.003
@export var sensibilidad_stick: float = 3.0

@export_group("Subir y bajar")
@export var distancia_subir: float = 3.0         ## m desde el jugador al carro
@export var margen_bajar: float = 0.6            ## m de separación del costado al bajarse

@export_group("Pintura")
@export var pintura_aleatoria: bool = true
@export var colores: PackedColorArray = PackedColorArray([
	Color(0.75, 0.1, 0.1), Color(0.1, 0.25, 0.6), Color(0.9, 0.9, 0.88), Color(0.12, 0.12, 0.13),
	Color(0.55, 0.57, 0.6), Color(0.15, 0.45, 0.25), Color(0.85, 0.65, 0.15), Color(0.45, 0.2, 0.15),
])
