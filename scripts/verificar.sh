#!/usr/bin/env bash
# Comprobaciones deterministas del sitio, sobre los archivos servidos.
#
# Son las que no necesitan un navegador y que por eso pueden correr rápido y
# fallar con un mensaje claro. Lo que sí necesita navegador —axe y Lighthouse—
# vive en el workflow, no acá.
#
# Uso:  scripts/verificar.sh http://localhost:4173
set -uo pipefail

BASE="${1:?falta la URL base}"
# Las 22 rutas del sitio. /gracias y /plantillas/listas entraron el 2026-12-21:
# llevaban desde su nacimiento fuera de esta lista, o sea que ninguna puerta
# determinista las revisó nunca — ni peso, ni <h1>, ni meta description. Lo
# destapó §8.21 del plan al re-medir el pie, que decía «22 páginas» mientras
# el candado recorría 20. Si se agrega una página al sitio, va acá también.
PAGINAS=(/ /funciones /para /para/taller-general /para/centro-de-servicio /para/llantera /para/vehiculos-electricos /recursos /recursos/recepcion-sin-reclamos /recursos/cobrar-la-inspeccion /recursos/que-preguntar-antes-de-comprar /recursos/cuadrar-la-caja /plantillas /plantillas/orden-de-trabajo /plantillas/inspeccion-12-puntos /plantillas/listas /precios /aria /contacto /gracias /privacidad /terminos)

# Presupuesto de peso, en bytes: HTML de la página más todo lo que cuelga de
# ella y sirve nuestro propio dominio. El techo del plan es 500 KB; el sitio
# hoy pesa ~11 KB, así que 200 KB deja margen de sobra y sigue mordiendo mucho
# antes de que alguien meta una foto sin optimizar.
TECHO=204800

fallas=0
fallo() { echo "  ✗ $1"; fallas=$((fallas+1)); }
ok()    { echo "  ✓ $1"; }

# ── Cada ruta tiene su archivo .html ──────────────────────────────────────
#
# Existe porque el 2026-09-10 /plantillas dio 404 EN PRODUCCIÓN mientras pasaba
# en verde acá y en CI. La página vivía en `plantillas/index.html`, y ante un
# `.html` y un directorio con el mismo nombre cada servidor decide distinto:
# `serve` y SimpleHTTPRequestHandler sirven el índice del directorio, y Vercel
# con `cleanUrls` resuelve `/x` a `x.html` y nada más. O sea: los dos
# servidores de prueba tapaban el error justamente porque son más permisivos
# que el real.
#
# Esto no consulta al servidor: mira el disco. Una ruta cuyo `.html` no existe
# está viva solo por la permisividad de quien la sirva.
echo "── Archivos en disco"
raiz="$(cd "$(dirname "$0")/.." && pwd)"
for ruta in "${PAGINAS[@]}"; do
  if [ "$ruta" = "/" ]; then archivo="$raiz/index.html"; else archivo="$raiz${ruta}.html"; fi
  if [ -f "$archivo" ]; then ok "${ruta} → ${archivo#$raiz/}"
  else fallo "${ruta} no tiene archivo propio (${archivo#$raiz/}). Si vive en un index.html de directorio, Vercel le va a dar 404."
  fi
done

# ── Y al revés: ningún .html del disco queda fuera de PAGINAS ───────────
#
# El bucle de arriba pregunta «cada ruta de la lista, ¿tiene archivo?». Nunca
# preguntaba lo contrario, y por eso `/gracias` y `/plantillas/listas` vivieron
# desde su nacimiento fuera de toda puerta determinista: el pie del plan decía
# «22 páginas» mientras el candado recorría 20, y los dos números convivían sin
# contradecirse porque nadie los comparó. Una página nueva que nadie agregue a
# la lista es invisible, no rota: ese es el modo de falla caro.
for archivo in $(cd "$raiz" && find . -name '*.html' -not -path './node_modules/*' | sed 's|^\./||' | sort); do
  ruta="/${archivo%.html}"
  [ "$ruta" = "/index" ] && ruta="/"
  case " ${PAGINAS[*]} " in
    *" $ruta "*) : ;;
    *) fallo "${archivo} se sirve y no está en PAGINAS: ninguna comprobación lo toca. Agregarlo a la lista." ;;
  esac
done
ok "las ${#PAGINAS[@]} rutas de la lista cubren todo el .html del disco"

# Ningún `font-size` en rem fuera de la escala tipográfica.
#
# Los 77 que había eran CATORCE valores distintos, siete de ellos a 1 px uno del
# otro y siete usados en UNA sola regla. Esa dispersión es el terreno donde nació
# cuatro veces en dos días el defecto que vigila `titulos-mismo-tamano.mjs`: una
# regla con `>` que deja de alcanzar un título en cuanto aparece un contenedor, y
# un elemento que se queda con el tamaño del navegador. Esa puerta atrapa el
# síntoma entre hermanos de la misma página; esta impide que la escala se siga
# ensanchando.
# Quedan fuera a propósito: los `clamp()` de los titulares (son fluidos, no
# escalones) y los `pt` de las plantillas imprimibles (unidad de papel, no de
# pantalla).
sueltos=$(grep -oE 'font-size: *[0-9.]+rem' "$raiz/styles.css" | sort -u | tr '\n' ' ')
if [ -n "$sueltos" ]; then
  fallo "styles.css tiene font-size en rem fuera de la escala: ${sueltos}— usar un token --t-* de :root, o agregar el escalón ahí si de verdad hace falta."
else
  ok "los $(grep -c -- '--t-[0-9_]*:' "$raiz/styles.css") escalones de la escala son la única fuente de font-size en rem"
fi

# El vocabulario del espaciado está congelado: no entran valores nuevos.
#
# `styles.css` usa 38 valores distintos de rem en padding, margin y gap, en 218
# lugares, y la distribución es PLANA: los siete más usados cubren el 47 %, no el
# 91 % que cubrían los siete tamaños de letra. Por eso acá no se declara una
# escala de seis pasos: colapsar 38 valores a seis mueve píxeles en las 22
# páginas y eso se decide mirando, no leyendo un número.
#
# Lo que sí se puede hacer sin mover nada es esto: fijar el vocabulario que HAY,
# para que no crezca. El valor del candado de la escala tipográfica nunca estuvo
# en declarar los catorce tamaños: estuvo en que no haya un decimoquinto.
#
# Los dos bloques `@media print` quedan FUERA a propósito, y no por descuido.
# Sus valores (.26rem, .14rem, .38rem) son los números más deliberados del
# archivo: están ajustados para que la orden de trabajo y la inspección de 12
# puntos quepan cada una en UNA hoja A4 —su propio comentario lo explica, y a la
# orden le sobraban 383 px—. Para algo que un taller imprime por pilas, la
# segunda página es media resma tirada, y peor, la firma podía caer sola en ella.
# Eso ya lo vigila `hojas-en-una-pagina.mjs`; redondearlos por prolijidad
# arriesgaría el papel a cambio de nada en pantalla.
nuevos=$(awk '
  /@media[ \t]+print/ { ep=1; d=0; visto=0 }
  ep {
    n=gsub(/\{/,"{"); d+=n; if(n) visto=1
    d-=gsub(/\}/,"}")
    if (visto && d<=0) ep=0
    next
  }
  BEGIN {
    split("-1px -7rem .15rem .1rem .25rem .2rem .35rem .3rem .45rem .4rem .55rem .5rem .6rem .75rem .7rem .85rem .8rem .9rem 1.15rem 1.1rem 1.25rem 1.35rem 1.4rem 1.5rem 1.75rem 1rem 2.25rem 2.5rem 2rem 3.5rem 3rem 4.5rem 44rem 4rem 5rem 60rem 6rem 7rem", v, " ")
    for (i in v) if (v[i] != "") ok[v[i]]=1
  }
  {
    l=$0
    while (match(l, /(padding|margin|gap|row-gap|column-gap)(-(top|right|bottom|left|inline|block))?[ \t]*:[ \t]*[^;}]+/)) {
      dcl=substr(l, RSTART, RLENGTH)
      sub(/^[a-z-]+[ \t]*:[ \t]*/, "", dcl)
      k=split(dcl, partes, /[ \t]+/)
      for (i=1;i<=k;i++)
        if (partes[i] ~ /^-?[0-9]*\.?[0-9]+(rem|em|px)$/ && !(partes[i] in ok)) malos[partes[i]]=1
      l=substr(l, RSTART+RLENGTH)
    }
  }
  END { for (m in malos) printf "%s ", m }
' "$raiz/styles.css")
if [ -n "$nuevos" ]; then
  fallo "styles.css usa valores de espaciado que no están en el vocabulario: ${nuevos}— reusar uno de los que ya hay, o agregarlo acá a propósito y decir por qué."
else
  ok "el espaciado no estrenó valores: los 38 del vocabulario siguen siendo todos"
fi

for ruta in "${PAGINAS[@]}"; do
  url="${BASE}${ruta}"
  echo "── ${ruta}"

  codigo=$(curl -s -o /tmp/pagina.html -w '%{http_code}' "$url")
  if [ "$codigo" != "200" ]; then fallo "responde $codigo, no 200"; continue; fi
  ok "responde 200"

  # ── Un solo <h1>, y con texto ────────────────────────────────────────────
  # `page-has-heading-one` de axe es "best-practice" y no falla el build, así
  # que se comprueba acá. Y se cuenta sobre el HTML CRUDO a propósito: si el
  # título lo pinta JavaScript, este chequeo tiene que verlo vacío.
  n_h1=$(grep -o '<h1[ >]' /tmp/pagina.html | wc -l | tr -d ' ')
  if [ "$n_h1" != "1" ]; then fallo "tiene $n_h1 elementos <h1>, debe tener exactamente 1"
  else
    texto=$(sed -n 's/.*<h1[^>]*>\([^<]*\)<\/h1>.*/\1/p' /tmp/pagina.html | tr -d ' \n')
    if [ -z "$texto" ]; then fallo "el <h1> está vacío en el HTML crudo"
    else ok "un <h1> con texto, presente sin JavaScript"; fi
  fi

  # ── Título y descripción ─────────────────────────────────────────────────
  grep -q '<title>[^<]\+</title>' /tmp/pagina.html \
    && ok "tiene <title>" || fallo "sin <title>"
  grep -q 'name="description" content="[^"]\+"' /tmp/pagina.html \
    && ok "tiene meta description" || fallo "sin meta description"

  # ── Presupuesto de peso ──────────────────────────────────────────────────
  total=$(wc -c < /tmp/pagina.html)
  for recurso in $(grep -o 'href="/[^"]*\.\(css\|woff2\)"' /tmp/pagina.html | sed 's/href="//;s/"//'); do
    total=$((total + $(curl -s "${BASE}${recurso}" | wc -c)))
  done
  # Las imágenes también pesan. Sin esto, el gate deja pasar una foto sin
  # optimizar y sigue diciendo que todo está bien.
  for imagen in $(grep -o 'src="/[^"]*\.\(webp\|png\|jpg\|jpeg\|avif\|svg\)"' /tmp/pagina.html | sed 's/src="//;s/"//'); do
    total=$((total + $(curl -s "${BASE}${imagen}" | wc -c)))
  done
  if [ "$total" -gt "$TECHO" ]; then
    fallo "pesa ${total} B y el techo es ${TECHO} B"
  else
    ok "pesa ${total} B (techo ${TECHO} B)"
  fi

  # ── Nada de datos estructurados inventados ───────────────────────────────
  # La regla del plan §7.4, nacida de medirle a la competencia un
  # aggregateRating de 4.8 sobre reseñas que no existen en ninguna parte.
  if grep -q 'aggregateRating' /tmp/pagina.html; then
    fallo "declara aggregateRating — prohibido mientras no haya reseñas reales"
  else
    ok "sin aggregateRating"

  # ── Sin fechas absolutas dentro de las maquetas ─────────────────────────
  #
  # Las maquetas reproducen pantallas del producto, y el producto fecha lo que
  # muestra. Una fecha copiada a mano envejece sola: el 2026-10-17 la proforma
  # de /para/vehiculos-electricos decía «Este precio vale hasta el 21 de
  # octubre» —cuatro días de vida— y dos maquetas de DVI decían «6 de octubre»,
  # de once días antes. Nadie se entera hasta que un visitante ve una proforma
  # vencida en la página de ventas.
  #
  # El arreglo no fue poner otra fecha: fue usar los estados del producto que
  # NO llevan fecha —la proforma sin `vence_at`, el reporte con el nombre del
  # inspector—. Este candado lo sostiene.
  #
  # Alcance declarado: mira las líneas con `maqueta` o `vence`, que es donde
  # vivían las tres. Una fecha en otra línea de la maqueta se le escapa.
  if grep -E 'class="(maqueta|vence)' /tmp/pagina.html 2>/dev/null \
     | grep -qE '[0-9]{1,2} de (enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|octubre|noviembre|diciembre)'; then
    fallo "una maqueta trae una fecha escrita a mano — envejece sola"
  else
    ok "sin fechas a mano en las maquetas"
  fi

  # ── Quien promete WhatsApp dice cómo sale el mensaje ────────────────────
  #
  # Desde el 2026-12-15 (D-11) el producto no manda nada solo por el número
  # compartido: hasta que el taller conecta un número propio, el sistema arma
  # el mensaje y alguien del taller lo manda con un toque desde su WhatsApp.
  # Medido el 2026-12-20 en producción: los cuatro talleres reales están en
  # modo a mano; solo los tres internos mandan solos. Y el número propio
  # depende del App Review de Meta, que no ha pasado.
  #
  # El sitio, mientras tanto, prometía «le llega al cliente por WhatsApp» en
  # siete lugares sin decir quién aprieta enviar. Ninguna de las ocho
  # comprobaciones lo vio, porque todas miran propiedades de la página —peso,
  # títulos, estructura— y ninguna si lo que dice sigue siendo cierto. Lo
  # encontró una auditoría contra el código, dieciocho días después.
  #
  # Acá se mide el síntoma: una página que AFIRMA WhatsApp como función del
  # producto tiene que nombrar la condición que lo vuelve automático. Se
  # descuentan los usos que no son una promesa —el botón de contacto, los
  # enlaces `wa.me` y el aviso de enlaces salientes de /privacidad—, porque
  # ésos no prometen nada.
  #
  # Alcance declarado: mide que la página NOMBRE la condición, no que la
  # explique bien. Una página que diga «número propio» en una nota al pie y
  # prometa envío solo en el titular pasa igual.
  #
  # Los patrones que se descuentan son ASCII a propósito. El primero decía
  # `Escr[íi]banos`, y en una shell con locale C un corchete no matchea un
  # carácter multibyte: «í» son dos bytes y la clase compara uno. Daba verde
  # al escribirlo a mano —la terminal estaba en UTF-8— y rojo dentro del
  # script, y en CI habría dependido del locale del runner. Se busca la cola
  # sin tilde.
  afirma=$(grep -o 'WhatsApp' /tmp/pagina.html | wc -l | tr -d ' ')
  contacto=$(grep -oE 'Escribir por WhatsApp|banos por WhatsApp|enlace de WhatsApp' /tmp/pagina.html | wc -l | tr -d ' ')
  promesas=$((afirma - contacto))
  if [ "$promesas" -gt 0 ]; then
    if grep -q 'número propio' /tmp/pagina.html; then
      ok "promete WhatsApp ($promesas) y dice cómo sale"
    else
      fallo "promete WhatsApp ($promesas veces) sin decir cómo sale: falta nombrar el «número propio», sin el cual el aviso se manda a mano"
    fi
  else
    ok "no promete WhatsApp como función"
  fi

  # ── Ninguna frase larga ───────────────────────────────────
  #
  # Existe porque el dueño lo pidió así el 2026-12-21: «sencilla, fácil de leer y
  # entender, lenguaje sencillo», «no cargar de texto y pasos innecesarios». Sin
  # candado, un recorte de redacción dura hasta el siguiente que escriba.
  #
  # Mide la frase MÁS LARGA, no el promedio, y acá está el por qué: el promedio de
  # este sitio ya era de 7 a 10 palabras por frase antes de tocar nada. Un techo
  # sobre el promedio pasaba siempre y no vigilaba nada. Lo que un lector
  # tropieza es la frase larga suelta — había 12 de 30 palabras o más sobre 1119
  # frases, y esas 12 se partieron en dos el 12-21.
  #
  # El techo es 29 porque 29 es exactamente la más larga que quedó
  # (`/para/llantera`). No guarda cupos libres: si baja, se baja el número.
  #
  # CÓMO MIDE, y por qué importó tanto. La primera versión de esta medición cortó
  # solo en `.` `!` `?` y dio cifras falsas: las listas `<li>`, las celdas de la
  # tabla de precios y el menú no terminan en punto, así que se pegaban en
  # «frases» de 190 palabras. `/precios` aparecía con 23,5 palabras por frase
  # cuando en realidad tenía 9,5. Por eso acá cada etiqueta de bloque
  # (`</li>`, `</p>`, `</td>`, `<br>`…) corta frase, y el corte acepta el cierre
  # de comillas: «…así.» era una frase sola y se contaba pegada a la siguiente.
  # También descarta todo lo anterior a `</head>`, para no contar el CSS.
  #
  # ALCANCE DECLARADO: el largo de una frase es una SEÑAL de dificultad, no la
  # dificultad. Una página de frases cortas puede seguir siendo confusa, y este
  # candado la dejaría pasar. Lo que impide es que vuelva a empeorar.
  larga=$(tr '\n' ' ' < /tmp/pagina.html \
    | sed 's/.*<\/head>//' \
    | sed -E 's#</(p|li|h[1-6]|td|th|div|nav|section|figcaption|dt|dd|caption|button|a|summary)>#\n#g; s#<br */?>#\n#g' \
    | sed 's/<[^>]*>/ /g; s/&[a-zA-Z#0-9]*;/ /g' \
    | awk '{ gsub(/[.!?]+["»'"'"')\]]* +/, "\n"); print }' \
    | awk 'NF>2 && NF>max { max=NF } END { print max+0 }')
  if [ "$larga" -gt 29 ]; then
    fallo "tiene una frase de $larga palabras (techo 29): cuesta leerla. Partirla en dos."
  else
    ok "ninguna frase pasa de 29 palabras (la más larga: $larga)"
  fi

  # ── Ninguna petición a otro dominio ─────────────────────────
  #
  # Existe porque `/privacidad` afirma en cuatro lugares «no tenemos analítica»
  # y «ninguna petición a terceros», y hasta el 2026-12-21 NINGUNA puerta lo
  # vigilaba: las ocho miden propiedades de la página —peso, títulos, desborde,
  # accesibilidad— y ninguna si la página le pide un byte a alguien más. Poner
  # un script de analítica volvía falsa esa página sin que nada fallara.
  #
  # Es una promesa cara de sostener y barata de romper: alojar la tipografía en
  # el propio dominio (§6) fue lo que permitió que `/privacidad` pasara de
  # explicar que Google recibe la IP a declarar que el navegador no contacta a
  # nadie. Un solo `<script src>` de un tercero tira eso y obliga a un aviso de
  # cookies.
  #
  # Se mide la PETICIÓN, no la mención: `src`, las hojas y precargas de
  # `<link>`, `@import` y los `<iframe>` piden bytes. Un `<a href>` a otro sitio
  # y la URL canónica NO piden nada, y por eso no cuentan — el sitio enlaza
  # `integranucleo.app` 46 veces y eso es navegación, no una petición.
  #
  # Alcance declarado: mira el HTML servido. Un tercero inyectado en tiempo de
  # ejecución por JavaScript no se ve acá — hoy el sitio no tiene ni un
  # `<script>`, así que no hay desde dónde inyectarlo.
  fuentes=$(grep -oE 'src="(https?:)?//[^"]*"' /tmp/pagina.html | wc -l | tr -d ' ')
  hojas=$(grep -oE '<link[^>]*rel="(stylesheet|preconnect|dns-prefetch|preload)"[^>]*>' /tmp/pagina.html | grep -cE 'href="(https?:)?//' | tr -d ' ')
  importa=$(grep -oE '@import[^;]*(https?:)?//' /tmp/pagina.html | wc -l | tr -d ' ')
  marcos=$(grep -o '<iframe' /tmp/pagina.html | wc -l | tr -d ' ')
  terceros=$((fuentes + hojas + importa + marcos))
  if [ "$terceros" -gt 0 ]; then
    fallo "pide $terceros recurso(s) a otro dominio: /privacidad promete «ninguna petición a terceros» y esto la vuelve falsa (src=$fuentes link=$hojas @import=$importa iframe=$marcos)"
  else
    ok "no le pide un byte a nadie más"
  fi

  # ── Un solo nombre para la capa de IA ──────────────────────
  #
  # Existe porque el 2026-12-20 el sitio resultó ser el ÚNICO lugar donde
  # vivía el nombre «Integra Intelligence»: cero apariciones en la estrategia
  # vigente y cero en el producto. El nombre que el dueño decidió el
  # 2026-10-30 para esa capa es «Diagnóstico Inteligente».
  #
  # Nadie lo había notado porque ninguna puerta compara el sitio con las
  # decisiones de producto: las ocho miden propiedades de la página —peso,
  # títulos, desborde, accesibilidad— y ninguna si lo que dice sigue siendo
  # lo que se decidió. Un nombre comercial se cambia una vez y vuelve solo
  # la próxima vez que alguien copie un bloque viejo.
  #
  # Alcance declarado: vigila que el nombre RETIRADO no vuelva. No comprueba
  # que el nuevo esté —la mayoría de las páginas no habla de esa capa, y
  # exigirlo las rompe a todas.
  if grep -q 'Integra Intelligence' /tmp/pagina.html; then
    fallo "usa el nombre retirado «Integra Intelligence»: la capa de IA se llama «Diagnóstico Inteligente» desde el 2026-10-30"
  else
    ok "sin el nombre retirado de la capa de IA"
  fi

  # ── Sin restos del generador ────────────────────────────────────────────
  #
  # Existe porque el 2026-09-10 /funciones salió a producción con la
  # representación literal de una tupla de Python dentro del HTML: comillas,
  # comas y secuencias `\n` visibles como texto en la página. Al armarla
  # separé los bloques con comas en vez de concatenarlos.
  #
  # Ni este candado ni la revisión de diseño lo vieron: el <h1> estaba, el
  # título estaba, el peso daba, y axe no se queja de un texto feo. Todos
  # miraban propiedades de la página y ninguno si el HTML era el que se quiso
  # escribir. Lo encontró una persona abriéndola.
  if grep -q '\\n' /tmp/pagina.html; then
    fallo "hay secuencias \\n literales en el HTML — resto del generador"
  else
    ok "sin restos del generador"
  fi

  # Etiquetas de bloque balanceadas.
  #
  # Reestructurando el home perdí un </section> al reemplazar un tramo del
  # archivo. El navegador no se queja: anida lo que sigue adentro, y la
  # sección pasó de 1.300 a 5.500 px con todas las que venían después
  # colgando de ella. Las demás comprobaciones daban verde —el <h1> estaba,
  # el peso daba, axe no ve nada— porque ninguna mira si la estructura cierra.
  # Es el mismo hueco que dejó pasar el HTML con \n literales.
  desbalance=""
  for eti in section div figure ol ul details; do
    abre=$(grep -o "<$eti[ >]" /tmp/pagina.html | wc -l | tr -d ' ')
    cierra=$(grep -o "</$eti>" /tmp/pagina.html | wc -l | tr -d ' ')
    if [ "$abre" != "$cierra" ]; then
      desbalance="$desbalance $eti($abre/$cierra)"
    fi
  done
  if [ -n "$desbalance" ]; then
    fallo "etiquetas sin cerrar —$desbalance (abre/cierra)"
  else
    ok "etiquetas de bloque balanceadas"

  # Lighthouse lleva su PROPIA lista de rutas en lighthouserc.json: la sexta copia
  # de la misma lista en este repo. `/para/llantera` se quedó fuera de ella sin
  # que nada lo notara, porque el candado de deriva de arriba compara el disco
  # contra PAGINAS y nunca miró ese archivo. Una página indexable que Lighthouse
  # no mide no tiene quien le vigile el rendimiento ni la accesibilidad, y el
  # verde de la puerta dice «pasó» sobre una lista incompleta.
  # Las `noindex` quedan fuera a propósito: /gracias y /plantillas/listas no se
  # indexan, así que tampoco se miden.
  if ! grep -q '<meta name="robots"[^>]*noindex' /tmp/pagina.html; then
    if [ "$ruta" = "/" ]; then buscar='localhost:4173/"'; else buscar="localhost:4173${ruta}\""; fi
    if grep -qF "$buscar" "$raiz/lighthouserc.json"; then
      ok "Lighthouse la mide"
    else
      fallo "es indexable y no está en lighthouserc.json: nadie mide su rendimiento ni su accesibilidad. Agregarla a la lista de urls."
    fi
  fi
  fi
  fi
done

echo
if [ "$fallas" -gt 0 ]; then echo "FALLA · $fallas comprobación(es)"; exit 1; fi
echo "OK · todas las comprobaciones pasaron"
