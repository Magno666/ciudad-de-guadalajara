class_name ConfigVista
extends Resource
## Calidad / distancia de vista. Un preset por archivo:
## recursos/config_vista_{baja,media,alta}.tres. Lo aplica scripts/vista/vista.gd
## (nodo «Vista» de Mundo.tscn) y se elige en el menú de opciones (tecla O).

@export var nombre: String = "media"
## Texto del botón en el menú de opciones.
@export var etiqueta: String = "Media"

@export_group("Cuadros del mapa (250 m)")
## 1 = 3×3 cuadros, 2 = 5×5, 3 = 7×7 alrededor del jugador.
@export_range(1, 6) var radio_carga_cuadros: int = 2
## Se descargan al pasar este radio (mayor que el de carga, para no parpadear).
@export_range(2, 7) var radio_descarga_cuadros: int = 3
## Multiplica la distancia a la que se dibuja el mobiliario (postes, árboles…).
@export_range(0.2, 3.0, 0.05) var factor_mobiliario: float = 1.0

@export_group("Neblina (profundidad)")
@export var niebla_inicio_m: float = 250.0
@export var niebla_fin_m: float = 550.0
## <1 = la neblina sube rápido cerca y luego se estira (deja ver la silueta a lo lejos).
@export_exp_easing var niebla_curva: float = 1.0
## Opacidad máxima de la neblina (1 = tapa todo pasando el fin).
@export_range(0.0, 1.0, 0.01) var niebla_densidad: float = 1.0
## Si no hay silueta (desactivada o sin generar), la neblina se cierra aquí,
## lineal y opaca, para que no se vea el borde de los cuadros cargados.
@export var niebla_fin_sin_silueta_m: float = 550.0

@export_group("Cámara")
@export var camara_far_m: float = 700.0

@export_group("Sombras")
@export var sombras: bool = true
@export var sombras_distancia_m: float = 120.0
## Divisiones de la sombra del sol. Cada división vuelve a dibujar todo lo que
## proyecta sombra: 4 divisiones ≈ +165 draw calls en media; 2 ≈ +115; ortogonal ≈ +78
## (docs/auditoria_rendimiento.md, A2).
@export var sombras_modo: DirectionalLight3D.ShadowMode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
## Con 2 divisiones: fracción de sombras_distancia_m que cubre la primera (la nítida).
@export_range(0.05, 0.9, 0.01) var sombras_division_1: float = 0.25
## Lado (px) del atlas de sombras direccionales (potencia de 2). Menos = menos memoria y relleno.
@export_enum("1024:1024", "2048:2048", "4096:4096") var sombras_tamano: int = 4096

@export_group("Resolución")
## Escala de la resolución 3D (1 = nativa). <1 ayuda en celulares; la interfaz no cambia.
@export_range(0.5, 1.0, 0.05) var escala_3d: float = 1.0

@export_group("Silueta lejana")
@export var silueta: bool = true
## Hasta dónde se cargan/dibujan los bloques de silueta (m desde el jugador).
@export var silueta_radio_m: float = 4000.0
## Hasta aquí la silueta va con detalle (celdas chicas, parques, avenidas);
## de aquí a silueta_radio_m, la versión lejana (muchos menos triángulos).
@export var silueta_detalle_m: float = 2500.0
