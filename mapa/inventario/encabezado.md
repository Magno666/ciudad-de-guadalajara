# Inventario de lo reconocible de la ZMG

Pedido del autor (2026-12-20): «que saque de Wikipedia parques, monumentos,
plazas, explanadas, todo… vías de tren de Ferromex… todo lo de GDL, que se vea
que es GDL». Esto es la **lista de trabajo** para los agentes que modelan; no
trae modelos.

- **Generado**: `python3 -I mapa/inventario/armar_inventario.py` (lee
  `mapa/inventario/crudo/*` que baja `bajar_wikipedia.py`, el pbf local vía
  `osm_lugares.py`, lo que ya tiene el juego y `curado.json`). Datos para
  máquina: `mapa/inventario_gdl.json`. **No editen esta tabla a mano**:
  corrijan `mapa/inventario/curado.json` y vuelvan a correr.
- **Fuentes**: Wikipedia es/en (CC BY-SA), Wikidata (CC0, coordenada P625),
  OpenStreetMap (© colaboradores de OpenStreetMap, ODbL) para lo que no tiene
  artículo (esculturas, fuentes, bibliotecas…) y para ubicar artículos sin
  coordenada. **Sin coordenada verificable → «SIN UBICAR»**; no se inventó
  ninguna.
- **Nombre**: real para monumentos y edificios públicos; **genérico** para
  negocios y marcas (centros comerciales, hoteles, estadios y auditorios con
  nombre comercial, universidades y hospitales privados) — `las reglas del proyecto` regla 3.
  El nombre real queda en el JSON (`nombre_real`) solo como referencia.
- **Estado**:
  - **HECHO** = modelo propio (`mapa/monumentos/monumentos.json`, o una de
    las 35 estatuas de la Rotonda).
  - **GENÉRICO** = sale, pero sin identidad: templo paramétrico
    (`templos.json`), parque/plaza del mapa (área OSM en el intermedio), «caja
    OSM» (edificio genérico de OSM) o calles/vías del mapa.
  - **FALTA** = dentro de 8 km y no sale nada (esculturas, fuentes, glorietas
    sin modelo, edificios sin huella).
  - **FUERA** = a más de 8 km (la versión pública no llega); «En el juego»
    dice igual qué sale allá en la privada.
  - **SIN UBICAR** = artículo sin coordenada en Wikidata ni nombre único en OSM.
- **Prioridad**: 1 = cualquier tapatío lo reconoce al instante; 2 = icónico del
  barrio o con artículo propio; 3 = de fondo (o privado/genérico).
- **km** = distancia a la Catedral (origen del mapa). Municipio = límite OSM
  (`mapa/zmg_limite.json`).
- Relación con `docs/iconicos_zmg.md`: aquella es la lista corta curada con
  el detalle de cada modelo; esta es el barrido completo.

### Pedidos puntuales (2026-12-20)

- **Fuente de los Niños Miones**: sí (Wikidata Q108583763 + OSM), FALTA, TOP 40.
- **Monumento a la Fundación / Plaza Fundadores**: el friso de bronce
  («Fundación de Guadalajara» / «El Friso de los Fundadores», OSM) y las
  estatuas de Beatriz Hernández, Miguel de Ibarra y Tenamaztle: FALTA, TOP 40.
  La plaza ya sale con piso de plaza (GENÉRICO).
- **Los leones**: ni Wikipedia ni OSM tienen una escultura «de los leones»
  con ese nombre; lo más probable son los dos leones del **Escudo de Armas de
  la Ciudad** (escultura en la Plaza Tapatía, OSM node/11624027082, TOP 40).
  Queda una fila «SIN UBICAR» para preguntarle si se refiere a otros.
- **Escudo de Guadalajara**: la escultura y sus dos placas («Nombramiento» y
  «Descripción del Escudo»), FALTA, TOP 40.
- **Fuentes de la Plaza Tapatía y alrededor del Cabañas**: OSM solo tiene la
  de la Inmolación de Quetzalcóatl (HECHO) y la de los Niños Miones; «Fuente
  de las Cascadas», «Manto de Agua» y «Fuente Revolución» están en el
  **Parque Revolución**, no en la Tapatía. Las demás fuentes de la Tapatía no
  están mapeadas con nombre (hay que levantarlas a mano o de foto).
- **Esculturas de Av. Chapultepec**: OSM tiene la Plaza de la República
  (obelisco, Madre Patria y 32 monumentos de los estados → una fila
  «Conjunto…») y «El Oso y el Madroño»; lo demás del camellón no está en OSM
  ni en Wikipedia.
- **Sala de los Magos de Colunga**: «La sala de los magos» y «Los magos
  universales» (Wikipedia en inglés + OSM), FALTA, TOP 40.
- **Los Arcos**: HECHO (`arcos`); también Arcos del Milenio y Arcos de Zapopan.
- **Bibliotecas**: categoría propia (Octavio Paz y la Pública del Estado Juan
  José Arreola en el TOP 40; CUCEI/UdeG/municipales que trae OSM como
  `amenity=library`).
