--[[
Inicio en dos páginas que se pasan deslizando.
Página 1: seguir leyendo, Sorpréndeme, frase del día y el periódico.
Página 2: racha en cuadritos (tipo GitHub, más oscuro = más tiempo), tiempo de la semana y recién agregados.
]]

local Blitbuffer = require("ffi/blitbuffer")
local D = require("bib_datos")
local U = require("bib_ui")

local V = {}

function V.paginas() return 2 end

local function subtitulo_estado()
    local partes = { D.fecha_corta(os.time()), D.hora(os.time()) }
    local b = D.bateria()
    if b then table.insert(partes, b) end
    return table.concat(partes, " · ")
end

-- Página 1 ------------------------------------------------------------------------------

local function seguir_leyendo(P, libro)
    local ancho, alto = P.CW, U.px(440)
    local rel = U.px(30)
    if not libro then
        local contenido = U.columna({
            U.etiqueta("Seguir leyendo", U.GRIS_CLARO),
            U.hueco_v(24),
            U.parrafo("Todavía no has abierto ningún libro en KOReader.", "serif_neg", 44, ancho - 2 * rel,
                { color = U.BLANCO, fondo = U.NEGRO }),
            U.hueco_v(30),
            U.boton("Sorpréndeme", function() P:ir("sorpresa") end, { invertido_sobre_negro = true }),
        })
        return U.caja({ ancho = ancho, alto = alto, fondo = U.NEGRO, radio = U.px(24), relleno = rel }, contenido)
    end
    D.estado(libro)
    local tiene = D.extra(libro, true)
    if not tiene then P:anotar_sin_portada(libro) end
    local pw, ph = U.px(240), U.px(360)
    local portada = U.portada(libro, pw, ph, { tam_titulo = 34, color_borde = U.BLANCO, estilo = 2 })
    local col_w = ancho - 2 * rel - pw - U.px(32)
    local titulo = U.parrafo(libro.titulo, "serif_neg", 46, col_w,
        { color = U.BLANCO, fondo = U.NEGRO, lineas_max = 2, interlineado = 0.08 })
    local autor = U.linea(libro.autor or "", "sans", 30, { color = U.GRIS_CLARO, ancho_max = col_w })
    local pct = U.linea(D.porcentaje(libro.porcentaje), "sans_neg", 34, { color = U.BLANCO })
    local barra = U.barra(col_w - pct:getSize().w - U.px(18), U.px(16), libro.porcentaje or 0, U.GRIS_MEDIO, U.BLANCO)
    local progreso = U.fila({ pct, U.hueco_h(18), barra })
    local grupo_prog = { progreso }
    local restante = D.tiempo_restante(libro)
    if restante then
        table.insert(grupo_prog, U.hueco_v(8))
        table.insert(grupo_prog, U.linea("Quedan " .. D.duracion(restante, true), "sans", 26, { color = U.GRIS_CLARO }))
    end
    local boton = U.boton("Continuar", function() P:abrir_libro(libro) end,
        { invertido_sobre_negro = true, icono = "play", lado_icono = 26 })
    local bloques = {
        U.etiqueta("Seguir leyendo", U.GRIS_CLARO),
        U.tocable(U.columna({ titulo, U.hueco_v(8), autor }), function() P:ver_libro(libro) end),
        U.columna(grupo_prog),
        boton,
    }
    local alto_int = alto - 2 * rel
    local suma = 0
    for _, b in ipairs(bloques) do suma = suma + b:getSize().h end
    local hueco = math.max(U.px(8), math.floor((alto_int - suma) / (#bloques - 1)))
    local col = {}
    for i, b in ipairs(bloques) do
        table.insert(col, b)
        if i < #bloques then table.insert(col, U.hueco_v_px(hueco)) end
    end
    local fila = U.fila({
        U.tocable(portada, function() P:ver_libro(libro) end),
        U.hueco_h(32),
        U.columna(col),
    }, "center")
    return U.caja({ ancho = ancho, alto = alto, fondo = U.NEGRO, radio = U.px(24), relleno = rel, valinear = "center" }, fila)
end

local function modulo_sorpresa(P, e, ancho, alto)
    local rel = U.px(28)
    local iw = ancho - 2 * rel - 2 * U.px(3)
    local ih = alto - 2 * rel - 2 * U.px(3)
    local libro = e.sorpresa and D.libro(e.sorpresa)
    if not libro then
        libro = D.sorpresa({ sin_empezar = true }) or D.sorpresa({})
        e.sorpresa = libro and libro.ruta
    end
    if not libro then
        return P:modulo(ancho, alto, U.columna({
            U.etiqueta("Sorpréndeme"), U.hueco_v(24),
            U.parrafo("No hay libros en la carpeta.", "sans", 28, iw, { color = U.GRIS_TEXTO }),
        }))
    end
    if not D.extra(libro, true) then P:anotar_sin_portada(libro) end

    -- Portada con sombra a todo el alto; a su lado etiqueta, título, autor y el dado.
    -- Tocar la portada o el título abre el libro; la etiqueta lleva a Sorpréndeme.
    local function abrir() P:abrir_libro(libro) end
    local dado = U.circulo("dado", function()
        e.sorpresa = nil
        local nuevo = D.sorpresa({ sin_empezar = true }, { [libro.ruta] = true })
        e.sorpresa = nuevo and nuevo.ruta
        P:reconstruir("ui")
    end, { lado_icono = 40 })
    local sombra = U.px(6)
    -- La portada ocupa todo el alto útil: su borde superior queda a la altura de la
    -- etiqueta del módulo vecino y el inferior, alineado con la base del dado.
    local ph = ih - sombra
    local pw = math.floor(ph * 2 / 3)
    local portada = U.tocable(U.portada(libro, pw, ph,
        { sombra = sombra, tam_titulo = 22, tam_autor = 14, relleno = 12, lineas_titulo = 5 }), abrir)
    local tw = iw - pw - sombra - U.px(20)
    local etiqueta = U.tocable(U.etiqueta("Sorpréndeme"),
        function() P:ir("sorpresa", { ruta = libro.ruta, motivo = false, sin_resultado = false }) end)
    local titulo = U.tocable(U.columna({
        U.parrafo(libro.titulo, "serif_neg", 32, tw, { lineas_max = 3, interlineado = 0.06 }),
        U.hueco_v(8),
        U.parrafo(libro.autor or "", "sans", 26, tw, { color = U.GRIS_TEXTO, lineas_max = 2 }),
    }), abrir)
    local libre = ph + sombra - etiqueta:getSize().h - U.px(14) - titulo:getSize().h - dado:getSize().h
    local textos = U.columna({ etiqueta, U.hueco_v(14), titulo, U.hueco_v_px(libre), dado })
    return P:modulo(ancho, alto, U.fila({ portada, U.hueco_h(20), textos }, "top"))
end

local function modulo_frase(P, e, ancho, alto)
    local rel = U.px(28)
    local iw = ancho - 2 * rel - 2 * U.px(3)
    local arriba = U.etiqueta("Frase del día")
    local frase = require("bib_frases").del_dia(e.frase_salto)
    local autor = frase.autor and U.parrafo(frase.autor, "sans", 26, iw, { color = U.GRIS_TEXTO, lineas_max = 2 })
        or U.hueco_v(0)
    local disponible = alto - 2 * rel - 2 * U.px(3) - arriba:getSize().h - autor:getSize().h - U.px(16 + 14)
    local largo = #frase.texto
    local tam = (largo <= 50) and 38 or (largo <= 80 and 34 or (largo <= 120 and 30 or 27))
    local lineas = math.max(1, math.floor(disponible / (U.px(tam) * 1.25)))
    local cita = U.parrafo("«" .. frase.texto .. "»", "serif_ita", tam, iw, { lineas_max = lineas, interlineado = 0.2 })
    local libre = alto - 2 * rel - 2 * U.px(3) - arriba:getSize().h - cita:getSize().h - autor:getSize().h - U.px(14)
    -- Tocar muestra otra frase; al día siguiente vuelve a la del día.
    return U.tocable(P:modulo(ancho, alto, U.columna({
        arriba,
        U.hueco_v_px(math.floor(libre / 2)),
        cita, U.hueco_v(14), autor,
    })), function()
        e.frase_salto = (e.frase_salto or 0) + 1
        P:reconstruir("ui")
    end)
end

--- Tarjeta de noticias: nombre, dato de estado y flecha; toda la tarjeta es tocable.
local function tarjeta_noticias(P, ancho, nombre, dato, accion)
    local rel = U.px(24)
    local iw = ancho - 2 * rel - 2 * U.px(3)
    local flecha = U.icono("derecha", 36)
    local tw = iw - flecha:getSize().w - U.px(12)
    local textos = U.columna({
        U.linea(nombre, "serif_neg", 36, { ancho_max = tw }),
        U.hueco_v(6),
        U.linea(dato, "sans", 26, { color = U.GRIS_TEXTO, ancho_max = tw }),
    })
    return U.tocable(P:modulo(ancho, U.px(150), U.extremos(textos, flecha, iw),
        { relleno = 24, valinear = "center" }), accion)
end

local function modulo_periodico(P)
    local mitad = math.floor((P.CW - U.px(24)) / 2)
    local ed = D.periodico()
    local dato_ed = ed and ((ed.hora and (ed.hora .. " · ") or "") .. #ed.notas .. " notas") or "sin edición"
    local noticias = D.rss_noticias()
    local dato_rss
    if #noticias > 0 then
        dato_rss = #noticias .. (#noticias == 1 and " noticia" or " noticias") .. " · " .. D.hace(noticias[1].fecha)
    else
        local f = D.rss_fuentes()
        dato_rss = (f and f > 0) and (f .. (f == 1 and " fuente" or " fuentes") .. " · sin descargar") or "añade fuentes"
    end
    return U.fila({
        tarjeta_noticias(P, mitad, "El Periódico", dato_ed, function() P:ir("diario") end),
        U.hueco_h(24),
        tarjeta_noticias(P, P.CW - mitad - U.px(24), "RSS", dato_rss, function() P:ir("rss", { pagina = 1 }) end),
    }, "top")
end

local function pagina1(P, e)
    local actual = D.leyendo_ahora()
    local mitad = math.floor((P.CW - U.px(24)) / 2)
    local alto_mod = U.px(340)
    local arriba = {
        P:cabecera(D.saludo(), subtitulo_estado()),
        U.hueco_v(26),
        seguir_leyendo(P, actual),
        U.hueco_v(26),
        U.fila({ modulo_sorpresa(P, e, mitad, alto_mod), U.hueco_h(24), modulo_frase(P, e, P.CW - mitad - U.px(24), alto_mod) }, "top"),
        U.hueco_v(26),
        modulo_periodico(P),
    }
    local abajo = {
        U.caja({ ancho = P.CW, alinear = "center" }, U.puntos(2, 1, "desliza para ver más")),
        U.hueco_v(24),
        P:nav("inicio"),
    }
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

local CELDA, HUECO, COL_DIAS = 30, 5, 44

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
    return U.columna({ meses, U.hueco_v(8), U.columna(filas) })
end

local function leyenda()
    local lado = U.px(26)
    local hijos = { U.linea("Menos", "sans", 26, { color = U.GRIS_TEXTO }), U.hueco_h(10) }
    local muestras = { 0, 60, 15 * 60, 30 * 60, 60 * 60 }
    for i, s in ipairs(muestras) do
        table.insert(hijos, cuadrito(lado, s))
        if i < #muestras then table.insert(hijos, U.hueco_h(5)) end
    end
    table.insert(hijos, U.hueco_h(10))
    table.insert(hijos, U.linea("Más", "sans", 26, { color = U.GRIS_TEXTO }))
    return U.fila(hijos, "center")
end

local function modulo_actividad(P, est, ancho)
    local rel = U.px(28)
    local iw = ancho - 2 * rel - 2 * U.px(3)
    if not est.disponible then
        return P:modulo(ancho, nil, U.columna({
            U.etiqueta("Racha"), U.hueco_v(18),
            U.parrafo("Activa las estadísticas de lectura de KOReader para ver tu racha.", "sans", 28, iw,
                { color = U.GRIS_TEXTO }),
        }))
    end
    local racha = U.columna({
        U.etiqueta("Racha"), U.hueco_v(4),
        U.fila({ U.linea(tostring(est.racha), "serif_neg", 60), U.hueco_h(12),
            U.linea(est.racha == 1 and "día" or "días", "sans", 30) }, "bottom"),
    })
    local h, m = D.duracion(est.semana)
    local semana = U.columna({
        U.etiqueta("Esta semana"), U.hueco_v(4),
        U.fila({ U.linea(h, "serif_neg", 60), U.hueco_h(10), U.linea(m, "sans", 30) }, "bottom"),
    }, "right")
    local grilla = cuadricula(est)
    local pie = U.extremos(
        U.linea("Últimas " .. est.semanas .. " semanas", "sans", 26, { color = U.GRIS_TEXTO }),
        leyenda(), iw, "center")
    return P:modulo(ancho, nil, U.columna({
        U.extremos(racha, semana, iw, "bottom"),
        U.hueco_v(20),
        U.caja({ ancho = iw, alinear = "center" }, grilla),
        U.hueco_v(16),
        pie,
    }))
end

local function recien_agregados(P)
    local total = #D.libros()
    local cab = U.extremos(U.etiqueta("Recién agregados"),
        U.tocable(U.linea("Ver los " .. total .. " ›", "sans_neg", 28), function()
            P:ir("libros", { orden = "agregados", pagina = 1 })
        end), P.CW, "bottom")
    local col_w = math.floor((P.CW - U.px(48)) / 3)
    local fila = U.fila({}, "top")
    for i, l in ipairs(D.recien_agregados(3)) do
        if not D.extra(l, true) then P:anotar_sin_portada(l) end
        local tarjeta = U.columna({
            U.portada(l, col_w, U.px(360), { tam_titulo = 34 }),
            U.hueco_v(12),
            U.linea(l.titulo, "sans_neg", 28, { ancho_max = col_w }),
            U.linea(D.hace(l.mtime), "sans", 26, { color = U.GRIS_TEXTO }),
        })
        table.insert(fila, U.tocable(tarjeta, function() P:ver_libro(l) end))
        if i < 3 then table.insert(fila, U.hueco_h(24)) end
    end
    return U.columna({ cab, U.hueco_v(18), fila })
end

local function pagina2(P)
    local est = D.estadisticas(semanas_que_caben(P.CW - 2 * U.px(28) - 2 * U.px(3)))
    local arriba = {
        P:cabecera("Tu lectura", subtitulo_estado()),
        U.hueco_v(26),
        modulo_actividad(P, est, P.CW),
        U.hueco_v(26),
        recien_agregados(P),
    }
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
