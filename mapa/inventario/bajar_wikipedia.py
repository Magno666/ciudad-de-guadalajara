#!/usr/bin/env python3
"""Baja de Wikidata/Wikipedia lo que usa mapa/inventario/armar_inventario.py y
lo deja en mapa/inventario/crudo/ (versionado, para no volver a pedirlo):

1. wikidata_35km.json: SPARQL (query.wikidata.org) de todo elemento con P625
   a < 35 km de la Catedral y artículo en es/en.wikipedia, con sus P31.
2. wikidata_municipios.json: elementos con P131 = Guadalajara, Zapopan,
   Tlaquepaque o Tonalá (municipio o cabecera), con o sin coordenada.
3. wikipedia_geo.json: geosearch de es/en.wikipedia en una rejilla de 7×7
   puntos (10 km) alrededor de la Catedral (artículos con coordenada).
4. wikipedia_categorias.json: artículos de las categorías de cada municipio
   (y sus subcategorías de lugares, 2 niveles) con coordenada y Wikidata.

Wikimedia limita a los clientes automáticos: va despacio (1–3 s por pedido) y
reintenta con espera larga en 429. User-Agent genérico, sin datos personales.
Uso: python3 -I mapa/inventario/bajar_wikipedia.py [--solo sparql|geo|categorias]
Datos: Wikidata CC0; Wikipedia CC BY-SA (solo títulos, coordenadas y enlaces).
"""
import argparse, json, math, os, re, sys, time, urllib.parse, urllib.request

CRUDO = os.path.join(os.path.dirname(os.path.abspath(__file__)), "crudo")
UA = {"User-Agent": "karavun-inventario/1.0"}
Q_35KM = """SELECT ?item ?coord ?dist ?es ?en ?lab ?t WHERE {
  SERVICE wikibase:around { ?item wdt:P625 ?coord . bd:serviceParam wikibase:center "Point(-103.3469 20.67685)"^^geo:wktLiteral . bd:serviceParam wikibase:radius "35" . bd:serviceParam wikibase:distance ?dist . }
  OPTIONAL { ?es schema:about ?item ; schema:isPartOf <https://es.wikipedia.org/> . }
  OPTIONAL { ?en schema:about ?item ; schema:isPartOf <https://en.wikipedia.org/> . }
  OPTIONAL { ?item rdfs:label ?lab FILTER(lang(?lab)="es") }
  OPTIONAL { ?item wdt:P31 ?t }
}
"""
Q_MUNICIPIOS = """SELECT DISTINCT ?item ?lab ?coord ?es ?en ?t ?munl WHERE {
  VALUES ?mun { wd:Q2143868 wd:Q1846761 wd:Q2677554 wd:Q9022 wd:Q147402 wd:Q155277 wd:Q1798559 }
  ?item wdt:P131 ?mun .
  ?mun rdfs:label ?munl FILTER(lang(?munl)="es")
  OPTIONAL { ?item wdt:P625 ?coord }
  OPTIONAL { ?es schema:about ?item ; schema:isPartOf <https://es.wikipedia.org/> . }
  OPTIONAL { ?en schema:about ?item ; schema:isPartOf <https://en.wikipedia.org/> . }
  OPTIONAL { ?item rdfs:label ?lab FILTER(lang(?lab)="es") }
  OPTIONAL { ?item wdt:P31 ?t }
}
"""


def sparql(q):
    u = "https://query.wikidata.org/sparql?" + urllib.parse.urlencode({"query": q})
    r = urllib.request.Request(u, headers=dict(UA, Accept="application/sparql-results+json"))
    return json.load(urllib.request.urlopen(r, timeout=300))["results"]["bindings"]


def etiquetas(qs):
    lab = {}
    qs = sorted(qs)
    for i in range(0, len(qs), 50):
        u = ("https://www.wikidata.org/w/api.php?action=wbgetentities&props=labels&languages=es|en"
             "&format=json&ids=" + "|".join(qs[i:i + 50]))
        r = json.load(urllib.request.urlopen(urllib.request.Request(u, headers=UA), timeout=60))
        for k, v in r["entities"].items():
            l = v.get("labels", {})
            lab[k] = (l.get("es") or l.get("en") or {}).get("value", k)
        time.sleep(1)
    return lab


def compactar(filas, lab):
    it = {}
    for b in filas:
        q = b["item"]["value"].rsplit("/", 1)[1]
        e = it.setdefault(q, {"q": q, "lat": None, "lon": None, "es": None, "en": None, "nombre": None, "tipos": set()})
        if "coord" in b and e["lat"] is None:
            m = re.match(r"Point\(([-\d.eE]+) ([-\d.eE]+)\)", b["coord"]["value"])
            if m:
                e["lon"], e["lat"] = float(m.group(1)), float(m.group(2))
        for k in ("es", "en"):
            if k in b:
                e[k] = urllib.parse.unquote(b[k]["value"].rsplit("/wiki/", 1)[1]).replace("_", " ")
        if "lab" in b:
            e["nombre"] = b["lab"]["value"]
        if "t" in b:
            t = b["t"]["value"].rsplit("/", 1)[1]
            e["tipos"].add(lab.get(t, t))
        if "munl" in b:
            e["mun_wd"] = b["munl"]["value"]
    out = []
    for e in it.values():
        if e["es"] or e["en"]:
            e["tipos"] = sorted(e["tipos"]); out.append(e)
    return out


def bajar_sparql():
    a = sparql(Q_35KM); time.sleep(5); b = sparql(Q_MUNICIPIOS)
    lab = etiquetas({x["t"]["value"].rsplit("/", 1)[1] for x in a + b if "t" in x})
    json.dump({"_nota": "Wikidata (CC0): elementos con artículo en es/en.wikipedia y P625 a < 35 km de la Catedral.",
               "items": compactar(a, lab)}, open(os.path.join(CRUDO, "wikidata_35km.json"), "w"), ensure_ascii=False, indent=0)
    json.dump({"_nota": "Wikidata (CC0): elementos con P131 = Guadalajara/Zapopan/Tlaquepaque/Tonalá y artículo en es/en.",
               "items": compactar(b, lab)}, open(os.path.join(CRUDO, "wikidata_municipios.json"), "w"), ensure_ascii=False, indent=0)


# ---------------------------------------------------------------- geosearch
UA_WP={'User-Agent':'karavun-inventario/1.0 (investigacion personal)'}
def api_wp(lang,p):
    p.update(format='json',formatversion=2)
    u=f'https://{lang}.wikipedia.org/w/api.php?'+urllib.parse.urlencode(p)
    for k in range(4):
        time.sleep(1.2)
        try: return json.load(urllib.request.urlopen(urllib.request.Request(u,headers=UA_WP),timeout=60))
        except Exception as e: time.sleep(20)
    raise SystemExit('fallo '+u)
def bajar_geo():
    lat0,lon0=20.67685,-103.3469
    out={}
    for lang in ('es','en'):
        for dy in range(-30,31,10):
            for dx in range(-30,31,10):
                lat=lat0+dy/110.574; lon=lon0+dx/(111.32*math.cos(math.radians(lat0)))
                r=api_wp(lang,dict(action='query',list='geosearch',gscoord=f'{lat}|{lon}',gsradius=10000,gslimit=500,gsprimary='primary'))
                for g in r['query']['geosearch']:
                    out[(lang,g['pageid'])]={'lang':lang,'pageid':g['pageid'],'title':g['title'],'lat':g['lat'],'lon':g['lon']}
                print(lang,dx,dy,len(r['query']['geosearch']),file=sys.stderr)
    json.dump(list(out.values()),open(os.path.join(CRUDO,'wikipedia_geo.json'),'w'),ensure_ascii=False)
    print(len(out))

# ---------------------------------------------------------------- categorías
OK=re.compile(r'edific|monument|parque|plaza|iglesi|templo|catedral|santuari|museo|teatro|mercado|universi|estadio|instalaci|bibliotec|calle|avenida|barrio|colonia|puente|fuente|escultur|estatua|arquitect|atracci|cementer|panteon|panteón|hospital|patrimonio|estaci|ferrocarril|tren|geograf|barranc|bosque|protegid|turis|centros comerciales|rascacielos|religios|zoo|jard|glorieta|arcos|recintos|auditor|arena|plazas de toros|campus|centro histórico|sitios|lugares|building|structure|landmark|park|square|church|museum|theat|market|stadium|venue|librar|bridge|sculpt|statue|cemeter|tourist|neighborhood|railway|station|visitor|religious|cathedral',re.I)
NO=re.compile(r'persona|nacid|futbol|alumn|club|equipos|obispo|gobernador|polític|músic|películ|period|empresa|escritor|deportist|artista|pintor|actor|cantante|religios(o|as) de|sacerdote|arzobisp|people|births|footballer|alumni|clubs|players|films|bands|companies|selecciones|temporadas|seasons|eventos|events|torneo',re.I)
GDL=re.compile(r'guadalajara|zapopan|tlaquepaque|tonal|tlajomulco|el salto',re.I)
raices={'es':['Arquitectura de Guadalajara (Jalisco)','Barrios de Guadalajara (Jalisco)','Esculturas de Guadalajara (México)','Estadios de fútbol de Guadalajara (Jalisco)','Monumentos de Guadalajara (Jalisco)','Museos de Guadalajara (Jalisco)','Parques y jardines de Guadalajara (Jalisco)','Turismo en Guadalajara (Jalisco)','Universidades de Guadalajara (Jalisco)','Centro histórico de Guadalajara','Infraestructuras de Guadalajara (Jalisco)','Rascacielos de Guadalajara (Jalisco)','Urbanismo de Guadalajara (Jalisco)','Geografía de Guadalajara (Jalisco)','Guadalajara (Jalisco)','Zapopan','San Pedro Tlaquepaque','Tonalá (Jalisco)','Tlajomulco de Zúñiga','El Salto (Jalisco)','Zona Metropolitana de Guadalajara','Iglesias del estado de Jalisco','Mercados de Jalisco','Teatros de Jalisco','Cementerios del Estado de Jalisco','Estaciones de ferrocarril de Jalisco','Parques de Jalisco','Museos del estado de Jalisco'],
        'en':['Buildings and structures in Guadalajara','Buildings and structures in Guadalajara, Jalisco','Churches in Guadalajara, Jalisco','Monuments and memorials in Jalisco','Outdoor sculptures in Guadalajara, Jalisco','Plazas in Jalisco','Sculptures in Guadalajara, Jalisco','Sports venues in Guadalajara, Jalisco','Statues in Guadalajara, Jalisco','Tourist attractions in Guadalajara, Jalisco','Parks in Jalisco','Museums in Jalisco','Railway stations in Jalisco','Zapopan','Tlaquepaque','Guadalajara metropolitan area']}
pref={'es':'Categoría:','en':'Category:'}
def bajar_categorias():
    paginas={}
    for lang,rs in raices.items():
        vistos=set(); cola=[(r,0) for r in rs]
        while cola:
            cat,prof=cola.pop(0)
            if cat in vistos: continue
            vistos.add(cat)
            cont={}
            while True:
                p=dict(action='query',list='categorymembers',cmtitle=pref[lang]+cat,cmlimit=500,cmtype='page|subcat',cmprop='ids|title|type'); p.update(cont)
                r=api_wp(lang,p)
                for m in r['query']['categorymembers']:
                    if m['ns']==14:
                        sub=m['title'].split(':',1)[1]
                        if prof<2 and OK.search(sub) and not NO.search(sub) and GDL.search(sub): cola.append((sub,prof+1))
                    elif m['ns']==0:
                        paginas.setdefault((lang,m['pageid']),{'lang':lang,'pageid':m['pageid'],'title':m['title'],'cats':[]})['cats'].append(cat)
                if 'continue' in r: cont=r['continue']
                else: break
            print(lang,prof,cat,len(paginas),file=sys.stderr)
    L=list(paginas.values())
    for lang in ('es','en'):
        sub=[p for p in L if p['lang']==lang]
        for i in range(0,len(sub),50):
            b=sub[i:i+50]; idx={p['pageid']:p for p in b}
            r=api_wp(lang,dict(action='query',pageids='|'.join(str(p['pageid']) for p in b),prop='coordinates|pageprops',ppprop='wikibase_item',coprimary='primary'))
            for pg in r['query']['pages']:
                p=idx.get(pg['pageid'])
                if not p: continue
                if pg.get('pageprops',{}).get('wikibase_item'): p['wikidata']=pg['pageprops']['wikibase_item']
                if pg.get('coordinates'): p['lat'],p['lon']=pg['coordinates'][0]['lat'],pg['coordinates'][0]['lon']
    json.dump({'_nota':'Artículos de las categorías de Wikipedia de la ZMG; coordenada = la del artículo (ficha/plantilla coord).','paginas':L},open(os.path.join(CRUDO,'wikipedia_categorias.json'),'w'),ensure_ascii=False,indent=0)
    print(len(paginas))


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--solo", choices=["sparql", "geo", "categorias"])
    a = ap.parse_args()
    os.makedirs(CRUDO, exist_ok=True)
    if a.solo in (None, "sparql"):
        bajar_sparql()
    if a.solo in (None, "geo"):
        bajar_geo()
    if a.solo in (None, "categorias"):
        bajar_categorias()
