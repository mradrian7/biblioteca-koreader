--[[
Ficha de un libro con sus subrayados (3 por página) y la sección «Notas»:
libros con subrayados y cuántos faltan por mandar a Notion.
]]

local D = require("bib_datos")
local Notion = require("bib_notion")
local U = require("bib_ui")

local POR_PAGINA = 3

-- Ficha del libro ----------------------------------------------------------------------

local Libro = {}

local function libro_actual(P)
    local e = P:est_de("libro")
    return e.ruta and D.libro(e.ruta)
end

function Libro.paginas(P)
    local l = libro_actual(P)
    if not l then return 1 end
    return math.max(1, math.ceil(#D.subrayados(l) / POR_PAGINA))
end

local function fila_subrayado(P, l, s, ultima)
    local enviado = Notion.enviado(l, s)
    local iw = P.CW - U.px(44) - U.px(22)
    local cita = U.parrafo(s.texto, "serif", 30, iw,
        { lineas_max = 2, interlineado = 0.2, color = enviado and U.GRIS_TEXTO or U.NEGRO })
    local estado = U.linea(enviado and "Ya en Notion" or "Por enviar", "sans_neg", 24,
        { color = enviado and U.GRIS_TEXTO or U.NEGRO })
    local contenido = U.fila({
        U.icono(enviado and "hecho" or "pendiente", 44),
        U.hueco_h(22),
        U.columna({ cita, U.hueco_v(6), estado }),
    }, "top")
    return U.caja({
        ancho = P.CW, relleno = { 22, 0, 22, 0 },
        lados = (not ultima) and { abajo = true } or nil, borde = (not ultima) and U.px(3) or 0,
    }, contenido)
end

function Libro.construir(P, e)
    local l = libro_actual(P)
    if not l then
        return P:componer({ P:boton_volver("Volver"), U.hueco_v(40),
            U.parrafo("No se encontró el libro.", "serif_neg", 44, P.CW) }, { P:nav("libros") })
    end
    D.estado(l)
    if not D.extra(l, true) then P:anotar_sin_portada(l) end
    e.pagina = e.pagina or 1

    local pw, ph = U.px(260), U.px(390)
    local portada = U.portada(l, pw, ph, { tam_titulo = 48, sombra = U.px(10), radio = 10 })
    local iw = P.CW - pw - U.px(10) - U.px(36)
    local bloques = {
        U.etiqueta(P.genero_corto(l.genero)),
        U.hueco_v(14),
        U.parrafo(l.titulo, "serif_neg", 56, iw, { lineas_max = 3, interlineado = 0.05 }),
        U.hueco_v(12),
        U.linea(l.autor or "", "serif_ita", 30, { color = U.GRIS_TEXTO, ancho_max = iw }),
    }
    if l.abierto and (l.porcentaje or 0) > 0 then
        local pct = U.linea(D.porcentaje(l.porcentaje), "sans_neg", 34)
        table.insert(bloques, U.hueco_v(18))
        table.insert(bloques, U.fila({ pct, U.hueco_h(18), U.barra(iw - pct:getSize().w - U.px(18), U.px(16), l.porcentaje) }))
    elseif l.paginas then
        table.insert(bloques, U.hueco_v(18))
        table.insert(bloques, U.linea("Sin empezar · " .. l.paginas .. " págs.", "sans", 28, { color = U.GRIS_TEXTO }))
    end
    local columna = U.columna(bloques)
    local boton = U.boton(l.abierto and "Continuar" or "Empezar", function() P:abrir_libro(l) end,
        { negro = true, icono = "play", lado_icono = 26 })
    local libre = ph - columna:getSize().h - boton:getSize().h
    local derecha = U.columna({ columna, U.hueco_v_px(math.max(U.px(16), libre)), boton })
    local cabeza = U.fila({ portada, U.hueco_h(36), derecha }, "top")

    local subs = D.subrayados(l)
    local pendientes = Notion.pendientes(l)
    local arriba = {
        U.extremos(P:boton_volver("Volver"), U.circulo("buscar", function() P:buscar() end), P.CW),
        U.hueco_v(26),
        cabeza,
        U.hueco_v(30),
        P:linea(P.CW, 3),
        U.hueco_v(20),
    }
    local abajo = {}
    if #subs == 0 then
        table.insert(arriba, U.linea("Subrayados", "serif_neg", 44))
        table.insert(arriba, U.hueco_v(16))
        table.insert(arriba, U.parrafo("Este libro no tiene subrayados.", "sans", 30, P.CW, { color = U.GRIS_TEXTO }))
    else
        local resumen = #subs .. (#pendientes > 0 and (" · " .. #pendientes .. " por enviar") or " · todos en Notion")
        table.insert(arriba, U.extremos(U.linea("Subrayados", "serif_neg", 44),
            U.linea(resumen, "sans", 28, { color = U.GRIS_TEXTO }), P.CW, "bottom"))
        local total_pag = math.max(1, math.ceil(#subs / POR_PAGINA))
        if e.pagina > total_pag then e.pagina = total_pag end
        local desde = (e.pagina - 1) * POR_PAGINA + 1
        local hasta = math.min(desde + POR_PAGINA - 1, #subs)
        for i = desde, hasta do
            table.insert(arriba, fila_subrayado(P, l, subs[i], i == hasta))
        end
        if total_pag > 1 then
            table.insert(abajo, P:indicador("‹  " .. e.pagina .. " de " .. total_pag .. " · desliza  ›"))
            table.insert(abajo, U.hueco_v(18))
        end
        if #pendientes > 0 then
            table.insert(abajo, U.boton("Enviar " .. #pendientes .. " a Notion", function()
                Notion.enviar_con_avisos(P, l, pendientes, function() P:reconstruir("ui") end)
            end, { negro = true, alto = 96, ancho = P.CW, icono = "enviar", lado_icono = 26 }))
            table.insert(abajo, U.hueco_v(24))
        end
    end
    table.insert(abajo, P:nav("libros"))
    return P:componer(arriba, abajo)
end

-- Notas: subrayados de todos los libros ----------------------------------------------

local Notas = {}
local NOTAS_POR_PAGINA = 7

local function libros_con_subrayados()
    local res = {}
    for _, h in ipairs(D.historial(60)) do
        local subs = D.subrayados(h.libro)
        if #subs > 0 then
            table.insert(res, { libro = h.libro, total = #subs, pendientes = #Notion.pendientes(h.libro) })
        end
    end
    return res
end

function Notas.paginas()
    return math.max(1, math.ceil(#libros_con_subrayados() / NOTAS_POR_PAGINA))
end

function Notas.construir(P, e)
    e.pagina = e.pagina or 1
    local lista = libros_con_subrayados()
    local total_pend = 0
    for _, x in ipairs(lista) do total_pend = total_pend + x.pendientes end
    local sub = (#lista == 0) and "Aún no hay subrayados"
        or (total_pend > 0 and (total_pend .. " por enviar a Notion") or "Todo está en Notion")
    local arriba = { P:cabecera("Notas", sub), U.hueco_v(26), P:linea(P.CW, 3) }
    local total_pag = math.max(1, math.ceil(#lista / NOTAS_POR_PAGINA))
    if e.pagina > total_pag then e.pagina = total_pag end
    local desde = (e.pagina - 1) * NOTAS_POR_PAGINA + 1
    local hasta = math.min(desde + NOTAS_POR_PAGINA - 1, #lista)
    for i = desde, hasta do
        local x = lista[i]
        local iw = P.CW - U.px(60)
        local detalle = x.total .. (x.total == 1 and " subrayado" or " subrayados")
            .. (x.pendientes > 0 and (" · " .. x.pendientes .. " por enviar") or " · en Notion")
        local contenido = U.extremos(U.columna({
            U.linea(x.libro.titulo, "serif_neg", 32, { ancho_max = iw }),
            U.hueco_v(6),
            U.linea(detalle, "sans", 26, { color = U.GRIS_TEXTO, ancho_max = iw }),
        }), U.icono("derecha", 40), P.CW)
        local fila = U.caja({ ancho = P.CW, alto = U.px(128), valinear = "center",
            lados = (i < hasta) and { abajo = true } or nil, borde = U.px(2) }, contenido)
        table.insert(arriba, U.tocable(fila, function() P:ver_libro(x.libro) end))
    end
    if #lista == 0 then
        table.insert(arriba, U.hueco_v(30))
        table.insert(arriba, U.parrafo("Cuando subrayes en KOReader, tus libros con subrayados aparecerán aquí.",
            "sans", 30, P.CW, { color = U.GRIS_TEXTO }))
    end
    local abajo = {}
    if total_pag > 1 then
        table.insert(abajo, P:indicador("‹  " .. e.pagina .. " de " .. total_pag .. " · desliza  ›"))
        table.insert(abajo, U.hueco_v(18))
    end
    if not Notion.configurado() then
        table.insert(abajo, U.boton("Configurar Notion", function()
            Notion.configurar(function() P:reconstruir("ui") end)
        end, { alto = 96, ancho = P.CW }))
        table.insert(abajo, U.hueco_v(24))
    elseif total_pend > 0 then
        table.insert(abajo, U.boton("Enviar " .. total_pend .. " a Notion", function()
            Notion.enviar_todo_con_avisos(P, lista, function() P:reconstruir("ui") end)
        end, { negro = true, alto = 96, ancho = P.CW, icono = "enviar", lado_icono = 26 }))
        table.insert(abajo, U.hueco_v(24))
    end
    table.insert(abajo, P:nav("notas"))
    return P:componer(arriba, abajo)
end

return { libro = Libro, notas = Notas }
