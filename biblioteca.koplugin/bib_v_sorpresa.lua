--[[
Sorpréndeme: un libro al azar con filtros y el motivo de la elección.
]]

local D = require("bib_datos")
local U = require("bib_ui")

local V = {}

local function filtros_de(e)
    e.filtros = e.filtros or { sin_empezar = true }
    return e.filtros
end

local function elegir(e, excluir)
    local f = filtros_de(e)
    local actual = D.leyendo_ahora()
    local libro, motivo = D.sorpresa(f, excluir, actual)
    e.ruta = libro and libro.ruta or nil
    e.motivo = motivo
    e.sin_resultado = (libro == nil)
end

local function chip(texto, activo, accion)
    local alto = U.px(72)
    local t = U.linea(texto, "sans_neg", 28, { color = activo and U.BLANCO or U.NEGRO })
    local c = U.caja({
        ancho = t:getSize().w + 2 * U.px(28), alto = alto, borde = U.px(3), radio = math.floor(alto / 2),
        fondo = activo and U.NEGRO or U.BLANCO, alinear = "center", valinear = "center",
    }, t)
    return U.tocable(c, accion)
end

function V.construir(P, e)
    local f = filtros_de(e)
    if not e.ruta and not e.sin_resultado then elegir(e) end
    local libro = e.ruta and D.libro(e.ruta)
    if libro and not e.motivo then e.motivo = D.motivo(libro, D.leyendo_ahora()) end

    local function alternar(clave)
        return function()
            f[clave] = not f[clave]
            elegir(e)
            P:reconstruir("ui")
        end
    end
    local texto_genero = f.genero and P.genero_corto(f.genero) or "Género"
    local chips = U.fila({
        chip("Sin empezar", f.sin_empezar, alternar("sin_empezar")), U.hueco_h(14),
        chip("Ficción", f.ficcion, alternar("ficcion")), U.hueco_h(14),
        chip("Corto", f.corto, alternar("corto")), U.hueco_h(14),
        chip(texto_genero .. " ▾", f.genero ~= nil, function()
            local opciones = { { texto = "Cualquier género", marcada = f.genero == nil, accion = function()
                f.genero = nil; elegir(e); P:reconstruir("ui")
            end } }
            for _, g in ipairs(D.generos()) do
                table.insert(opciones, { texto = g.nombre .. " · " .. g.cantidad, marcada = f.genero == g.nombre,
                    accion = function() f.genero = g.nombre; elegir(e); P:reconstruir("ui") end })
            end
            P:elegir("Elegir género", opciones)
        end),
    })

    local arriba = {
        P:barra_volver("Volver"),
        U.hueco_v(16),
        U.linea("Sorpréndeme", "serif_neg", 60),
        U.hueco_v(10),
        U.linea("Un libro al azar de tus " .. #D.libros(), "sans", 28, { color = U.GRIS_TEXTO }),
        U.hueco_v(30),
        chips,
        U.hueco_v(36),
    }
    local abajo = {}

    if not libro then
        table.insert(arriba, U.parrafo("Ningún libro cumple estos filtros.", "serif_neg", 44, P.CW))
        table.insert(arriba, U.hueco_v(16))
        table.insert(arriba, U.parrafo("Quita alguno para ver más opciones.", "sans", 30, P.CW, { color = U.GRIS_TEXTO }))
    else
        D.estado(libro)
        if not D.extra(libro, true) then P:anotar_sin_portada(libro) end
        local pw, ph = U.px(360), U.px(540)
        local portada = U.portada(libro, pw, ph, { tam_titulo = 60, sombra = U.px(12), radio = 10, relleno = 28, tam_autor = 18 })
        local iw = P.CW - pw - U.px(12) - U.px(40)
        local motivo = U.caja({ ancho = iw, borde = U.px(3), radio = U.px(24), relleno = U.px(24) }, U.columna({
            U.etiqueta("Por qué este"), U.hueco_v(10),
            U.parrafo(e.motivo or "", "sans", 30, iw - 2 * U.px(24) - 2 * U.px(3), { lineas_max = 5, interlineado = 0.25 }),
        }))
        local datos = U.columna({
            U.etiqueta(P.genero_corto(libro.genero)),
            U.hueco_v(18),
            U.parrafo(libro.titulo, "serif_neg", 56, iw, { lineas_max = 4, interlineado = 0.04 }),
            U.hueco_v(18),
            U.linea(libro.autor or "", "serif_ita", 32, { color = U.GRIS_TEXTO, ancho_max = iw }),
        })
        local libre = ph - datos:getSize().h - motivo:getSize().h
        local derecha = U.columna({ datos, U.hueco_v_px(math.max(U.px(18), libre)), motivo })
        table.insert(arriba, U.fila({
            U.tocable(portada, function() P:ver_libro(libro) end),
            U.hueco_h(40),
            derecha,
        }, "top"))
        local mitad = math.floor((P.CW - U.px(20)) / 2)
        table.insert(abajo, U.fila({
            U.boton("Abrir", function() P:abrir_libro(libro) end,
                { negro = true, alto = 96, ancho = mitad, icono = "play", lado_icono = 28 }),
            U.hueco_h(20),
            U.boton("Otro", function()
                elegir(e, { [libro.ruta] = true })
                P:reconstruir("ui")
            end, { alto = 96, ancho = P.CW - mitad - U.px(20), icono = "otro", lado_icono = 34 }),
        }))
        table.insert(abajo, U.hueco_v(26))
    end
    table.insert(abajo, P:nav(nil))
    return P:componer(arriba, abajo)
end

return V
