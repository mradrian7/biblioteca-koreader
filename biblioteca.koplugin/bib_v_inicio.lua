--[[
Inicio en dos páginas que se pasan deslizando.
Página 1, de arriba abajo: saludo; frase del día grande (sin caja); seguir leyendo con
sus datos de lectura; «También estás leyendo» (hasta 3 libros más, en fila); y dos
columnas: recién agregados en lista y el recuadro de Sorpréndeme (portada, título y
autor, con un dado pequeño abajo a la derecha para cambiar de libro). Letra mínima: 26 px.
El RSS no está aquí: se llega desde «Prensa» en la barra de abajo.
Tocar un título o una portada abre la ficha del libro (vista previa con sus estadísticas);
mantenerlo pulsado lo abre directamente. Solo «Continuar» y la portada grande de seguir
leyendo abren el libro con un toque.
Página 2 («Tu lectura»), solo resultados (nada de pronósticos), sin cajas y con rayas
finas entre bloques: hoy, esta semana (desde el lunes) y este mes (desde el 1), con
tiempo y páginas; la semana día a día comparada con la anterior; racha, ritmo y horas
del año; actividad en cuadritos (tipo GitHub) con una frase; y los terminados del año en
pequeño (meta opcional y portaditas). Tocar los terminados fija la meta.
]]

local Blitbuffer = require("ffi/blitbuffer")
local D = require("bib_datos")
local U = require("bib_ui")

local V = {}

function V.paginas() return 2 end

local GRIS_BARRA = Blitbuffer.Color8(0x99)
local HUECO_MOD = 20 -- entre módulos

--- «25 min», «2 h», «1 h 20».
local function corta(seg)
    seg = math.floor((seg or 0) + 0.5)
    local h, m = math.floor(seg / 3600), math.floor((seg % 3600) / 60)
    if h == 0 then return m .. " min" end
    if m == 0 then return h .. " h" end
    return h .. " h " .. m
end

-- Página 1 ------------------------------------------------------------------------------

--- Frase del día: sin caja ni título, con una raya a la izquierda. Tocarla cambia de frase.
local function frase(P)
    local f = require("bib_frases").del_dia()
    local ancho = P.CW - U.px(26)
    local tam = (#f.texto <= 60) and 38 or 33
    local hijos = { U.parrafo("«" .. f.texto .. "»", "serif_ita", tam, ancho, { lineas_max = 2, interlineado = 0.12 }) }
    if f.autor then
        table.insert(hijos, U.hueco_v(6))
        table.insert(hijos, U.linea(f.autor, "sans", 26, { color = U.GRIS_TEXTO, ancho_max = ancho }))
    end
    local texto = U.columna(hijos)
    local bloque = U.fila({ U.rect(U.px(6), texto:getSize().h, U.NEGRO, U.px(3)), U.hueco_h(20), texto }, "top")
    return U.tocable(bloque, function()
        require("bib_frases").siguiente()
        P:reconstruir("ui")
    end)
end

--- Fila de datos dentro de la tarjeta negra: etiqueta gris arriba y valor blanco.
local function datos_lectura(libro, ancho)
    local st = D.libro_stats(libro)
    local celdas = {}
    if st.hoy then table.insert(celdas, { "Hoy", st.hoy > 0 and corta(st.hoy) or "0 min" }) end
    if st.tiempo then table.insert(celdas, { "En este libro", corta(st.tiempo) }) end
    if st.ritmo then table.insert(celdas, { "Ritmo", math.floor(st.ritmo + 0.5) .. " pág/h" }) end
    if st.termina then
        local t = os.date("*t", st.termina)
        table.insert(celdas, { "Terminas", "~" .. t.day .. " " .. D.MESES_CORTOS[t.month] })
    else
        local restante = D.tiempo_restante(libro)
        if restante then table.insert(celdas, { "Quedan", corta(restante) }) end
    end
    if #celdas == 0 then return nil end
    local w = math.floor(ancho / #celdas)
    local fila = U.fila({}, "top")
    for i, c in ipairs(celdas) do
        local cw = (i == #celdas) and (ancho - w * (#celdas - 1)) or w
        table.insert(fila, U.caja({ ancho = cw }, U.columna({
            U.etiqueta(c[1], U.GRIS_CLARO, 26),
            U.hueco_v(4),
            U.linea(c[2], "sans_neg", 32, { color = U.BLANCO, ancho_max = cw - U.px(12) }),
        })))
    end
    return fila
end

local function seguir_leyendo(P, libro)
    local ancho = P.CW
    local rel = U.px(28)
    local iw = ancho - 2 * rel
    if not libro then
        local contenido = U.columna({
            U.etiqueta("Seguir leyendo", U.GRIS_CLARO),
            U.hueco_v(24),
            U.parrafo("Todavía no has abierto ningún libro en KOReader.", "serif_neg", 44, iw,
                { color = U.BLANCO, fondo = U.NEGRO }),
            U.hueco_v(30),
            U.boton("Sorpréndeme", function() P:ir("sorpresa", { ruta = false, sin_resultado = false }) end,
                { invertido_sobre_negro = true }),
        })
        return U.caja({ ancho = ancho, fondo = U.NEGRO, radio = U.px(24), relleno = rel }, contenido)
    end
    D.estado(libro)
    if not D.extra(libro, true) then P:anotar_sin_portada(libro) end
    local ph = U.px(230)
    local pw = math.floor(ph * 2 / 3)
    local portada = U.portada(libro, pw, ph, { tam_titulo = 30, color_borde = U.BLANCO, estilo = 2 })
    local col_w = iw - pw - U.px(30)
    local titulo = U.parrafo(libro.titulo, "serif_neg", 40, col_w,
        { color = U.BLANCO, fondo = U.NEGRO, lineas_max = 2, interlineado = 0.08 })
    local autor = U.linea(libro.autor or "", "sans", 28, { color = U.GRIS_CLARO, ancho_max = col_w })
    local pct = U.linea(D.porcentaje(libro.porcentaje), "sans_neg", 32, { color = U.BLANCO })
    local barra = U.barra(col_w - pct:getSize().w - U.px(18), U.px(14), libro.porcentaje or 0, U.GRIS_MEDIO, U.BLANCO)
    local boton = U.boton("Continuar", function() P:abrir_libro(libro) end,
        { invertido_sobre_negro = true, icono = "play", lado_icono = 24, alto = 72, tam = 30 })
    local bloques = {
        U.etiqueta("Seguir leyendo", U.GRIS_CLARO, 26),
        U.tocable(U.columna({ titulo, U.hueco_v(6), autor }), function() P:ver_libro(libro) end,
            function() P:abrir_libro(libro) end),
        U.fila({ pct, U.hueco_h(18), barra }),
        boton,
    }
    local suma = 0
    for _, b in ipairs(bloques) do suma = suma + b:getSize().h end
    local hueco = math.max(U.px(8), math.floor((ph - suma) / (#bloques - 1)))
    local col = {}
    for i, b in ipairs(bloques) do
        table.insert(col, b)
        if i < #bloques then table.insert(col, U.hueco_v_px(hueco)) end
    end
    local hijos = {
        U.fila({ U.tocable(portada, function() P:abrir_libro(libro) end, function() P:ver_libro(libro) end),
            U.hueco_h(30), U.columna(col) }, "top"),
    }
    local datos = datos_lectura(libro, iw)
    if datos then
        table.insert(hijos, U.hueco_v(20))
        table.insert(hijos, U.rect(iw, U.px(2), U.GRIS_MEDIO))
        table.insert(hijos, U.hueco_v(16))
        table.insert(hijos, datos)
    end
    return U.caja({ ancho = ancho, fondo = U.NEGRO, radio = U.px(24), relleno = rel }, U.columna(hijos))
end

-- Ritmo de la página: todas las secciones llevan el mismo encabezado (etiqueta de 26 px,
-- con enlace opcional a la derecha) y el mismo aire hasta su contenido.
local GAP_ETQ = 14

local function encabezado(texto, ancho, enlace, al_tocar)
    local etq = U.etiqueta(texto, nil, 26)
    if not enlace then return U.caja({ ancho = ancho }, etq) end
    return U.extremos(etq, U.tocable(U.linea(enlace, "sans_neg", 26), al_tocar), ancho, "bottom")
end

--- «También estás leyendo»: los otros libros en curso (hasta 3) en una fila, con portada,
--- título, autor y avance. Tocar abre el libro; mantener, su ficha. nil si no hay.
local function recien_abiertos(P, actual)
    local libros = {}
    for _, h in ipairs(D.historial(12)) do
        local l = h.libro
        D.estado(l)
        if l.estado ~= "terminado" and (not actual or l.ruta ~= actual.ruta) then
            table.insert(libros, l)
            if #libros >= 3 then break end
        end
    end
    if #libros == 0 then return nil end
    local sep = U.px(24)
    local w = math.floor((P.CW - 2 * sep) / 3)
    local ph = U.px(132)
    local pw = math.floor(ph * 2 / 3)
    local tw = w - pw - U.px(16)
    local fila = U.fila({}, "top")
    for i, l in ipairs(libros) do
        if not D.extra(l, true) then P:anotar_sin_portada(l) end
        local pct = U.linea(D.porcentaje(l.porcentaje), "sans_neg", 26)
        local textos = U.columna({
            U.parrafo(l.titulo, "serif_neg", 28, tw, { lineas_max = 2, interlineado = 0.04 }),
            U.linea(l.autor or "", "sans", 26, { color = U.GRIS_TEXTO, ancho_max = tw }),
            U.hueco_v(8),
            U.fila({ pct, U.hueco_h(10), U.barra(tw - pct:getSize().w - U.px(10), U.px(10), l.porcentaje or 0,
                U.GRIS_PISTA, U.NEGRO) }, "center"),
        })
        local tarjeta = U.fila({ U.portada(l, pw, ph, { tam_titulo = 18, tam_autor = 10, relleno = 8, lineas_titulo = 5 }),
            U.hueco_h(16), U.caja({ ancho = tw, alto = math.max(ph, textos:getSize().h) }, textos) }, "top")
        if i > 1 then table.insert(fila, U.hueco_h_px(sep)) end
        table.insert(fila, U.tocable(tarjeta, function() P:ver_libro(l) end, function() P:abrir_libro(l) end))
    end
    return U.columna({ encabezado("También estás leyendo", P.CW), U.hueco_v(GAP_ETQ), fila })
end

--- Recién agregados en lista: portada pequeña, título y autor. Caben las filas que entren
--- en `alto`. Tocar abre el libro; mantener, su ficha.
local function recien_agregados(P, ancho, alto)
    local total = #D.libros()
    local cab = encabezado("Recién agregados", ancho, "Ver los " .. total .. " ›", function()
        P:ir("libros", { orden = "agregados", pagina = 1 })
    end)
    local ph, sep = U.px(78), U.px(16)
    local pw = math.floor(ph * 2 / 3)
    local tw = ancho - pw - U.px(16)
    local libre = alto - cab:getSize().h - U.px(GAP_ETQ)
    local n = math.max(1, math.min(5, math.floor((libre + sep) / (ph + sep))))
    local hijos = { cab, U.hueco_v(GAP_ETQ) }
    for i, l in ipairs(D.recien_agregados(n)) do
        if not D.extra(l, true) then P:anotar_sin_portada(l) end
        local textos = U.columna({
            U.linea(l.titulo, "serif_neg", 27, { ancho_max = tw }),
            U.linea(l.autor or "", "sans", 26, { color = U.GRIS_TEXTO, ancho_max = tw }),
        })
        local fila = U.fila({ U.portada(l, pw, ph, { tam_titulo = 11, tam_autor = 7, relleno = 5, lineas_titulo = 4 }),
            U.hueco_h(16), U.caja({ ancho = tw, alto = ph, valinear = "center" }, textos) }, "top")
        if i > 1 then table.insert(hijos, U.hueco_v_px(sep)) end
        table.insert(hijos, U.tocable(fila, function() P:ver_libro(l) end, function() P:abrir_libro(l) end))
    end
    return U.columna(hijos)
end

-- Dado dibujado (cara de 1 a 6 puntos) --------------------------------------------------

local Geom = require("ui/geometry")
local Widget = require("ui/widget/widget")
local PUNTOS_DADO = { { 5 }, { 1, 9 }, { 1, 5, 9 }, { 1, 3, 7, 9 }, { 1, 3, 5, 7, 9 }, { 1, 3, 4, 6, 7, 9 } }
local Dado = Widget:extend{ lado = 100, cara = 5 }
function Dado:getSize() return Geom:new{ w = self.lado, h = self.lado } end
function Dado:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.lado, h = self.lado }
    local l, b = self.lado, U.px(4)
    local r = math.floor(l * 0.2)
    bb:paintRoundedRect(x, y, l, l, U.NEGRO, r)
    bb:paintRoundedRect(x + b, y + b, l - 2 * b, l - 2 * b, U.BLANCO, r - b)
    local d = math.floor(l * 0.17)
    for _, i in ipairs(PUNTOS_DADO[self.cara] or PUNTOS_DADO[5]) do
        local f, c = math.floor((i - 1) / 3), (i - 1) % 3
        local cx = x + math.floor(l * (0.25 + 0.25 * c))
        local cy = y + math.floor(l * (0.25 + 0.25 * f))
        bb:paintRoundedRect(cx - math.floor(d / 2), cy - math.floor(d / 2), d, d, U.NEGRO, math.floor(d / 2))
    end
end


--- Sorpréndeme en un recuadro: «Sorpréndeme ›» (lleva a la pantalla con filtros) y un
--- libro sin empezar al azar con portada, título y autor. Tocar portada o título lo abre;
--- mantener, su ficha. Un dado pequeño en la esquina de abajo a la derecha elige otro.
local function modulo_sorpresa(P, e, ancho, alto)
    local libro = e.sorpresa and D.libro(e.sorpresa)
    if not libro then
        libro = D.sorpresa({ sin_empezar = true }) or D.sorpresa({})
        e.sorpresa = libro and libro.ruta
    end
    local cara = e.cara_dado or ((libro and #libro.ruta or 4) % 6 + 1)
    local function tirar()
        local nuevo = D.sorpresa({ sin_empezar = true }, libro and { [libro.ruta] = true } or nil)
        e.sorpresa = nuevo and nuevo.ruta
        local otra = math.random(1, 5)
        e.cara_dado = (otra >= cara) and (otra + 1) or otra -- nunca la misma cara
        P:reconstruir("ui")
    end
    -- encabezado fuera del recuadro, a la misma altura que el de recién agregados
    local cab = U.tocable(encabezado("Sorpréndeme ›", ancho), function()
        P:ir("sorpresa", { ruta = libro and libro.ruta or false, motivo = false, sin_resultado = false })
    end)
    local alto_caja = alto - cab:getSize().h - U.px(GAP_ETQ)
    local rel = 20
    local iw = ancho - 2 * U.px(rel) - 2 * U.px(3)
    local ih = alto_caja - 2 * U.px(rel) - 2 * U.px(3)
    local caja
    if not libro then
        caja = P:modulo(ancho, alto_caja,
            U.parrafo("No hay libros en la carpeta.", "sans", 26, iw, { color = U.GRIS_TEXTO }), { relleno = rel })
    else
        D.estado(libro)
        if not D.extra(libro, true) then P:anotar_sin_portada(libro) end
        local function abrir() P:abrir_libro(libro) end
        local function ficha() P:ver_libro(libro) end
        local sombra = U.px(5)
        local ph = ih - sombra
        local pw = math.floor(ph * 2 / 3)
        local portada = U.tocable(U.portada(libro, pw, ph,
            { sombra = sombra, tam_titulo = 20, tam_autor = 11, relleno = 10, lineas_titulo = 5 }), ficha, abrir)
        local tw = iw - pw - sombra - U.px(18)
        -- dado pequeño en la esquina; la zona táctil es más grande que el dibujo
        local dado = U.tocable(U.caja({ ancho = U.px(72), alto = U.px(72), alinear = "right", valinear = "bottom" },
            Dado:new{ lado = U.px(48), cara = cara }), tirar)
        -- título y autor con las líneas que quepan sobre el dado
        local textos
        for _, l in ipairs({ { 3, 2 }, { 2, 2 }, { 2, 1 }, { 1, 1 } }) do
            if textos and textos.free then textos:free() end
            textos = U.tocable(U.columna({
                U.parrafo(libro.titulo, "serif_neg", 28, tw, { lineas_max = l[1], interlineado = 0.04 }),
                U.hueco_v(6),
                U.parrafo(libro.autor or "", "sans", 26, tw, { lineas_max = l[2], color = U.GRIS_TEXTO }),
            }), ficha, abrir)
            if textos:getSize().h + dado:getSize().h <= ph + sombra then break end
        end
        local columna = U.columna({
            textos,
            U.hueco_v_px(math.max(0, ph + sombra - textos:getSize().h - dado:getSize().h)),
            U.caja({ ancho = tw, alinear = "right" }, dado),
        })
        caja = P:modulo(ancho, alto_caja, U.fila({ portada, U.hueco_h(18), columna }, "top"), { relleno = rel })
    end
    return U.columna({ cab, U.hueco_v(GAP_ETQ), caja })
end

local function pagina1(P, e)
    local abajo = {
        U.caja({ ancho = P.CW, alinear = "center" }, U.puntos(2, 1, "desliza para ver tus estadísticas")),
        U.hueco_v(20),
        P:nav("inicio"),
    }
    local actual = D.leyendo_ahora()
    -- Grupos: el saludo y la frase van juntos (poco aire); entre grupos, el mismo aire.
    local saludo = U.columna({ P:cabecera(D.saludo()), U.hueco_v(10), frase(P) })
    local grupos = { saludo, seguir_leyendo(P, actual) }
    local abiertos = recien_abiertos(P, actual)
    if abiertos then table.insert(grupos, abiertos) end
    -- Ritmo: entre grupos el mismo aire (de 20 a 40 px); antes de los puntos, 24 px.
    local GAP_MIN, GAP_MAX, AIRE_FINAL = U.px(20), U.px(40), U.px(24)
    local alto_util = P.H - P.PAD_T - P.PAD_B
    local fijo = AIRE_FINAL
    for _, w in ipairs(grupos) do fijo = fijo + w:getSize().h end
    for _, w in ipairs(abajo) do fijo = fijo + w:getSize().h end
    local huecos = #grupos -- uno entre cada grupo, contando la fila final
    -- Fila final: recién agregados (más ancha) y Sorpréndeme, con encabezados alineados
    -- y las dos columnas terminando a la misma altura.
    local alto = math.max(U.px(220), math.min(U.px(330), alto_util - fijo - huecos * GAP_MIN))
    local sep = U.px(28)
    local ancho_sor = math.floor((P.CW - sep) * 0.38)
    local ancho_rec = P.CW - sep - ancho_sor
    local lista = recien_agregados(P, ancho_rec, alto)
    local final = U.fila({ lista, U.hueco_h_px(sep),
        modulo_sorpresa(P, e, ancho_sor, lista:getSize().h) }, "top")
    table.insert(grupos, final)
    local gap = math.floor((alto_util - fijo - final:getSize().h) / huecos)
    gap = math.max(GAP_MIN, math.min(GAP_MAX, gap))
    local arriba = {}
    for i, g in ipairs(grupos) do
        if i > 1 then table.insert(arriba, U.hueco_v_px(gap)) end
        table.insert(arriba, g)
    end
    table.insert(abajo, 1, U.hueco_v_px(AIRE_FINAL))
    return P:componer(arriba, abajo)
end

-- Página 2 ------------------------------------------------------------------------------

-- Racha como cuadritos de GitHub: una columna por semana, una fila por día (lunes
-- arriba). Cuanto más tiempo de lectura ese día, más oscuro el cuadrito.

local NIVELES = { -- { desde segundos, color }
    { 90 * 60, U.NEGRO },                    -- 90 min o más
    { 60 * 60, U.GRIS_MEDIO },               -- 60 a 90 min: gris oscuro
    { 30 * 60, Blitbuffer.Color8(0x99) },    -- 30 a 60 min: gris medio
    { 1, U.GRIS_PISTA },                     -- menos de 30 min: gris claro
}

local function cuadrito(lado, segundos, es_hoy)
    local radio = U.px(6)
    for _, n in ipairs(NIVELES) do
        if segundos >= n[1] then return U.rect(lado, lado, n[2], radio) end
    end
    if es_hoy then return U.rect(lado, lado, U.NEGRO, radio, U.px(3)) end
    return U.rect(lado, lado, U.GRIS_SOMBRA, radio, U.px(2))
end

local CELDA, HUECO, COL_DIAS = 26, 5, 36

--- Semanas que caben en el ancho interior del módulo.
local function semanas_que_caben(iw)
    return math.floor((iw - U.px(COL_DIAS) + U.px(HUECO)) / (U.px(CELDA) + U.px(HUECO)))
end

local function cuadricula(est)
    local lado, hueco = U.px(CELDA), U.px(HUECO)
    local paso = lado + hueco
    local letras = { "L", "", "X", "", "V", "", "D" }
    -- Fila de meses: el nombre va sobre la semana donde cae el día 1.
    local candidatos = {}
    local t_hoy = os.time()
    for s = 1, est.semanas do
        for d = 1, 7 do
            local k = (s - 1) * 7 + d
            local f = os.date("*t", t_hoy + (k - est.mapa_hoy) * 86400)
            if f.day == 1 or (s == 1 and d == 1) then
                table.insert(candidatos, { s = s, mes = D.MESES_CORTOS[f.month], dia = f.day })
            end
        end
    end
    -- El mes de la primera columna se omite si el siguiente empieza muy cerca.
    if #candidatos > 1 and candidatos[1].dia ~= 1 and candidatos[2].s - candidatos[1].s < 3 then
        table.remove(candidatos, 1)
    end
    local meses = U.fila({ U.hueco_h(COL_DIAS) }, "bottom")
    local usado, ultimo = 0, -10
    for _, c in ipairs(candidatos) do
        if c.s - ultimo >= 3 then
            local x = (c.s - 1) * paso
            local w = U.linea(c.mes, "sans", 26, { color = U.GRIS_TEXTO })
            table.insert(meses, U.hueco_h_px(x - usado))
            table.insert(meses, w)
            usado = x + w:getSize().w
            ultimo = c.s
        end
    end
    local filas = {}
    for d = 1, 7 do
        local fila = U.fila({ U.caja({ ancho = U.px(COL_DIAS), alto = lado, valinear = "center" },
            U.linea(letras[d], "sans_neg", 26)) }, "center")
        for s = 1, est.semanas do
            local k = (s - 1) * 7 + d
            if k <= est.mapa_hoy then
                table.insert(fila, cuadrito(lado, est.mapa[k], k == est.mapa_hoy))
            else
                table.insert(fila, U.hueco_h_px(lado))
            end
            if s < est.semanas then table.insert(fila, U.hueco_h_px(hueco)) end
        end
        table.insert(filas, fila)
        if d < 7 then table.insert(filas, U.hueco_v_px(hueco)) end
    end
    return U.columna({ meses, U.hueco_v(6), U.columna(filas) })
end

local function leyenda()
    local lado = U.px(20)
    local hijos = { U.linea("Menos", "sans", 26, { color = U.GRIS_TEXTO }), U.hueco_h(12) }
    local muestras = { 0, 60, 30 * 60, 60 * 60, 90 * 60 }
    for i, s in ipairs(muestras) do
        table.insert(hijos, cuadrito(lado, s))
        if i < #muestras then table.insert(hijos, U.hueco_h(4)) end
    end
    table.insert(hijos, U.hueco_h(12))
    table.insert(hijos, U.linea("Más", "sans", 26, { color = U.GRIS_TEXTO }))
    return U.fila(hijos, "center")
end

local function sin_estadisticas(P)
    return U.columna({
        U.etiqueta("Actividad"), U.hueco_v(10),
        U.parrafo("Activa las estadísticas de lectura de KOReader para ver tus datos.", "sans", 26, P.CW,
            { color = U.GRIS_TEXTO }),
    })
end

--- Raya fina que separa los bloques (en vez de cajas con borde).
local function raya(ancho)
    return U.rect(ancho, U.px(2), U.GRIS_PISTA)
end

local DIAS_LETRA = { "L", "M", "X", "J", "V", "S", "D" }
local DIAS_LARGOS = { "lunes", "martes", "miércoles", "jueves", "viernes", "sábados", "domingos" }
local FRANJAS = { "de madrugada", "por la mañana", "por la tarde", "por la noche" }

--- Siete barras de esta semana (lunes primero); hoy en negro, los días que faltan apagados.
local function barras_semana(est, ancho, alto)
    local maximo = 0
    for i = 1, 7 do if est.dias[i] > maximo then maximo = est.dias[i] end end
    local slot = math.floor(ancho / 7)
    local bw = math.min(math.floor(slot * 0.46), U.px(36))
    local fila, pie = U.fila({}, "bottom"), U.fila({}, "top")
    for i = 1, 7 do
        local v = est.dias[i]
        local barra
        if v > 0 then
            barra = U.rect(bw, math.max(U.px(6), math.floor(alto * v / maximo)),
                i == est.hoy and U.NEGRO or GRIS_BARRA, U.px(4))
        elseif i <= est.hoy then
            barra = U.rect(bw, U.px(3), U.GRIS_PISTA)
        else
            barra = U.hueco_v_px(1)
        end
        table.insert(fila, U.caja({ ancho = slot, alto = alto, alinear = "center", valinear = "bottom" }, barra))
        local color = (i > est.hoy) and U.GRIS_SOMBRA or (i == est.hoy and U.NEGRO or U.GRIS_TEXTO)
        table.insert(pie, U.caja({ ancho = slot, alinear = "center" },
            U.linea(DIAS_LETRA[i], i == est.hoy and "sans_neg" or "sans", 26, { color = color })))
    end
    return U.columna({ fila, U.hueco_v(8), pie })
end

--- Esta semana comparada con la anterior hasta el mismo día.
local function comparacion(est)
    local base = (est.semanas - 1) * 7
    if base < 7 then return nil end
    local antes = 0
    for k = base - 7 + 1, base - 7 + est.hoy do antes = antes + (est.mapa[k] or 0) end
    local dif = est.semana - antes
    if est.semana == 0 and antes == 0 then return "Aún sin lecturas esta semana" end
    if antes == 0 then return "Más que la semana pasada a estas alturas" end
    if dif >= 60 then return corta(dif) .. " más que la semana pasada" end
    if dif <= -60 then return corta(-dif) .. " menos que la semana pasada" end
    return "Igual que la semana pasada"
end

local function cifra(ancho, etiqueta, valor, unidad, nota, tam)
    local fila = { U.linea(valor, "serif_neg", tam or 46) }
    if unidad and unidad ~= "" then
        table.insert(fila, U.hueco_h(8))
        table.insert(fila, U.linea(unidad, "sans", 26))
    end
    local col = U.columna({
        U.etiqueta(etiqueta, nil, 26),
        U.hueco_v(4),
        U.fila(fila, "bottom"),
        U.linea(nota or " ", "sans", 26, { color = U.GRIS_TEXTO, ancho_max = ancho > 0 and ancho or nil }),
    })
    if ancho > 0 then return U.caja({ ancho = ancho }, col) end
    return col
end

--- Tres columnas del mismo ancho separadas por rayas finas verticales.
local function fila_tres(P, columnas)
    local aire = U.px(24)
    local sep = 2 * aire + U.px(2)
    local w = math.floor((P.CW - 2 * sep) / 3)
    local alto = 0
    for _, c in ipairs(columnas) do alto = math.max(alto, c:getSize().h) end
    local fila = U.fila({}, "top")
    for i, c in ipairs(columnas) do
        table.insert(fila, U.caja({ ancho = (i == 3) and (P.CW - 2 * (w + sep)) or w }, c))
        if i < 3 then
            table.insert(fila, U.hueco_h_px(aire))
            table.insert(fila, U.rect(U.px(2), alto, U.GRIS_PISTA))
            table.insert(fila, U.hueco_h_px(aire))
        end
    end
    return fila
end

--- Hoy, esta semana (desde el lunes) y este mes (desde el 1): tiempo y páginas.
local function bloque_periodos(P, per)
    local function texto(x) return x.seg > 0 and corta(x.seg) or "0 min" end
    local function pags(x) return x.pag == 1 and "1 página" or (x.pag .. " páginas") end
    return fila_tres(P, {
        cifra(0, "Hoy", texto(per.hoy), nil, pags(per.hoy), 52),
        cifra(0, "Esta semana", texto(per.semana), nil, pags(per.semana), 52),
        cifra(0, "Este mes", texto(per.mes), nil, pags(per.mes), 52),
    })
end

--- La semana día a día (lunes a domingo) con la comparación con la semana pasada.
local function bloque_semana(P, est)
    local nota = comparacion(est)
    return U.columna({
        U.extremos(U.etiqueta("Tu semana"),
            U.linea(nota or " ", "sans", 26, { color = U.GRIS_TEXTO }), P.CW, "bottom"),
        U.hueco_v(12),
        barras_semana(est, P.CW, U.px(96)),
    })
end

--- Racha, ritmo y horas del año.
local function bloque_cifras(P, est, det, t)
    local anio_h = math.floor((t.segundos_anio or 0) / 3600 + 0.5)
    return fila_tres(P, {
        cifra(0, "Racha", tostring(est.racha), est.racha == 1 and "día" or "días",
            "récord: " .. (est.mejor_racha or 0) .. (est.mejor_racha == 1 and " día" or " días")),
        cifra(0, "Ritmo", det.ritmo and tostring(math.floor(det.ritmo + 0.5)) or "–", "pág/h",
            det.sesion and (corta(det.sesion) .. "/sesión") or nil),
        cifra(0, "Este año", tostring(anio_h), "h", "desde el 1 de enero"),
    })
end

--- Una frase: días leídos de los últimos 60 y, si se nota, el día y la franja preferidos.
local function frase_actividad(est, det)
    local desde = math.max(1, est.mapa_hoy - 59)
    local leidos = 0
    for k = desde, est.mapa_hoy do if (est.mapa[k] or 0) > 0 then leidos = leidos + 1 end end
    local total = est.mapa_hoy - desde + 1
    local texto = "Leíste " .. leidos .. " de los últimos " .. total .. " días"
    local dmax, vd = nil, 0
    for i, v in ipairs(det.por_dia or {}) do if v > vd then vd, dmax = v, i end end
    local fmax, vf = nil, 0
    for i, v in ipairs(det.franjas or {}) do if v > vf then vf, fmax = v, i end end
    if dmax and fmax then
        texto = texto .. ", sobre todo los " .. DIAS_LARGOS[dmax] .. " " .. FRANJAS[fmax]
    end
    return texto .. "."
end

local function bloque_actividad(P, est, det)
    return U.columna({
        U.extremos(U.etiqueta("Actividad"), leyenda(), P.CW, "center"),
        U.hueco_v(6),
        U.parrafo(frase_actividad(est, det), "sans", 26, P.CW, { color = U.GRIS_TEXTO, lineas_max = 2 }),
        U.hueco_v(14),
        U.caja({ ancho = P.CW, alinear = "center" }, cuadricula(est)),
    })
end

local MESES_LETRA = { "E", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D" }

--- Barras del tiempo leído por semana en el año, agrupadas por meses (más aire entre
--- meses), con la inicial del mes debajo. Esta semana en negro; las que vienen, vacías.
local function grafico_anio(sem, ancho, alto)
    local n = #sem.semanas
    local g, gm = U.px(2), U.px(8)
    local bw = math.max(1, math.floor((ancho - (n - 12) * g - 11 * gm) / n))
    -- Lo que sobra del redondeo se reparte en el aire entre meses, para llenar el ancho.
    gm = math.max(gm, math.floor((ancho - n * bw - (n - 12) * g) / 11))
    local maximo = math.max(sem.mejor, 1)
    local mes_actual = tonumber(os.date("%m"))
    local barras, pie = U.fila({}, "bottom"), U.fila({}, "top")
    for m = 1, 12 do
        local grupo = U.fila({}, "bottom")
        local cuantas = 0
        for k, x in ipairs(sem.semanas) do
            if x.mes == m then
                if cuantas > 0 then table.insert(grupo, U.hueco_h_px(g)) end
                local barra
                if k > sem.actual then
                    barra = U.hueco_v_px(1)
                elseif x.seg > 0 then
                    barra = U.rect(bw, math.max(U.px(4), math.floor(alto * x.seg / maximo)),
                        k == sem.actual and U.NEGRO or GRIS_BARRA, U.px(2))
                else
                    barra = U.rect(bw, U.px(3), U.GRIS_PISTA)
                end
                table.insert(grupo, U.caja({ ancho = bw, alto = alto, valinear = "bottom" }, barra))
                cuantas = cuantas + 1
            end
        end
        local gw = cuantas * bw + math.max(0, cuantas - 1) * g
        if m > 1 then
            table.insert(barras, U.hueco_h_px(gm))
            table.insert(pie, U.hueco_h_px(gm))
        end
        table.insert(barras, grupo)
        local color = (m > mes_actual) and U.GRIS_SOMBRA or (m == mes_actual and U.NEGRO or U.GRIS_TEXTO)
        table.insert(pie, U.caja({ ancho = gw, alinear = "center" },
            U.linea(MESES_LETRA[m], m == mes_actual and "sans_neg" or "sans", 20, { color = color })))
    end
    return U.columna({ barras, U.hueco_v(6), pie })
end

--- El año en dos mitades. A la izquierda, los terminados: la cifra con sus lomos en
--- una repisa al lado y la meta si hay. A la derecha, el tiempo leído por semana en
--- el año, agrupado por meses.
local function bloque_terminados(P, t, con_portadas)
    local anio = tonumber(os.date("%Y"))
    local aire = U.px(24)
    local sep = 2 * aire + U.px(2)
    local w = math.floor((P.CW - sep) / 2)
    local w2 = P.CW - sep - w

    -- Izquierda: terminados, la cifra y al lado los lomos de pie en una repisa, al estilo
    -- de la vista de lomos de Bookshelf (título y autor a lo largo del lomo). Tocar un
    -- lomo abre su ficha; el resto del bloque, la meta.
    local meta = D.meta_anual()
    local nota
    if meta then
        nota = t.anio >= meta and "Meta cumplida" or (t.anio .. " de " .. meta)
    elseif t.anterior > 0 then
        nota = t.anterior .. " en " .. (anio - 1)
    elseif t.anio == 0 then
        nota = "Toca para ponerte una meta"
    end
    local numero = U.columna({
        U.fila({ U.linea(tostring(t.anio), "serif_neg", 46), U.hueco_h(8),
            U.linea(t.anio == 1 and "libro" or "libros", "sans", 26) }, "bottom"),
        U.linea(nota or " ", "sans", 26, { color = U.GRIS_TEXTO }),
    })
    local izq = { U.etiqueta("Terminados en " .. anio, nil, 26), U.hueco_v(8) }
    local repisa
    if #t.libros_anio > 0 then
        local libros = {}
        for i, x in ipairs(t.libros_anio) do libros[i] = x.libro end
        repisa = U.repisa(libros, w - numero:getSize().w - U.px(24), U.px(con_portadas or 128),
            function(libro) P:ver_libro(libro) end)
    end
    if repisa then
        table.insert(izq, U.fila({ numero, U.hueco_h(24), repisa }, "center"))
    else
        table.insert(izq, numero)
    end
    if meta then
        table.insert(izq, U.hueco_v(8))
        table.insert(izq, U.barra(w, U.px(10), math.min(1, t.anio / meta), U.GRIS_PISTA, U.NEGRO))
    end
    local col_izq = U.tocable(U.caja({ ancho = w }, U.columna(izq)), function() P:elegir_meta() end)

    -- Derecha: tiempo por semana en el año, agrupado por meses, a la altura del bloque
    -- de la izquierda.
    local sem = D.semanas_anio()
    local cabeza = U.extremos(U.etiqueta("Por semana", nil, 26),
        U.linea(sem.mejor > 0 and ("mejor: " .. corta(sem.mejor)) or " ", "sans", 26, { color = U.GRIS_TEXTO }),
        w2, "bottom")
    local letras = U.linea("E", "sans", 20):getSize().h
    local alto_graf = math.max(U.px(60), col_izq:getSize().h - cabeza:getSize().h - U.px(12) - U.px(6) - letras)
    local col_der = U.columna({ cabeza, U.hueco_v(12), grafico_anio(sem, w2, alto_graf) })

    local alto = math.max(col_izq:getSize().h, col_der:getSize().h)
    return U.fila({
        col_izq,
        U.hueco_h_px(aire),
        U.rect(U.px(2), alto, U.GRIS_PISTA),
        U.hueco_h_px(aire),
        U.caja({ ancho = w2 }, col_der),
    }, "top")
end

local function pagina2(P)
    local est = D.estadisticas(semanas_que_caben(P.CW))
    local abajo = {
        U.caja({ ancho = P.CW, alinear = "center" }, U.puntos(2, 2)),
        U.hueco_v(20),
        P:nav("inicio"),
    }
    local grupos = { P:cabecera("Tu lectura") }
    local t = D.terminados()
    if est.disponible then
        local det = D.lectura_detalle()
        table.insert(grupos, bloque_periodos(P, D.periodos()))
        table.insert(grupos, bloque_semana(P, est))
        table.insert(grupos, bloque_cifras(P, est, det, t))
        table.insert(grupos, bloque_actividad(P, est, det))
    else
        table.insert(grupos, sin_estadisticas(P))
    end
    -- Aire entre bloques: igual para todos (de 16 a 30 px a cada lado de la raya).
    local alto_util = P.H - P.PAD_T - P.PAD_B
    local AIRE_FINAL = U.px(24)
    local function medir(lista)
        local h = AIRE_FINAL
        for _, w in ipairs(lista) do h = h + w:getSize().h end
        for _, w in ipairs(abajo) do h = h + w:getSize().h end
        return h
    end
    local MIN, MAX = U.px(16), U.px(30)
    local raya_h = U.px(2)
    local anio = bloque_terminados(P, t)
    table.insert(grupos, anio)
    local huecos = #grupos - 1
    local aire = math.floor((alto_util - medir(grupos) - huecos * raya_h) / (2 * huecos))
    aire = math.max(MIN, math.min(MAX, aire))
    local arriba = {}
    for i, g in ipairs(grupos) do
        if i > 1 then
            if i == 2 then
                table.insert(arriba, U.hueco_v_px(aire))
            else
                table.insert(arriba, U.hueco_v_px(aire))
                table.insert(arriba, raya(P.CW))
                table.insert(arriba, U.hueco_v_px(aire))
            end
        end
        table.insert(arriba, g)
    end
    table.insert(abajo, 1, U.hueco_v_px(AIRE_FINAL))
    return P:componer(arriba, abajo)
end

function V.construir(P, e)
    e.pagina = e.pagina or 1
    if e.pagina == 2 then return pagina2(P, e) end
    return pagina1(P, e)
end

return V
