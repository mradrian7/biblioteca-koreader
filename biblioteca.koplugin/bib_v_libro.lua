--[[
Ficha de un libro (vista previa antes de abrirlo): portada, datos, estadísticas de
lectura de ese libro (tiempo, ritmo, lo que falta, días, sesiones y las últimas 4 semanas)
y sus subrayados (los que quepan, de 1 a 3 por página).
«Notas»: los subrayados de todos los libros en recuadros, los más recientes primero, con
un filtro para ver los de un solo libro. Cuántos faltan por mandar a Notion.
]]

local D = require("bib_datos")
local Notion = require("bib_notion")
local U = require("bib_ui")

local POR_PAGINA = 2

-- Ficha del libro ----------------------------------------------------------------------

local Libro = {}

local function libro_actual(P)
    local e = P:est_de("libro")
    return e.ruta and D.libro(e.ruta)
end

function Libro.paginas(P)
    local l = libro_actual(P)
    if not l then return 1 end
    local e = P:est_de("libro")
    return math.max(1, math.ceil(#D.subrayados(l) / (e.por_pagina or POR_PAGINA)))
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

--- «12 nov».
local function dia_mes(t)
    local f = os.date("*t", t)
    return f.day .. " " .. D.MESES_CORTOS[f.month]
end

--- «25 min», «2 h», «1 h 20».
local function corta(seg)
    seg = math.floor((seg or 0) + 0.5)
    local h, m = math.floor(seg / 3600), math.floor((seg % 3600) / 60)
    if h == 0 then return m .. " min" end
    if m == 0 then return h .. " h" end
    return h .. " h " .. m
end

--- Cifra sin caja: etiqueta, valor grande con unidad y nota gris.
local function cifra(ancho, etiqueta, valor, unidad, nota)
    local fila = { U.linea(valor, "serif_neg", 40) }
    if unidad and unidad ~= "" then
        table.insert(fila, U.hueco_h(6))
        table.insert(fila, U.linea(unidad, "sans", 26))
    end
    return U.caja({ ancho = ancho }, U.columna({
        U.etiqueta(etiqueta, nil, 26),
        U.hueco_v(2),
        U.fila(fila, "bottom"),
        U.linea(nota or " ", "sans", 26, { color = U.GRIS_TEXTO, ancho_max = ancho }),
    }))
end

local function fila_cifras(ancho, columnas_datos)
    local aire = U.px(20)
    local n = #columnas_datos
    local sep = 2 * aire + U.px(2)
    local w = math.floor((ancho - (n - 1) * sep) / n)
    local cols = {}
    for i, d in ipairs(columnas_datos) do
        local wi = (i == n) and (ancho - (n - 1) * (w + sep)) or w
        table.insert(cols, cifra(wi, d[1], d[2], d[3], d[4]))
    end
    local alto = 0
    for _, c in ipairs(cols) do alto = math.max(alto, c:getSize().h) end
    local fila = U.fila({}, "top")
    for i, c in ipairs(cols) do
        table.insert(fila, c)
        if i < n then
            table.insert(fila, U.hueco_h_px(aire))
            table.insert(fila, U.rect(U.px(2), alto, U.GRIS_PISTA))
            table.insert(fila, U.hueco_h_px(aire))
        end
    end
    return fila
end

--- 28 barras finas, una por día (hoy a la derecha, en negro).
local function barras_28(valores, ancho, alto)
    local maximo = 0
    for _, v in ipairs(valores) do if v > maximo then maximo = v end end
    local slot = math.floor(ancho / #valores)
    local bw = math.max(U.px(4), math.floor(slot * 0.6))
    local fila = U.fila({}, "bottom")
    for i, v in ipairs(valores) do
        local barra
        if v > 0 and maximo > 0 then
            barra = U.rect(bw, math.max(U.px(5), math.floor(alto * v / maximo)),
                i == #valores and U.NEGRO or U.GRIS_MEDIO, U.px(3))
        else
            barra = U.rect(bw, U.px(3), U.GRIS_PISTA)
        end
        table.insert(fila, U.caja({ ancho = slot, alto = alto, alinear = "center", valinear = "bottom" }, barra))
    end
    return fila
end

--- Estadísticas de este libro (sin cajas). nil si KOReader no tiene datos del libro.
local function bloque_stats(P, l)
    local d = D.libro_detalle(l)
    if not d.tiempo then return nil end
    local st = D.libro_stats(l)
    local falta = (l.estado ~= "terminado") and D.tiempo_restante(l) or nil
    local cols = {
        { "Leído", corta(d.tiempo), nil, d.sesiones and (d.sesiones .. (d.sesiones == 1 and " sesión" or " sesiones")) },
        { "Ritmo", d.ritmo and tostring(math.floor(d.ritmo + 0.5)) or "–", "pág/h",
            d.sesion and (corta(d.sesion) .. "/sesión") },
    }
    if l.estado == "terminado" then
        table.insert(cols, { "Terminado", d.ultima and dia_mes(d.ultima) or "–", nil,
            d.primera and ("empezado el " .. dia_mes(d.primera)) })
    else
        table.insert(cols, { "Te falta", falta and corta(falta) or "–", nil,
            st.termina and ("terminas ~" .. dia_mes(st.termina)) })
    end
    table.insert(cols, { "Días", tostring(d.dias or 0), nil, d.primera and ("desde el " .. dia_mes(d.primera)) })
    local activos = 0
    for _, v in ipairs(d.ultimos) do if v > 0 then activos = activos + 1 end end
    local nota = activos == 0 and "sin lecturas" or (activos .. " de 28 días con lectura")
    return U.columna({
        fila_cifras(P.CW, cols),
        U.hueco_v(22),
        U.extremos(U.etiqueta("Últimas 4 semanas"),
            U.linea(nota, "sans", 26, { color = U.GRIS_TEXTO }), P.CW, "bottom"),
        U.hueco_v(10),
        barras_28(d.ultimos, P.CW, U.px(56)),
    })
end

function Libro.construir(P, e)
    local l = libro_actual(P)
    if not l then
        return P:componer({ P:barra_volver("Volver"), U.hueco_v(40),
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
        P:barra_volver("Volver", { U.circulo("buscar", function() P:buscar() end) }),
        U.hueco_v(26),
        cabeza,
        U.hueco_v(26),
    }
    local stats = bloque_stats(P, l)
    if stats then
        table.insert(arriba, U.rect(P.CW, U.px(2), U.GRIS_PISTA))
        table.insert(arriba, U.hueco_v(22))
        table.insert(arriba, stats)
        table.insert(arriba, U.hueco_v(24))
    end
    table.insert(arriba, P:linea(P.CW, 3))
    table.insert(arriba, U.hueco_v(16))
    local abajo = {}
    if #subs == 0 then
        table.insert(arriba, U.linea("Subrayados", "serif_neg", 40))
        table.insert(arriba, U.hueco_v(12))
        table.insert(arriba, U.parrafo("Este libro no tiene subrayados.", "sans", 30, P.CW, { color = U.GRIS_TEXTO }))
    else
        local resumen = #subs .. (#pendientes > 0 and (" · " .. #pendientes .. " por enviar") or " · todos en Notion")
        table.insert(arriba, U.extremos(U.linea("Subrayados", "serif_neg", 40),
            U.linea(resumen, "sans", 28, { color = U.GRIS_TEXTO }), P.CW, "bottom"))
        -- Cuántos subrayados caben (de 1 a 3) en lo que dejan la cabeza y las estadísticas.
        local boton_h = (#pendientes > 0) and (U.px(96) + U.px(24)) or 0
        local fijo = boton_h + P:nav("libros"):getSize().h
            + ((#subs > 1) and (P:indicador("1"):getSize().h + U.px(18)) or 0)
        for _, w in ipairs(arriba) do fijo = fijo + w:getSize().h end
        local libre = P.H - P.PAD_T - P.PAD_B - fijo
        local n, usado = 0, 0
        for i = 1, math.min(3, #subs) do
            local w = fila_subrayado(P, l, subs[i], false)
            usado = usado + w:getSize().h
            if w.free then w:free() end
            if usado > libre then break end
            n = i
        end
        e.por_pagina = math.max(1, n)
        local total_pag = math.max(1, math.ceil(#subs / e.por_pagina))
        if e.pagina > total_pag then e.pagina = total_pag end
        local desde = (e.pagina - 1) * e.por_pagina + 1
        local hasta = math.min(desde + e.por_pagina - 1, #subs)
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

-- Notas: subrayados de todos los libros, en recuadros -------------------------------

local Notas = {}
local HUECO_NOTA = 18

local function libros_con_subrayados()
    local res = {}
    for _, h in ipairs(D.historial(60)) do
        local subs = D.subrayados(h.libro)
        if #subs > 0 then
            table.insert(res, { libro = h.libro, subs = subs, total = #subs, pendientes = #Notion.pendientes(h.libro) })
        end
    end
    return res
end

--- Subrayados a mostrar (de un libro si hay filtro), los más recientes primero.
local function notas_filtradas(lista, ruta)
    local res = {}
    for _, x in ipairs(lista) do
        if not ruta or x.libro.ruta == ruta then
            for _, s in ipairs(x.subs) do table.insert(res, { libro = x.libro, sub = s }) end
        end
    end
    table.sort(res, function(a, b) return tostring(a.sub.fecha or "") > tostring(b.sub.fecha or "") end)
    return res
end

--- Recuadro de una cita: el texto entre comillas, la nota si la hay y, abajo, de qué
--- libro es (o la página, si ya se filtró por libro) y si falta mandarla a Notion.
local function recuadro(P, x, con_libro)
    local rel = U.px(26)
    local iw = P.CW - 2 * rel - 2 * U.px(2)
    local hijos = {
        U.parrafo("«" .. x.sub.texto .. "»", "serif", 30, iw, { lineas_max = 6, interlineado = 0.2 }),
    }
    if x.sub.nota and x.sub.nota ~= "" then
        table.insert(hijos, U.hueco_v(10))
        table.insert(hijos, U.parrafo("Nota: " .. x.sub.nota:gsub("%s+", " "), "sans_ita", 26, iw,
            { lineas_max = 2, color = U.GRIS_TEXTO }))
    end
    local der
    if Notion.configurado() then
        local enviado = Notion.enviado(x.libro, x.sub)
        der = U.linea(enviado and "En Notion" or "Por enviar", enviado and "sans" or "sans_neg", 24,
            { color = enviado and U.GRIS_TEXTO or U.NEGRO })
    end
    local origen
    if con_libro then
        origen = x.libro.titulo .. (x.sub.pagina and (" · p. " .. x.sub.pagina) or "")
    else
        origen = (x.sub.capitulo and x.sub.capitulo ~= "" and (x.sub.capitulo .. " · ") or "")
            .. (x.sub.pagina and ("p. " .. x.sub.pagina) or "")
    end
    local izq = U.linea(origen ~= "" and origen or " ", "sans", 26,
        { color = U.GRIS_TEXTO, ancho_max = iw - (der and der:getSize().w + U.px(20) or 0) })
    table.insert(hijos, U.hueco_v(14))
    table.insert(hijos, der and U.extremos(izq, der, iw, "center") or izq)
    local caja = U.caja({ ancho = P.CW, borde = U.px(2), radio = U.px(20), relleno = 26,
        color_borde = U.GRIS_SOMBRA }, U.columna(hijos))
    return U.tocable(caja, function() P:ver_libro(x.libro) end)
end

--- Corta un texto a n letras (respetando UTF-8) con «…».
local function recortar(t, n)
    local letras = {}
    for c in t:gmatch("[%z\1-\127\194-\244][\128-\191]*") do table.insert(letras, c) end
    if #letras <= n then return t end
    return table.concat(letras, "", 1, n - 1) .. "…"
end

--- Botón del filtro: «Todos los libros · 24» o el libro elegido; abre la lista de libros.
local function boton_filtro(P, e, lista, total)
    local texto = "Todos los libros · " .. total
    if e.libro then
        for _, x in ipairs(lista) do
            if x.libro.ruta == e.libro then texto = recortar(x.libro.titulo, 34) .. " · " .. x.total end
        end
    end
    local function elegir()
        local opciones = { { texto = "Todos los libros (" .. total .. ")", marcada = not e.libro, accion = function()
            e.libro, e.pagina = nil, 1
            P:reconstruir("ui")
        end } }
        for _, x in ipairs(lista) do
            table.insert(opciones, { texto = x.libro.titulo .. " (" .. x.total .. ")", marcada = e.libro == x.libro.ruta,
                accion = function()
                    e.libro, e.pagina = x.libro.ruta, 1
                    P:reconstruir("ui")
                end })
        end
        P:elegir("Ver notas de", opciones)
    end
    local fila = { U.boton(texto, elegir, { alto = 64, tam = 26, relleno_h = 24, icono = "abajo", lado_icono = 24 }) }
    if e.libro then
        table.insert(fila, U.hueco_h(14))
        table.insert(fila, U.circulo("cerrar", function()
            e.libro, e.pagina = nil, 1
            P:reconstruir("ui")
        end, { lado = 64, lado_icono = 22 }))
    end
    return U.fila(fila, "center")
end

--- Reparte los recuadros en páginas según lo que cabe. Devuelve { {desde, hasta}, ... }.
local function paginar(P, notas, alto, con_libro)
    local paginas, desde, usado = {}, 1, 0
    for i, x in ipairs(notas) do
        local w = recuadro(P, x, con_libro)
        local h = w:getSize().h + (i > desde and U.px(HUECO_NOTA) or 0)
        if w.free then w:free() end
        if usado + h > alto and i > desde then
            table.insert(paginas, { desde, i - 1 })
            desde, usado = i, w:getSize().h
        else
            usado = usado + h
        end
    end
    if #notas > 0 then table.insert(paginas, { desde, #notas }) end
    if #paginas == 0 then paginas = { { 1, 0 } } end
    return paginas
end

--- Todo lo que necesita la vista (y el número de páginas), con las páginas en caché.
local function armar(P, e)
    local lista = libros_con_subrayados()
    if e.libro then
        local esta = false
        for _, x in ipairs(lista) do if x.libro.ruta == e.libro then esta = true end end
        if not esta then e.libro = nil end
    end
    local total, total_pend = 0, 0
    for _, x in ipairs(lista) do
        total = total + x.total
        total_pend = total_pend + x.pendientes
    end
    local notas = notas_filtradas(lista, e.libro)
    local sub = (#lista == 0) and "Aún no hay subrayados"
        or (total_pend > 0 and (total_pend .. " por enviar a Notion") or (total .. " subrayados de " .. #lista
        .. (#lista == 1 and " libro" or " libros")))
    local cab = P:cabecera("Notas", sub)
    local filtro = (#lista > 0) and boton_filtro(P, e, lista, total) or nil
    local abajo = {}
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
    local indicador_h = P:indicador("1"):getSize().h + U.px(18)
    local fijo = cab:getSize().h + U.px(22) + (filtro and (filtro:getSize().h + U.px(22)) or 0) + indicador_h
    for _, w in ipairs(abajo) do fijo = fijo + w:getSize().h end
    local alto = P.H - P.PAD_T - P.PAD_B - fijo
    local con_libro = not e.libro
    local clave = table.concat({ tostring(e.libro), #notas, total_pend, alto }, "|")
    if not (e._paginas and e._clave == clave) then
        e._paginas = paginar(P, notas, alto, con_libro)
        e._clave = clave
    end
    return { lista = lista, notas = notas, cab = cab, filtro = filtro, abajo = abajo,
        paginas = e._paginas, con_libro = con_libro }
end

function Notas.paginas(P, e)
    return #armar(P, e or P:est_de("notas")).paginas
end

function Notas.construir(P, e)
    e.pagina = e.pagina or 1
    local a = armar(P, e)
    local total_pag = #a.paginas
    if e.pagina > total_pag then e.pagina = total_pag end
    local arriba = { a.cab, U.hueco_v(22) }
    if a.filtro then
        table.insert(arriba, a.filtro)
        table.insert(arriba, U.hueco_v(22))
    end
    if #a.notas == 0 then
        table.insert(arriba, U.hueco_v(10))
        table.insert(arriba, U.parrafo("Cuando subrayes en KOReader, tus citas aparecerán aquí.",
            "sans", 30, P.CW, { color = U.GRIS_TEXTO }))
    else
        local r = a.paginas[e.pagina]
        for i = r[1], r[2] do
            if i > r[1] then table.insert(arriba, U.hueco_v(HUECO_NOTA)) end
            table.insert(arriba, recuadro(P, a.notas[i], a.con_libro))
        end
    end
    local abajo = a.abajo
    if total_pag > 1 then
        table.insert(abajo, 1, U.hueco_v(18))
        table.insert(abajo, 1, P:indicador("‹  " .. e.pagina .. " de " .. total_pag .. " · desliza  ›"))
    end
    return P:componer(arriba, abajo)
end

return { libro = Libro, notas = Notas }
