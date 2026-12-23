# Fotos CC0 de texturas (Poly Haven y ambientCG)

Fotos escaneadas de materiales reales que `mapa/generar_texturas.py` mete en los
atlas de `recursos/texturas/` (color, normal y rugosidad). El juego **no** las
carga: solo el script; por eso la carpeta lleva `.gdignore` (Godot no las importa
ni las mete a la exportación).

Por material hay tres mapas reducidos a 512 px (la reducción es periódica: siguen
repitiéndose sin costura): `<id>_diff_512.jpg` (color), `<id>_nor_gl_512.jpg`
(normal, convención OpenGL) y `<id>_rough_512.jpg` (rugosidad). Se bajan y reducen
con `python3 -I mapa/fotos_cc0.py` (1K JPG; User-Agent `karavun-build/0.1`).

Si falta una foto, esa casilla vuelve a la versión procedural (o queda gris en el
atlas de suelos). Para el atlas 100 % procedural:
`KARAVUN_TEXTURAS_PROCEDURALES=1 python3 mapa/generar_texturas.py`.

**Licencia: todas son CC0 1.0** (dominio público). Confirmado el 2026-12-19 en
https://polyhaven.com/license ("All assets ... are licensed as CC0") y en
https://docs.ambientcg.com/license/ ("All ambientCG assets are provided under the
Creative Commons CC0 1.0 Universal License"). No piden crédito; se da igual.

| `id` | Nombre | Uso en el juego | Autor(es) | Fuente |
|---|---|---|---|---|
| `asphalt_04` | Asphalt 04 | asfalto nuevo: calles, avenidas, cruces | Jenelle van Heerden, Sergej Majboroda | Poly Haven — https://polyhaven.com/a/asphalt_04 |
| `Asphalt019` | Asphalt 019 | asfalto parchado (manchones sobre las calles) | ambientCG | ambientCG — https://ambientcg.com/a/Asphalt019 |
| `concrete_pavement` | Concrete Pavement | banqueta (losas de concreto) | Charlotte Baglioni | Poly Haven — https://polyhaven.com/a/concrete_pavement |
| `red_sandstone_pavement` | Red Sandstone Pavement | cantera: plazas y calles peatonales del Centro | Amal Kumar | Poly Haven — https://polyhaven.com/a/red_sandstone_pavement |
| `cobblestone_floor_03` | Cobblestone Floor 03 | adoquín (en el atlas de suelos, listo para calles empedradas) | Rob Tuytel | Poly Haven — https://polyhaven.com/a/cobblestone_floor_03 |
| `Ground037` | Ground 037 | pasto verde (parques, fondo de barranca) | ambientCG | ambientCG — https://ambientcg.com/a/Ground037 |
| `leafy_grass` | Leafy Grass | pasto seco | Charlotte Baglioni | Poly Haven — https://polyhaven.com/a/leafy_grass |
| `red_laterite_soil_stones` | Red Laterite Soil Stones | tierra roja (laderas) | Amal Kumar | Poly Haven — https://polyhaven.com/a/red_laterite_soil_stones |
| `Rock030` | Rock 030 | roca de barranca (lo empinado) | ambientCG | ambientCG — https://ambientcg.com/a/Rock030 |
| `gravel_road` | Gravel Road | terracería (predios, lotes baldíos) | Amal Kumar | Poly Haven — https://polyhaven.com/a/gravel_road |
| `damaged_concrete_floor_03` | Damaged Concrete Floor 03 | patio / predio (concreto viejo con tierra) | Amal Kumar | Poly Haven — https://polyhaven.com/a/damaged_concrete_floor_03 |
| `painted_plaster_wall` | Painted Plaster Wall | aplanado pintado de los muros (en gris: se tiñe con el color del edificio) | Amal Kumar | Poly Haven — https://polyhaven.com/a/painted_plaster_wall |
| `large_red_bricks` | Large Red Bricks | ladrillo aparente (edificios con el tinte de ladrillo) | Rob Tuytel | Poly Haven — https://polyhaven.com/a/large_red_bricks |
| `clay_roof_tiles_02` | Clay Roof Tiles 02 | teja (azoteas con el tinte de teja) | Amal Kumar | Poly Haven — https://polyhaven.com/a/clay_roof_tiles_02 |
| `dirty_concrete` | Dirty Concrete | concreto de azotea (en gris: se tiñe con color_azotea) | Rob Tuytel | Poly Haven — https://polyhaven.com/a/dirty_concrete |
| `Concrete036` | Concrete 036 | guarniciones, zócalos y postes grises (en gris, se tiñe) | ambientCG | ambientCG — https://ambientcg.com/a/Concrete036 |

Descarga directa: Poly Haven `https://api.polyhaven.com/files/<id>` (mapas
`Diffuse`, `nor_gl`, `Rough` a 1k jpg); ambientCG
`https://ambientcg.com/get?file=<id>_1K-JPG.zip` (`Color`, `NormalGL`, `Roughness`).


Hecho: 16 materiales CC0 con color + normal + rugosidad; `atlas_ciudad_normal.webp`
(mismo acomodo que el atlas) y `atlas_suelos(.webp/_normal.webp)` 4x4 de 512 px;
shader con normal map (marco tangente por derivadas, sin regenerar cuadros), ladrillo
y teja por tinte, asfalto parchado, mezcla de terreno por pendiente/altura/ruido
(máximo 3 materiales por pixel, 2 de lejos), concreto proyectado en guarniciones.
Sin cambios en `generar_cuadros.gd` (UV y casillas iguales; las rayas de calle
ahora llevan alfa 255 = pintura). Combinado con las fachadas procedurales de
fuentes-2 (119 casillas).

Medido (llvmpipe, 1280x720): VRAM de texturas 32 → 50 MB (los 4 atlas ~29 MB en
S3TC); draw calls iguales; ciudad ~igual (150–230 ms); terreno con relieve
(preset alta, intercalado con el shader de master) barranca 348 → 383 ms (+10 %),
ladera 377 → 449 ms (+19 %).

Pendiente:
- El adoquín está en el atlas de suelos (S 12) pero ninguna geometría lo usa
  (haría falta una casilla nueva en `generar_cuadros.gd`: p. ej. calles peatonales).
- La teja solo sale en azoteas planas con el tinte rojo (no hay techos inclinados).
- Las laderas se ven borrosas/pictóricas de lejos (la foto se promedia); falta
  probar en GPU real y en Android.


roca de barranca, terracería; atlas 5×1 sin margen, `recursos/texturas/terreno/` en
esa rama, hoja `docs/arte/prueba_terreno.png` allá). Comparadas con las fotos CC0 de
arriba (mismos 5 materiales, casillas 5–9 de `atlas_suelos`): son ruido de color sin
forma (sin hojas de pasto, piedras ni grietas) y **sin normal ni rugosidad**, así que
de cerca se ven planas y de lejos no quitan el patrón mejor que las fotos (ya
mezcladas por pendiente/altura/ruido en el shader). No mejoran nada: se quedan en su
textura de **variación macro** (manchas grandes de 1–2 km, en escala de grises) para
romper la repetición de lejos, o la casilla de adoquín para calles peatonales.

registrada como fusionada con estrategia *ours* (sin traer sus archivos) para cerrarla.
