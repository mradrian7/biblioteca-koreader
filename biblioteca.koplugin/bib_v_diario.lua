--[[
El Periódico: lee la edición del día de un archivo JSON en el Kindle
(por defecto /mnt/us/periodico/edicion.json). Formato en README.md.
Página 1: nota principal y dos más. Siguientes: cuatro notas por página.
]]

local D = require("bib_datos")
local TextViewer = require("ui/widget/textviewer")
local U = require("bib_ui")
local UIManager = require("ui/uimanager")

local V = {}

local function paginas_de(ed)
    local n = #ed.notas
    if n <= 3 then return 1 end
    return 1 + math.ceil((n - 3) / 4)
end

function V.paginas()
    local ed = D.periodico()
    return ed and paginas_de(ed) or 1
end

local function leer(nota)
    local partes = {}
    if nota.bajada and nota.bajada ~= "" then table.insert(partes, nota.bajada) end
    if nota.cuerpo and nota.cuerpo ~= "" then table.insert(partes, nota.cuerpo) end
    local pie = {}
    if nota.fuente then table.insert(pie, nota.fuente) end
    if nota.url then table.insert(pie, nota.url) end
    if #pie > 0 then table.insert(partes, table.concat(pie, " · ")) end
    UIManager:show(TextViewer:new{
        title = nota.titular or "",
        text = table.concat(partes, "\n\n"),
        justified = false,
    })
end

local function minutos(nota)
    if nota.minutos then return nota.minutos .. " min" end
    local palabras = 0
    for _ in tostring(nota.cuerpo or ""):gmatch("%S+") do palabras = palabras + 1 end
    if palabras == 0 then return nil end
    return math.max(1, math.floor(palabras / 220 + 0.5)) .. " min"
end

local function antetitulo(nota)
    local partes = {}
    if nota.seccion and nota.seccion ~= "" then table.insert(partes, nota.seccion) end
    if nota.fuente and nota.fuente ~= "" then table.insert(partes, nota.fuente) end
    return table.concat(partes, " · ")
end

local function nota_secundaria(P, nota, ultima)
    local iw = P.CW - U.px(60)
    local pie = {}
    if nota.fuente then table.insert(pie, nota.fuente) end
    local m = minutos(nota)
    if m then table.insert(pie, m) end
    local col = {}
    if nota.seccion and nota.seccion ~= "" then
        table.insert(col, U.etiqueta(nota.seccion))
        table.insert(col, U.hueco_v(8))
    end
    table.insert(col, U.parrafo(nota.titular or "", "serif_neg", 38, iw, { lineas_max = 2, interlineado = 0.1 }))
    if #pie > 0 then
        table.insert(col, U.hueco_v(8))
        table.insert(col, U.linea(table.concat(pie, " · "), "sans", 26, { color = U.GRIS_TEXTO, ancho_max = iw }))
    end
    local contenido = U.extremos(U.columna(col), U.icono("derecha", 36), P.CW)
    local caja = U.caja({ ancho = P.CW, relleno = { 24, 0, 24, 0 },
        lados = (not ultima) and { abajo = true } or nil, borde = (not ultima) and U.px(3) or 0 }, contenido)
    return U.tocable(caja, function() leer(nota) end)
end

function V.construir(P, e)
    e.pagina = e.pagina or 1
    local ed, motivo = D.periodico()
    local cabecera = U.extremos(
        U.linea("El Periódico", "serif_neg", 76),
        U.fila({
            U.boton("RSS ›", function() P:ir("rss", { pagina = 1 }) end, { alto = 80, tam = 30 }),
            U.hueco_h(14),
            U.circulo("otro", function() P:reconstruir("full") end, { lado_icono = 36 }),
            U.hueco_h(14),
            P:boton_menu(),
        }),
        P.CW)
    local arriba = { cabecera, U.hueco_v(10), P:linea_doble(P.CW) }
    local abajo = {}

    if not ed then
        local texto = motivo == "invalido"
            and "El archivo de la edición no tiene el formato esperado."
            or "Todavía no hay una edición en el Kindle."
        table.insert(arriba, U.hueco_v(40))
        table.insert(arriba, U.parrafo(texto, "serif_neg", 44, P.CW))
        table.insert(arriba, U.hueco_v(20))
        table.insert(arriba, U.parrafo("El periódico se lee del archivo " .. D.ruta_periodico()
            .. ". Cuando exista, la portada aparece aquí.", "sans", 30, P.CW, { color = U.GRIS_TEXTO }))
        table.insert(abajo, P:nav("diario"))
        return P:componer(arriba, abajo)
    end

    local total = paginas_de(ed)
    if e.pagina > total then e.pagina = total end
    local fecha_t = D.fecha_iso(ed.fecha) or ed.modificado or os.time()
    local datos_ed = {}
    if ed.hora then table.insert(datos_ed, ed.hora) end
    table.insert(datos_ed, #ed.notas .. " notas")
    table.insert(arriba, U.caja({ ancho = P.CW, relleno = { 14, 0, 14, 0 }, lados = { abajo = true }, borde = U.px(3) },
        U.extremos(U.linea(D.fecha_larga(fecha_t, true), "sans_neg", 28),
            U.linea(table.concat(datos_ed, " · "), "sans_neg", 28), P.CW)))
    table.insert(arriba, U.hueco_v(26))

    if e.pagina == 1 then
        local lead = ed.notas[1]
        local ante = antetitulo(lead)
        if ante ~= "" then
            table.insert(arriba, U.etiqueta(ante))
            table.insert(arriba, U.hueco_v(18))
        end
        table.insert(arriba, U.tocable(U.parrafo(lead.titular or "", "serif_neg", 58, P.CW,
            { lineas_max = 3, interlineado = 0.05 }), function() leer(lead) end))
        if lead.bajada and lead.bajada ~= "" then
            table.insert(arriba, U.hueco_v(18))
            table.insert(arriba, U.parrafo(lead.bajada, "serif_ita", 32, P.CW,
                { lineas_max = 2, interlineado = 0.25, color = U.GRIS_TEXTO }))
        end
        table.insert(arriba, U.hueco_v(24))
        local fila = { U.boton("Leer nota", function() leer(lead) end, { negro = true }) }
        local m = minutos(lead)
        if m then
            table.insert(fila, U.hueco_h(24))
            table.insert(fila, U.linea(m, "sans", 28, { color = U.GRIS_TEXTO }))
        end
        table.insert(arriba, U.fila(fila))
        table.insert(arriba, U.hueco_v(30))
        table.insert(arriba, P:linea(P.CW, 3))
        for i = 2, math.min(3, #ed.notas) do
            table.insert(arriba, nota_secundaria(P, ed.notas[i], i == math.min(3, #ed.notas)))
        end
    else
        local desde = 4 + (e.pagina - 2) * 4
        local hasta = math.min(desde + 3, #ed.notas)
        table.insert(arriba, P:linea(P.CW, 3))
        for i = desde, hasta do
            table.insert(arriba, nota_secundaria(P, ed.notas[i], i == hasta))
        end
    end

    local nombre = e.pagina == 1 and "Portada" or ("Página " .. e.pagina)
    table.insert(abajo, P:indicador("‹  " .. nombre .. " · " .. e.pagina .. " de " .. total .. "  ›"))
    table.insert(abajo, U.hueco_v(18))
    table.insert(abajo, P:nav("diario"))
    return P:componer(arriba, abajo)
end

return V
