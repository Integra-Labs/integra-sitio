#!/usr/bin/env bash
# Toda lista de rutas del repo cubre todo el sitio, o declara por qué no.
#
# La misma lista de 22 rutas vive copiada en SEIS archivos, y cada copia es una
# puerta distinta. Eso se cobró cuatro huecos, los cuatro encontrados el mismo
# día y ninguno por un rojo del CI:
#
#   · lighthouserc.json no medía /para/llantera — indexable, enlazada desde el
#     selector de la portada, sin nadie vigilándole rendimiento ni accesibilidad.
#   · el-menu-se-ve.mjs no miraba las 6 páginas de /recursos y /plantillas, que
#     tienen <nav> con 4 o 5 enlaces. Esa puerta nació porque el menú de
#     escritorio estuvo INVISIBLE SIETE DÍAS en producción y lo encontró el dueño
#     mirando la página. En esas seis podía repetirse igual.
#   · titulos-mismo-tamano.mjs no comparaba los 2 h2 de /plantillas/listas.
#   · axe no medía /gracias ni /plantillas/listas, que son —según
#     api/lead.js:27— los DOS destinos del formulario: el 100 % de los leads
#     aterriza en una de las dos. Están en `noindex` porque son páginas de
#     destino, no porque nadie las vea.
#
# El modo de falla es siempre el mismo y es el caro: una página fuera de una
# lista es INVISIBLE, no rota. El verde dice «pasó» sobre una lista incompleta.
set -uo pipefail
cd "$(dirname "$0")/.."
fallas=0
fallo() { echo "  ✗ $1"; fallas=$((fallas+1)); }
ok()    { echo "  ✓ $1"; }

# Las rutas que el sitio realmente sirve, derivadas del disco. Única fuente.
disco=$(find . -name '*.html' -not -path './node_modules/*' -not -path './.git/*' \
  | sed 's|^\./||; s|\.html$||; s|^index$|/|; s|^\([^/]\)|/\1|; s|/index$||' | sort -u)
echo "El sitio sirve $(echo "$disco" | wc -l | tr -d ' ') rutas."
echo

# Las que NO se indexan. Única exclusión legítima, y solo para Lighthouse.
noindex=$(for r in $disco; do
  f=$([ "$r" = "/" ] && echo index.html || echo "${r#/}.html")
  if [ -f "$f" ] && grep -q '<meta name="robots"[^>]*noindex' "$f"; then echo "$r"; fi
done | sort -u)

comparar() { # nombre · lista · exclusiones
  local nombre="$1" lista="$2" excl="${3:-}" esperado faltan
  esperado=$(comm -23 <(echo "$disco") <(echo "$excl" | sort -u))
  faltan=$(comm -23 <(echo "$esperado") <(echo "$lista" | sort -u))
  if [ -n "$faltan" ]; then
    fallo "$nombre no cubre: $(echo "$faltan" | tr '\n' ' ')— agregarlas a su lista."
  else
    ok "$nombre cubre sus $(echo "$esperado" | wc -l | tr -d ' ') rutas"
  fi
}

rutas_mjs() { sed -n '/const RUTAS/,/^]/p' "$1" | grep -oE "'/[a-z0-9/-]*'" | tr -d "'" | sort -u; }

comparar "verificar.sh (PAGINAS)" \
  "$(sed -n 's/^PAGINAS=(\(.*\))$/\1/p' scripts/verificar.sh | tr ' ' '\n' | grep '^/' | sort -u)"
comparar "sin-desborde.mjs"          "$(rutas_mjs scripts/sin-desborde.mjs)"
comparar "el-menu-se-ve.mjs"         "$(rutas_mjs scripts/el-menu-se-ve.mjs)"
comparar "titulos-mismo-tamano.mjs"  "$(rutas_mjs scripts/titulos-mismo-tamano.mjs)"
comparar "axe (calidad.yml)" \
  "$(sed -n '/Accesibilidad (axe)/,/^      - name:/p' .github/workflows/calidad.yml \
     | grep -oE 'localhost:4173[a-z0-9/-]*' | sed 's|localhost:4173||; s|^$|/|' | sort -u)"
# Lighthouse es la única con exclusión: lo que no se indexa no se mide.
comparar "lighthouserc.json" \
  "$(sed -n '/"url": \[/,/\]/p' lighthouserc.json \
     | grep -oE 'localhost:4173[a-z0-9/-]*' | sed 's|localhost:4173||; s|^$|/|' | sort -u)" \
  "$noindex"

echo
# Exentas, y por qué. Si mañana nace una séptima lista, la guardia de abajo
# obliga a decidir acá si cubre el sitio o por qué no.
ok "hojas-en-una-pagina.mjs exenta: mide solo las plantillas imprimibles"
ok "el-filtro-de-spam.mjs exenta: prueba el formulario, no páginas"
declaradas="sin-desborde el-menu-se-ve titulos-mismo-tamano hojas-en-una-pagina el-filtro-de-spam"
for f in scripts/*.mjs; do
  b=$(basename "$f" .mjs)
  grep -q 'const RUTAS' "$f" || continue
  case " $declaradas " in *" $b "*) : ;;
    *) fallo "$b.mjs define su propia lista de rutas y no está declarado en este candado. Decidir si cubre el sitio o por qué no." ;;
  esac
done
echo
[ "$fallas" -eq 0 ] && echo "OK · las seis listas cubren el sitio" || { echo "FALLA · $fallas lista(s) con huecos"; exit 1; }
