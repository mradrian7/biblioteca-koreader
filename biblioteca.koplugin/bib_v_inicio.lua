--[[
Inicio en dos páginas que se pasan deslizando.
Página 1: frase del día (sin caja), seguir leyendo con sus datos de lectura,
los otros libros en curso («También estás leyendo»),
recién agregados y, a su lado, el cuadrado de Sorpréndeme (un libro sin empezar).
El RSS no está aquí: se llega desde «Prensa» en la barra de abajo.
Página 2 («Tu lectura»): racha en cuadritos (tipo GitHub), cifras, gráficos por día de
la semana y momento del día, y libros terminados en el año, mes a mes.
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
    local tam = (#f.texto <= 90) and 30 or 27
    local hijos = { U.parrafo("«" .. f.texto .. "»", "serif_ita", tam, ancho, { lineas_max = 2, interlineado = 0.15 }) }
    if f.autor then
        table.insert(hijos, U.hueco_v(4))
        table.insert(hijos, U.linea(f.autor, "sans", 22, { color = U.GRIS_TEXTO, ancho_max = ancho }))
    end
    local texto = U.columna(hijos)
    local bloque = U.fila({ U.rect(U.px(5), texto:getSize().h, U.NEGRO, U.px(2)), U.hueco_h(21), texto }, "top")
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
            U.etiqueta(c[1], U.GRIS_CLARO, 22),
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
    local ph = U.px(290)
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
        U.etiqueta("Seguir leyendo", U.GRIS_CLARO),
        U.tocable(U.columna({ titulo, U.hueco_v(6), autor }), function() P:abrir_libro(libro) end,
            function() P:ver_libro(libro) end),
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

--- Recién abiertos: los otros libros en curso (hasta 3), con portada pequeña, título,
--- avance y cuándo se abrió. Tocar abre el libro; mantener, su ficha. nil si no hay.
local function recien_abiertos(P, actual)
    local libros = {}
    for _, h in ipairs(D.historial(12)) do
        local l = h.libro
        D.estado(l)
        if l.estado ~= "terminado" and (not actual or l.ruta ~= actual.ruta) then
            table.insert(libros, { libro = l, cuando = h.cuando })
            if #libros >= 3 then break end
        end
    end
    if #libros == 0 then return nil end
    local sep = U.px(16)
    local n = 3
    local w = math.floor((P.CW - (n - 1) * sep) / n)
    local ph = U.px(126)
    local pw = math.floor(ph * 2 / 3)
    local tw = w - pw - U.px(14)
    local fila = U.fila({}, "top")
    for i, h in ipairs(libros) do
        local l = h.libro
        if not D.extra(l, true) then P:anotar_sin_portada(l) end
        local pct = U.linea(D.porcentaje(l.porcentaje), "sans_neg", 22)
        local textos = U.columna({
            U.parrafo(l.titulo, "serif_neg", 24, tw, { lineas_max = 2, interlineado = 0.06 }),
            U.linea(l.autor or "", "sans", 22, { color = U.GRIS_TEXTO, ancho_max = tw }),
            U.hueco_v(8),
            U.fila({ pct, U.hueco_h(8), U.barra(tw - pct:getSize().w - U.px(8), U.px(10), l.porcentaje or 0,
                U.GRIS_PISTA, U.NEGRO) }),
            U.linea(D.hace(h.cuando), "sans", 22, { color = U.GRIS_TEXTO }),
        })
        local tarjeta = U.fila({ U.portada(l, pw, ph, { tam_titulo = 16, tam_autor = 9, relleno = 8, lineas_titulo = 5 }),
            U.hueco_h(14), U.caja({ ancho = tw, alto = ph, valinear = "center" }, textos) }, "top")
        if i > 1 then table.insert(fila, U.hueco_h_px(sep)) end
        table.insert(fila, U.tocable(tarjeta, function() P:abrir_libro(l) end, function() P:ver_libro(l) end))
    end
    return U.columna({ U.etiqueta("También estás leyendo"), U.hueco_v(12), fila })
end

local SEP_REC = 14 -- entre portadas de recién agregados

--- Cuántas portadas de recién agregados caben en `ancho` con `alto_portada`, y su ancho.
local function medidas_recientes(ancho, alto_portada)
    local sep = U.px(SEP_REC)
    local col_w = math.floor(alto_portada * 2 / 3)
    local n = math.max(2, math.min(6, math.floor((ancho + sep) / (col_w + sep))))
    return n, col_w, n * col_w + (n - 1) * sep
end

--- Recién agregados: n portadas de col_w × alto_portada; tocar la portada abre el libro.
local function recien_agregados(P, n, col_w, alto_portada)
    local sep = U.px(SEP_REC)
    local ancho = n * col_w + (n - 1) * sep
    local total = #D.libros()
    local cab = U.extremos(U.etiqueta("Recién agregados"),
        U.tocable(U.linea("Ver los " .. total .. " ›", "sans_neg", 24), function()
            P:ir("libros", { orden = "agregados", pagina = 1 })
        end), ancho, "bottom")
    local fila = U.fila({}, "top")
    for i, l in ipairs(D.recien_agregados(n)) do
        if not D.extra(l, true) then P:anotar_sin_portada(l) end
        local tarjeta = U.columna({
            U.portada(l, col_w, alto_portada, { tam_titulo = 24, tam_autor = 12, relleno = 10, lineas_titulo = 5 }),
            U.hueco_v(6),
            U.linea(D.hace(l.mtime), "sans", 22, { color = U.GRIS_TEXTO, ancho_max = col_w }),
        })
        if i > 1 then table.insert(fila, U.hueco_h_px(sep)) end
        table.insert(fila, U.tocable(tarjeta, function() P:abrir_libro(l) end, function() P:ver_libro(l) end))
    end
    return U.columna({ cab, U.hueco_v(14), fila })
end

--- Sorpréndeme en un recuadro: un libro sin empezar al azar. Tocar la portada o el
--- título lo abre (mantener: su ficha); el dado elige otro; la etiqueta lleva a
--- Sorpréndeme con filtros.
local function modulo_sorpresa(P, e, ancho, alto)
    local rel = U.px(22)
    local iw = ancho - 2 * rel - 2 * U.px(3)
    local ih = alto - 2 * rel - 2 * U.px(3)
    local libro = e.sorpresa and D.libro(e.sorpresa)
    if not libro then
        libro = D.sorpresa({ sin_empezar = true }) or D.sorpresa({})
        e.sorpresa = libro and libro.ruta
    end
    local etiqueta = U.tocable(U.etiqueta("Sorpréndeme ›"), function()
        P:ir("sorpresa", { ruta = libro and libro.ruta or false, motivo = false, sin_resultado = false })
    end)
    if not libro then
        return P:modulo(ancho, alto, U.columna({
            etiqueta, U.hueco_v(16),
            U.parrafo("No hay libros en la carpeta.", "sans", 24, iw, { color = U.GRIS_TEXTO }),
        }), { relleno = 22 })
    end
    D.estado(libro)
    if not D.extra(libro, true) then P:anotar_sin_portada(libro) end
    local function abrir() P:abrir_libro(libro) end
    local function ficha() P:ver_libro(libro) end
    local dado = U.circulo("dado", function()
        local nuevo = D.sorpresa({ sin_empezar = true }, { [libro.ruta] = true })
        e.sorpresa = nuevo and nuevo.ruta
        P:reconstruir("ui")
    end, { lado = 64, lado_icono = 30 })
    local cab = U.extremos(etiqueta, dado, iw, "center")
    local sombra = U.px(5)
    local ph = ih - cab:getSize().h - U.px(10) - sombra
    local pw = math.floor(ph * 2 / 3)
    local portada = U.tocable(U.portada(libro, pw, ph,
        { sombra = sombra, tam_titulo = 20, tam_autor = 11, relleno = 10, lineas_titulo = 5 }), abrir, ficha)
    local tw = iw - pw - sombra - U.px(16)
    local _, segundos = D.es_corto(libro)
    local datos = { P.genero_corto(libro.genero) }
    if segundos then table.insert(datos, "~" .. corta(segundos)) end
    local textos = U.tocable(U.columna({
        U.parrafo(libro.titulo, "serif_neg", 28, tw, { lineas_max = 3, interlineado = 0.06 }),
        U.hueco_v(6),
        U.linea(libro.autor or "", "sans", 22, { color = U.GRIS_TEXTO, ancho_max = tw }),
        U.hueco_v(6),
        U.parrafo(table.concat(datos, " · "), "sans_neg", 22, tw, { lineas_max = 2 }),
    }), abrir, ficha)
    return P:modulo(ancho, alto, U.columna({
        cab, U.hueco_v(10),
        U.fila({ portada, U.hueco_h(16), textos }, "top"),
    }), { relleno = 22 })
end

local function pagina1(P, e)
    local abajo = {
        U.caja({ ancho = P.CW, alinear = "center" }, U.puntos(2, 1, "desliza para ver tus estadísticas")),
        U.hueco_v(24),
        P:nav("inicio"),
    }
    local actual = D.leyendo_ahora()
    local arriba = {
        P:cabecera(D.saludo()),
        U.hueco_v(16),
        frase(P),
        U.hueco_v(22),
        seguir_leyendo(P, actual),
        U.hueco_v(22),
    }
    local abiertos = recien_abiertos(P, actual)
    if abiertos then
        table.insert(arriba, abiertos)
        table.insert(arriba, U.hueco_v(22))
    end
    -- Fila final: recién agregados y, aparte, el recuadro de Sorpréndeme del mismo alto
    -- (al menos 360 px de ancho; se queda con el ancho que no usan las portadas).
    local alto_util = P.H - P.PAD_T - P.PAD_B
    local usado = U.px(16) -- aire sobre los puntos
    for _, w in ipairs(arriba) do usado = usado + w:getSize().h end
    for _, w in ipairs(abajo) do usado = usado + w:getSize().h end
    local alto = math.max(U.px(250), math.min(U.px(380), alto_util - usado))
    local prueba = recien_agregados(P, 1, U.px(60), U.px(90))
    local alto_portada = alto - (prueba:getSize().h - U.px(90))
    if prueba.free then prueba:free() end
    local sep = U.px(24)
    local n, col_w, ancho_rec = medidas_recientes(P.CW - sep - U.px(360), alto_portada)
    table.insert(arriba, U.fila({
        recien_agregados(P, n, col_w, alto_portada), U.hueco_h_px(sep),
        modulo_sorpresa(P, e, P.CW - sep - ancho_rec, alto),
    }, "top"))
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

local CELDA, HUECO, COL_DIAS = 22, 4, 36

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
            local w = U.linea(c.mes, "sans", 22, { color = U.GRIS_TEXTO })
            table.insert(meses, U.hueco_h_px(x - usado))
            table.insert(meses, w)
            usado = x + w:getSize().w
            ultimo = c.s
        end
    end
    local filas = {}
    for d = 1, 7 do
        local fila = U.fila({ U.caja({ ancho = U.px(COL_DIAS), alto = lado, valinear = "center" },
            U.linea(letras[d], "sans_neg", 22)) }, "center")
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
    local hijos = { U.linea("Menos", "sans", 22, { color = U.GRIS_TEXTO }), U.hueco_h(8) }
    local muestras = { 0, 60, 30 * 60, 60 * 60, 90 * 60 }
    for i, s in ipairs(muestras) do
        table.insert(hijos, cuadrito(lado, s))
        if i < #muestras then table.insert(hijos, U.hueco_h(4)) end
    end
    table.insert(hijos, U.hueco_h(8))
    table.insert(hijos, U.linea("Más", "sans", 22, { color = U.GRIS_TEXTO }))
    return U.fila(hijos, "center")
end

local function sin_estadisticas(P, ancho, titulo)
    local iw = ancho - 2 * U.px(28) - 2 * U.px(3)
    return P:modulo(ancho, nil, U.columna({
        U.etiqueta(titulo), U.hueco_v(14),
        U.parrafo("Activa las estadísticas de lectura de KOReader para ver tus datos.", "sans", 26, iw,
            { color = U.GRIS_TEXTO }),
    }))
end

local function modulo_actividad(P, est)
    local ancho = P.CW
    local iw = ancho - 2 * U.px(24) - 2 * U.px(3)
    if not est.disponible then return sin_estadisticas(P, ancho, "Actividad") end
    local titulo = U.etiqueta("Últimas " .. est.semanas .. " semanas")
    return P:modulo(ancho, nil, U.columna({
        U.extremos(titulo, leyenda(), iw, "center"),
        U.hueco_v(12),
        U.caja({ ancho = iw, alinear = "center" }, cuadricula(est)),
    }), { relleno = 24 })
end

--- Cifra grande con unidad y una línea gris debajo.
local function cifra(P, ancho, etiqueta, valor, unidad, nota)
    local iw = ancho - 2 * U.px(20) - 2 * U.px(3)
    local fila = { U.linea(valor, "serif_neg", 46) }
    if unidad and unidad ~= "" then
        table.insert(fila, U.hueco_h(8))
        table.insert(fila, U.linea(unidad, "sans", 22))
    end
    return P:modulo(ancho, nil, U.columna({
        U.etiqueta(etiqueta, nil, 22),
        U.hueco_v(2),
        U.fila(fila, "bottom"),
        U.linea(nota or " ", "sans", 22, { color = U.GRIS_TEXTO, ancho_max = iw }),
    }), { relleno = 20 })
end

local function cifras(P, est, det)
    local n, sep = 4, U.px(16)
    local w = math.floor((P.CW - (n - 1) * sep) / n)
    local ult = P.CW - (n - 1) * (w + sep)
    local mes_h, mes_m = D.duracion(det.mes)
    local sem_h, sem_m = D.duracion(est.semana)
    local dias_semana = math.max(1, est.hoy or 1)
    local tarjetas = {
        cifra(P, w, "Racha", tostring(est.racha), est.racha == 1 and "día" or "días",
            "mejor: " .. (est.mejor_racha or 0) .. ((est.mejor_racha == 1) and " día" or " días")),
        cifra(P, w, "Esta semana", sem_h, sem_m, corta(est.semana / dias_semana) .. " al día"),
        cifra(P, w, "Este mes", mes_h, mes_m, det.paginas_mes .. " páginas"),
        cifra(P, ult, "Ritmo", det.ritmo and tostring(math.floor(det.ritmo + 0.5)) or "–", "pág/h",
            det.sesion and ("sesión: " .. corta(det.sesion)) or nil),
    }
    local fila = U.fila({}, "top")
    for i, t in ipairs(tarjetas) do
        table.insert(fila, t)
        if i < n then table.insert(fila, U.hueco_h_px(sep)) end
    end
    return fila
end

--- Barras verticales: valores, letras debajo y, encima de cada barra, su número.
--- destacar = índice en negro (el máximo); apagar(i) = true para columnas futuras.
local function barras(valores, letras, ancho, alto, texto_valor, apagar)
    local n = #valores
    local slot = math.floor(ancho / n)
    local bw = math.floor(slot * 0.62)
    local maximo, imax = 0, nil
    for i, v in ipairs(valores) do if v > maximo then maximo, imax = v, i end end
    local alto_num = U.linea("0", "sans", 22):getSize().h + U.px(4)
    local util = alto - alto_num
    local fila = U.fila({}, "bottom")
    local pie = U.fila({}, "top")
    for i, v in ipairs(valores) do
        local col = {}
        if v > 0 then
            local h = math.max(U.px(6), math.floor(util * v / maximo))
            table.insert(col, U.linea(texto_valor(v), i == imax and "sans_neg" or "sans", 22))
            table.insert(col, U.hueco_v(4))
            table.insert(col, U.rect(bw, h, i == imax and U.NEGRO or GRIS_BARRA, U.px(4)))
        else
            table.insert(col, U.rect(bw, U.px(3), U.GRIS_PISTA))
        end
        table.insert(fila, U.caja({ ancho = slot, alto = alto, alinear = "center", valinear = "bottom" },
            U.columna(col, "center")))
        local apagada = apagar and apagar(i)
        table.insert(pie, U.caja({ ancho = slot, alinear = "center" },
            U.linea(letras[i], i == imax and "sans_neg" or "sans", 22,
                { color = apagada and U.GRIS_SOMBRA or (i == imax and U.NEGRO or U.GRIS_TEXTO) })))
    end
    return U.columna({ fila, U.hueco_v(6), pie }), imax
end

local DIAS_LARGOS = { "lunes", "martes", "miércoles", "jueves", "viernes", "sábados", "domingos" }
local FRANJAS = { "Madrugada", "Mañana", "Tarde", "Noche" }

local function modulo_dias(P, det, ancho, alto)
    local iw = ancho - 2 * U.px(24) - 2 * U.px(3)
    local grafico, imax = barras(det.por_dia, { "L", "M", "X", "J", "V", "S", "D" }, iw, U.px(130),
        function(v) return tostring(math.floor(v / 60 + 0.5)) end)
    local nota = imax and ("Lees más los " .. DIAS_LARGOS[imax] .. " · minutos al día")
        or "Sin lecturas en las últimas 12 semanas"
    return P:modulo(ancho, alto, U.columna({
        U.etiqueta("Por día de la semana"),
        U.hueco_v(2),
        U.linea(nota, "sans", 22, { color = U.GRIS_TEXTO, ancho_max = iw }),
        U.hueco_v(10),
        grafico,
    }), { relleno = 24 })
end

local function modulo_franjas(P, det, ancho, alto)
    local iw = ancho - 2 * U.px(24) - 2 * U.px(3)
    local total, imax, vmax = 0, nil, 0
    for i, v in ipairs(det.franjas) do
        total = total + v
        if v > vmax then vmax, imax = v, i end
    end
    local col_txt, col_pct = U.px(124), U.px(66)
    local filas = {}
    for i, nombre in ipairs(FRANJAS) do
        local pct = total > 0 and det.franjas[i] / total or 0
        local fuerte = (i == imax)
        table.insert(filas, U.fila({
            U.caja({ ancho = col_txt }, U.linea(nombre, fuerte and "sans_neg" or "sans", 22)),
            U.barra(iw - col_txt - col_pct, U.px(14), pct, U.GRIS_PISTA, fuerte and U.NEGRO or GRIS_BARRA),
            U.caja({ ancho = col_pct, alinear = "right" },
                U.linea(math.floor(pct * 100 + 0.5) .. " %", fuerte and "sans_neg" or "sans", 22)),
        }, "center"))
        if i < #FRANJAS then table.insert(filas, U.hueco_v(14)) end
    end
    local nota = imax and ("Sobre todo de " .. FRANJAS[imax]:lower()) or "Sin datos todavía"
    if imax == 1 then nota = "Sobre todo de madrugada" end
    return P:modulo(ancho, alto, U.columna({
        U.etiqueta("Momento del día"),
        U.hueco_v(2),
        U.linea(nota, "sans", 22, { color = U.GRIS_TEXTO, ancho_max = iw }),
        U.hueco_v(18),
        U.columna(filas),
    }), { relleno = 24 })
end

local function modulo_terminados(P, det)
    local ancho = P.CW
    local iw = ancho - 2 * U.px(24) - 2 * U.px(3)
    local t = D.terminados()
    local anio = tonumber(os.date("%Y"))
    local mes_actual = tonumber(os.date("%m"))
    local izq_w = U.px(330)
    local notas = { (t.anterior == 1 and "1 libro" or (t.anterior .. " libros")) .. " en " .. (anio - 1) }
    if det.top and det.top.titulo ~= "" then
        table.insert(notas, "Más leído: " .. det.top.titulo .. " (" .. corta(det.top.segundos) .. ")")
    end
    local izq = { U.etiqueta("Terminados en " .. anio), U.hueco_v(2),
        U.fila({ U.linea(tostring(t.anio), "serif_neg", 64), U.hueco_h(10),
            U.linea(t.anio == 1 and "libro" or "libros", "sans", 26) }, "bottom") }
    for _, n in ipairs(notas) do
        table.insert(izq, U.parrafo(n, "sans", 22, izq_w, { color = U.GRIS_TEXTO, lineas_max = 2, interlineado = 0.1 }))
    end
    local letras = { "E", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D" }
    local grafico = barras(t.meses, letras, iw - izq_w - U.px(20), U.px(120),
        function(v) return tostring(v) end, function(i) return i > mes_actual end)
    return P:modulo(ancho, nil, U.fila({
        U.caja({ ancho = izq_w }, U.columna(izq)), U.hueco_h(20), grafico,
    }, "bottom"), { relleno = 24 })
end

local function pagina2(P)
    local iw = P.CW - 2 * U.px(24) - 2 * U.px(3)
    local est = D.estadisticas(semanas_que_caben(iw))
    local arriba = {
        P:cabecera("Tu lectura"),
        U.hueco_v(16),
        modulo_actividad(P, est),
        U.hueco_v(HUECO_MOD),
    }
    if est.disponible then
        local det = D.lectura_detalle()
        local sep = U.px(16)
        local wl = math.floor((P.CW - sep) * 0.56)
        local alto = U.px(290)
        table.insert(arriba, cifras(P, est, det))
        table.insert(arriba, U.hueco_v(HUECO_MOD))
        table.insert(arriba, U.fila({ modulo_dias(P, det, wl, alto), U.hueco_h_px(sep),
            modulo_franjas(P, det, P.CW - wl - sep, alto) }, "top"))
        table.insert(arriba, U.hueco_v(HUECO_MOD))
        table.insert(arriba, modulo_terminados(P, det))
    else
        table.insert(arriba, modulo_terminados(P, {}))
    end
    local abajo = {
        U.caja({ ancho = P.CW, alinear = "center" }, U.puntos(2, 2)),
        U.hueco_v(24),
        P:nav("inicio"),
    }
    return P:componer(arriba, abajo)
end

function V.construir(P, e)
    e.pagina = e.pagina or 1
    if e.pagina == 2 then return pagina2(P, e) end
    return pagina1(P, e)
end

return V
