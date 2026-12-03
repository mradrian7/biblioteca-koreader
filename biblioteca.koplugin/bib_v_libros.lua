--[[
Libros: lista con portada, título, autor, género, sinopsis y progreso
(6 por página) o mosaico de 3 × 2. Filtro por estado y género.
]]

local D = require("bib_datos")
local U = require("bib_ui")

local POR_PAGINA = 6

local ESTADOS = {
    { id = "todos", texto = "Todos" },
    { id = "nuevo", texto = "Sin empezar" },
    { id = "leyendo", texto = "Leyendo" },
    { id = "terminado", texto = "Terminados" },
}

local function lista_filtrada(e)
    return D.filtrar({ genero = e.genero or nil, estado = e.estado or "todos" }, e.orden or "recientes")
end

local function texto_orden(id)
    for _, o in ipairs(D.ORDENES) do if o.id == id then return o.texto end end
    return "Recientes"
end

local function estrellas(n)
    if not n or n <= 0 then return nil end
    return string.rep("★", n) .. string.rep("☆", 5 - n)
end

local function linea_progreso(P, l, ancho)
    local paginas = l.paginas and (tostring(l.paginas) .. " págs.") or nil
    if l.estado == "terminado" then
        return U.linea("Terminado ✓" .. (paginas and (" · " .. paginas) or ""), "sans_neg", 26)
    end
    if not l.abierto or (l.porcentaje or 0) <= 0 then
        return U.linea(paginas and ("Sin empezar · " .. paginas) or "Sin empezar", "sans", 26, { color = U.GRIS_TEXTO })
    end
    local txt = U.linea(D.porcentaje(l.porcentaje) .. (paginas and (" · " .. paginas) or ""), "sans_neg", 26)
    local barra = U.barra(math.max(U.px(60), ancho - txt:getSize().w - U.px(16)), U.px(12), l.porcentaje)
    return U.fila({ barra, U.hueco_h(16), txt })
end

-- Fila de la lista --------------------------------------------------------------------

local function fila_libro(P, l, alto, ultima)
    D.estado(l)
    if not D.extra(l, true) then P:anotar_sin_portada(l) end
    local pw, ph = U.px(104), U.px(154)
    local portada = U.portada(l, pw, ph, { tam_titulo = 17, tam_autor = 10, relleno = 8, borde = 2.5, radio = 6 })
    local iw = P.CW - pw - U.px(26)
    local est = estrellas(l.estrellas)
    local titulo_w = iw - (est and U.px(150) or 0)
    local titulo = U.linea(l.titulo, "serif_neg", 32, { ancho_max = titulo_w })
    local fila_titulo = est and U.extremos(titulo, U.linea(est, "sans", 26), iw, "center") or titulo
    local autor = (l.autor or "Autor desconocido") .. " · " .. P.genero_corto(l.genero)
    local sinopsis = D.sinopsis(l)
    local info = U.columna({
        fila_titulo,
        U.hueco_v(4),
        U.linea(autor, "sans_ita", 27, { ancho_max = iw }),
        U.hueco_v(4),
        U.linea(sinopsis or "Sin sinopsis", "sans", 26, { color = U.GRIS_TEXTO, ancho_max = iw }),
        U.hueco_v(8),
        linea_progreso(P, l, iw),
    })
    local contenido = U.fila({ portada, U.hueco_h(26), info }, "center")
    local caja = U.caja({
        ancho = P.CW, alto = alto, valinear = "center",
        lados = (not ultima) and { abajo = true } or nil, borde = (not ultima) and U.px(2) or 0,
    }, contenido)
    return U.tocable(caja, function() P:ver_libro(l) end, function() P:menu_libro(l) end)
end

-- Tarjeta del mosaico ------------------------------------------------------------------

local function tarjeta(P, l, ancho)
    D.estado(l)
    if not D.extra(l, true) then P:anotar_sin_portada(l) end
    local contenido = U.columna({
        U.portada(l, ancho, U.px(290), { tam_titulo = 32 }),
        U.hueco_v(12),
        U.linea(l.titulo, "sans_neg", 28, { ancho_max = ancho }),
        U.hueco_v(6),
        linea_progreso(P, l, ancho),
    })
    return U.tocable(contenido, function() P:ver_libro(l) end, function() P:menu_libro(l) end)
end

-- Vista Libros ---------------------------------------------------------------------------

local Libros = {}

function Libros.paginas(P, e)
    return math.max(1, math.ceil(#lista_filtrada(e) / POR_PAGINA))
end

function Libros.construir(P, e)
    e.pagina = e.pagina or 1
    e.modo = e.modo or "lista"
    local todos = lista_filtrada(e)
    local total_pag = math.max(1, math.ceil(#todos / POR_PAGINA))
    if e.pagina > total_pag then e.pagina = total_pag end

    local nombre_filtro = (e.genero or "Todos") .. " · " .. #todos
    if e.estado and e.estado ~= "todos" then
        for _, s in ipairs(ESTADOS) do if s.id == e.estado then nombre_filtro = s.texto .. " · " .. #todos end end
        if e.genero then nombre_filtro = P.genero_corto(e.genero) .. " · " .. nombre_filtro end
    end

    local circ_modo = U.circulo(e.modo == "lista" and "mosaico" or "lista", function()
        e.modo = (e.modo == "lista") and "mosaico" or "lista"
        P:reconstruir("flashui")
    end)
    local circ_buscar = U.circulo("buscar", function() P:buscar() end)
    local orden = U.boton(texto_orden(e.orden or "recientes"), function()
        local opciones = {}
        for _, o in ipairs(D.ORDENES) do
            table.insert(opciones, { texto = o.texto, marcada = (e.orden or "recientes") == o.id, accion = function()
                e.orden = o.id
                e.pagina = 1
                P:reconstruir("flashui")
            end })
        end
        P:elegir("Ordenar por", opciones)
    end, { icono = "abajo", lado_icono = 26, tam = 30, relleno_h = 26 })
    local circ_salir = P:boton_menu()
    local fijo = orden:getSize().w + circ_modo:getSize().w + circ_buscar:getSize().w + circ_salir:getSize().w + 4 * U.px(14)
    local filtro = U.boton(nombre_filtro, function() P:ir("filtro") end,
        { negro = true, ancho = P.CW - fijo, tam = 30 })
    local barra = U.fila({ filtro, U.hueco_h(14), orden, U.hueco_h(14), circ_modo, U.hueco_h(14), circ_buscar, U.hueco_h(14), circ_salir })

    local desde = (e.pagina - 1) * POR_PAGINA + 1
    local cuerpo
    if #todos == 0 then
        cuerpo = U.columna({
            U.hueco_v(60),
            U.parrafo("No hay libros con este filtro.", "serif_neg", 44, P.CW),
            U.hueco_v(24),
            U.boton("Quitar filtro", function()
                e.genero, e.estado, e.pagina = nil, "todos", 1
                P:reconstruir("flashui")
            end, { negro = true }),
        })
    elseif e.modo == "mosaico" then
        local col_w = math.floor((P.CW - 2 * U.px(28)) / 3)
        local filas = {}
        for f = 0, 1 do
            local fila = U.fila({}, "top")
            for c = 0, 2 do
                local l = todos[desde + f * 3 + c]
                if l then
                    if c > 0 then table.insert(fila, U.hueco_h(28)) end
                    table.insert(fila, tarjeta(P, l, col_w))
                end
            end
            table.insert(filas, fila)
            if f == 0 then table.insert(filas, U.hueco_v(30)) end
        end
        cuerpo = U.columna(filas)
    else
        local filas = { P:linea(P.CW, 3) }
        local alto_fila = U.px(180)
        for i = desde, math.min(desde + POR_PAGINA - 1, #todos) do
            table.insert(filas, fila_libro(P, todos[i], alto_fila, i == math.min(desde + POR_PAGINA - 1, #todos)))
        end
        cuerpo = U.columna(filas)
    end

    local arriba = { barra, U.hueco_v(22), cuerpo }
    local abajo = {
        P:indicador("‹  Página " .. e.pagina .. " de " .. total_pag .. " · desliza para pasar  ›"),
        U.hueco_v(14),
        P:nav("libros"),
    }
    return P:componer(arriba, abajo)
end

-- Vista Filtro ------------------------------------------------------------------------------

--- «Ordenar: Cantidad | Nombre» junto a la etiqueta Género («Todos los géneros» siempre arriba).
local function orden_generos(P)
    local actual = D.orden_generos()
    local function boton(id, texto)
        return U.boton(texto, function()
            G_reader_settings:saveSetting("biblioteca_orden_generos", id)
            P:reconstruir("ui")
        end, { negro = actual == id, alto = 52, tam = 24, relleno_h = 20 })
    end
    return U.fila({
        U.linea("Ordenar", "sans", 24, { color = U.GRIS_TEXTO }), U.hueco_h(14),
        boton("cantidad", "Cantidad"), U.hueco_h(10), boton("nombre", "Nombre"),
    }, "center")
end

local Filtro = {}

function Filtro.construir(P)
    local e = P:est_de("libros")
    local cab = P:cabecera("Filtrar libros", nil, U.fila({
        U.circulo("cerrar", function() P:volver() end, { lado_icono = 30 }), U.hueco_h(14), P:boton_menu() }))

    -- Estado: control segmentado de 76 px
    local alto_seg = U.px(76)
    local b = U.px(3)
    local seg = U.fila({}, "top")
    local interior = P.CW - 2 * b
    local usado = 0
    for i, s in ipairs(ESTADOS) do
        local w = (i == #ESTADOS) and (interior - usado) or math.floor(interior / #ESTADOS)
        usado = usado + w
        local activo = (e.estado or "todos") == s.id
        local celda = U.caja({
            ancho = w, alto = alto_seg - 2 * b, fondo = activo and U.NEGRO or U.BLANCO,
            lados = (i > 1) and { izquierda = true } or nil, borde = b,
            alinear = "center", valinear = "center",
        }, U.linea(s.texto, "sans_neg", 26, { color = activo and U.BLANCO or U.NEGRO }))
        table.insert(seg, U.tocable(celda, function()
            e.estado = s.id
            e.pagina = 1
            P:reconstruir("ui")
        end))
    end
    local segmentado = U.caja({ ancho = P.CW, alto = alto_seg, borde = b, radio = math.floor(alto_seg / 2),
        fondo = U.BLANCO, recortar = true }, seg)

    -- Géneros: filas de 92 px
    local filas = { P:linea(P.CW, 3) }
    -- Las cantidades siguen al estado elegido arriba.
    local generos = D.generos(e.estado)
    local total = 0
    for _, g in ipairs(generos) do total = total + g.cantidad end
    local opciones = { { nombre = nil, texto = "Todos los géneros", cantidad = total } }
    for _, g in ipairs(generos) do
        table.insert(opciones, { nombre = g.nombre, texto = g.nombre, cantidad = g.cantidad })
    end
    for i, o in ipairs(opciones) do
        local activo = (e.genero or nil) == o.nombre
        local color = activo and U.BLANCO or (o.cantidad == 0 and U.GRIS_SOMBRA or U.NEGRO)
        local contenido = U.extremos(
            U.linea(o.texto, "sans_neg", 32, { color = color, ancho_max = P.CW - U.px(140) }),
            U.linea(tostring(o.cantidad), "sans", 30, { color = activo and U.BLANCO or U.GRIS_TEXTO }),
            P.CW - U.px(16))
        local fila = U.caja({
            ancho = P.CW, alto = U.px(92), fondo = activo and U.NEGRO or U.BLANCO,
            relleno = { 0, 8, 0, 8 }, valinear = "center",
            -- la última fila va sin línea (sin borde: con borde y sin lados la caja dibuja un recuadro)
            lados = (i < #opciones) and { abajo = true } or nil, borde = (i < #opciones) and U.px(2) or 0,
        }, contenido)
        table.insert(filas, U.tocable(fila, function()
            e.genero = o.nombre
            e.pagina = 1
            P:ir("libros", nil, true)
        end))
    end

    local arriba = {
        cab, U.hueco_v(26),
        U.etiqueta("Estado"), U.hueco_v(12), segmentado,
        U.hueco_v(26),
        U.extremos(U.etiqueta("Género"), orden_generos(P), P.CW, "center"), U.hueco_v(8), U.columna(filas),
    }
    return P:componer(arriba, {})
end

return { libros = Libros, filtro = Filtro }
