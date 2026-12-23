extends Resource
class_name ConfigSeparacionPeatones
## Parámetros de la separación entre peatones (scripts/npc/separacion_peatones.gd):
## que no se traspasen entre sí, ni al jugador, ni a los carros parados ni al
## mobiliario. Sin física: rejilla por celdas, empuje y hacerse a un lado.

@export var activa: bool = true
## Radio del cuerpo de un peatón (m). Dos peatones no quedan a menos de 2×radio.
@export var radio: float = 0.3
## Radio del jugador a pie (m): su cápsula (0.35) más poquito.
@export var radio_jugador: float = 0.4
## Celda de la rejilla de peatones (m). Debe ser ≥ `mirar`: se ven las 3×3 vecinas.
@export var celda: float = 2.5
## Hasta dónde (m) adelante se fija para hacerse a un lado.
@export var mirar: float = 2.5
## Holgura lateral (m) de más al rebasar a alguien o algo.
@export var holgura: float = 0.15
## Lateral (m) por debajo del cual "va de frente": se hace a la derecha (los dos
## a su derecha → se cruzan sin chocar). Si no, se hace al lado donde ya está.
@export var empate: float = 0.08
## Velocidad lateral máxima (m/s) al hacerse a un lado.
@export var velocidad_lateral: float = 0.9
## Velocidad (m/s) con que regresa a la línea de la banqueta cuando ya pasó.
@export var velocidad_volver: float = 0.35
## Metros antes de tocar a alguien de frente en que se frena del todo (espera).
@export_range(0.05, 2.0) var distancia_frenar: float = 0.35
## Detrás de alguien que va para el mismo lado: lo sigue a esta distancia (m) libre.
@export_range(0.05, 2.0) var distancia_fila: float = 0.35
## Fracción del encimamiento que se corrige por cuadro entre dos peatones (cada
## uno la mitad del total con 0.5). Con el jugador y lo fijo se corrige todo.
@export_range(0.05, 1.0) var rigidez: float = 0.5
## Esperando (frenado) más de esto (s): se da la vuelta (banqueta tapada).
@export var espera_max: float = 3.0
## Más lejos que esto (m) del jugador, revisa a los demás cada `cada_lejos` cuadros (como
## el LOD de la animación en ConfigPeatones.distancia_lod).
@export var distancia_detalle: float = 15.0
## Lejos (> distancia_detalle): revisa a los demás 1 de cada tantos cuadros
## (entre tanto camina con lo último). Medido en la lap: es casi todo el costo.
@export_range(1, 6) var cada_lejos: int = 3

@export_group("Banqueta (no meterse a las casas)")
## Lo más que se aparta (m) de la línea de su banqueta.
@export var desvio_max: float = 0.85
## Hasta este desvío (m) no revisa paredes (la banqueta mide 2.5 m).
@export var desvio_libre: float = 0.3
## Cada cuánto (m caminados) vuelve a medir con rayos la pared a sus lados.
@export var revisar_cada: float = 1.5

@export_group("Carros parados y mobiliario")
## Holgura (m) con la caja de un carro parado. radio + esto debe pasar de
## ConfigPeatones.radio_cuerpo (si no, el empujón viejo de _carros lo tumba).
@export var holgura_carro: float = 0.1
## Forma de cada mueble (MultiMesh Mob_<tipo> del cuadro): Vector3(media largo
## en x del mueble, media ancho en z, radio). Círculo: (0, 0, r). Mismas medidas
## que recursos/fisica/config_colisiones.tres y la caja horneada de postes (0.3).
@export var formas: Dictionary = {
	"poste": Vector3(0, 0, 0.15), "semaforo": Vector3(0, 0, 0.15), "bote": Vector3(0, 0, 0.3),
	"arbol": Vector3(0, 0, 0.22), "banca": Vector3(1.3, 0.31, 0), "puesto": Vector3(1.15, 0.7, 0)}
## Celda (m) de la rejilla del mobiliario (coordenadas reales, por cuadro).
@export var celda_mobiliario: float = 2.0
## Cada cuánto (m caminados) se rehace la lista de muebles cercanos de un peatón.
@export var refrescar_muebles: float = 1.0
## Suavizado del giro del cuerpo hacia donde de verdad camina (1/s).
@export var suavizar_giro: float = 8.0
