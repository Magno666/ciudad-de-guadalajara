class_name ConfigJugador
extends Resource
## Parámetros del muñeco y su cámara en 3ra persona. Se editan en
## recursos/config_jugador.tres, no en el código.

@export_group("Movimiento")
@export var velocidad_caminar: float = 3.0       ## m/s (paso normal ~1.4, de juego algo más)
@export var velocidad_correr: float = 6.5        ## m/s
@export var aceleracion: float = 18.0            ## m/s² al arrancar
@export var frenado: float = 24.0                ## m/s² al soltar
@export var fuerza_salto: float = 4.5            ## m/s hacia arriba
@export var multiplicador_gravedad: float = 1.6  ## >1 = salto menos flotado
@export var giro_modelo: float = 12.0            ## qué tan rápido voltea el cuerpo
@export var altura_escalon: float = 0.35         ## sube banquetas/escalones hasta esta altura (m)
## Qué tan adelante (m) se pone al subir: lo bastante para que el centro de la
## cápsula quede sobre el escalón (con su orilla redonda, si no, se resbala de
## regreso a la calle). ~ el radio de la cápsula (0.35) + un poco.
@export var tanteo_escalon: float = 0.42
@export var escalon_min: float = 0.03            ## menos que esto no es escalón (lo hace solo el deslizar)
## Con esto (m) se pega al piso al bajar de la banqueta (en vez de un saltito).
@export var snap_piso: float = 0.3
## Qué tan rápido (1/s) el cuerpo alcanza a la cápsula tras subir un escalón
## (la cápsula brinca de golpe; el muñeco se ve subir suave).
@export var suavizar_escalon: float = 16.0

@export_group("Cámara")
@export var distancia_camara: float = 4.0
@export var altura_camara: float = 1.6
@export var desfase_hombro: float = 0.5          ## a la derecha del hombro
@export var sensibilidad_mouse: float = 0.003    ## rad por pixel
@export var sensibilidad_stick: float = 3.0      ## rad/s con el stick al tope
@export var giro_flechas: float = 2.4            ## rad/s al dar vuelta con ← → (control clásico)
@export_range(-89, 0) var inclinacion_min: float = -65.0  ## grados (viendo hacia abajo)
@export_range(0, 89) var inclinacion_max: float = 35.0    ## grados (viendo hacia arriba)
