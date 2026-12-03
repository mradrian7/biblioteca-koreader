--[[
Bloqueo con PIN de la Biblioteca (2 a 6 dígitos).

- Si está activo, pide el PIN al abrir KOReader y al despertar el Kindle, también
  dentro de un libro. Al acertar, se vuelve a donde estabas.
- El PIN no se guarda: solo su huella SHA-256 con sal y su largo, en los ajustes de
  KOReader (`biblioteca_pin` = { sal, huella, largo }). Con el largo se comprueba solo
  al terminar de teclearlo, sin tecla de entrar.
- Pantalla minimalista: en blanco y con el teclado abajo a la derecha (ver construir).
- Tras 5 fallos seguidos hay que esperar 30 s; cada tanda de 5 fallos más duplica la
  espera (hasta 15 min). La espera sobrevive a reiniciar KOReader.
- Se pone, se quita y se cambia desde el menú ☰ de la Biblioteca (quitar y cambiar
  piden el PIN actual).
- Si se olvida: con el Kindle conectado al Mac, borrar la entrada `biblioteca_pin` de
  koreader/settings.reader.lua con KOReader cerrado (ver README).

Protege KOReader, no el sistema del Kindle ni el acceso por USB.
]]

local Device = require("device")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local UIManager = require("ui/uimanager")
local logger = require("logger")
local Screen = Device.screen

local U = require("bib_ui")

local B = {
    MIN = 2,
    MAX = 6,
    FALLOS_POR_TANDA = 5,
    ESPERA_BASE = 30,       -- segundos tras la primera tanda de fallos
    ESPERA_MAX = 15 * 60,
    CLAVE = "biblioteca_pin",
    instancia = nil,        -- pantalla de bloqueo abierta
    arranque_hecho = false, -- ya se pidió el PIN al abrir KOReader en esta sesión
}

-- PIN guardado --------------------------------------------------------------------------

local function huella(sal, pin)
    local ok, sha2 = pcall(require, "ffi/sha2")
    if not ok or not sha2 or not sha2.sha256 then error("Falta ffi/sha2 para el PIN") end
    return sha2.sha256(sal .. ":" .. pin)
end

local function sal_nueva()
    local partes = { tostring(os.time()) }
    for _ = 1, 4 do table.insert(partes, string.format("%08x", math.random(0, 0x7fffffff))) end
    return table.concat(partes, "-")
end

function B.activo()
    local g = G_reader_settings:readSetting(B.CLAVE)
    return type(g) == "table" and type(g.huella) == "string" and type(g.sal) == "string"
end

function B.es_valido(pin)
    return type(pin) == "string" and pin:match("^%d+$") ~= nil and #pin >= B.MIN and #pin <= B.MAX
end

function B.guardar(pin)
    if not B.es_valido(pin) then return false end
    local sal = sal_nueva()
    G_reader_settings:saveSetting(B.CLAVE, { sal = sal, huella = huella(sal, pin), largo = #pin })
    G_reader_settings:delSetting("biblioteca_pin_fallos")
    G_reader_settings:delSetting("biblioteca_pin_espera")
    G_reader_settings:flush()
    return true
end

function B.quitar()
    G_reader_settings:delSetting(B.CLAVE)
    G_reader_settings:delSetting("biblioteca_pin_fallos")
    G_reader_settings:delSetting("biblioteca_pin_espera")
    G_reader_settings:flush()
end

--- Segundos que faltan para poder volver a intentar (0 si ya se puede).
function B.espera()
    local hasta = G_reader_settings:readSetting("biblioteca_pin_espera") or 0
    return math.max(0, hasta - os.time())
end

--- Comprueba el PIN y lleva la cuenta de fallos. Devuelve true, o false y la espera.
function B.comprobar(pin)
    local g = G_reader_settings:readSetting(B.CLAVE)
    if type(g) ~= "table" then return true end
    if B.espera() > 0 then return false, B.espera() end
    if B.es_valido(pin) and huella(g.sal, pin) == g.huella then
        if g.largo ~= #pin then -- PIN puesto antes de guardar su largo
            g.largo = #pin
            G_reader_settings:saveSetting(B.CLAVE, g)
        end
        G_reader_settings:delSetting("biblioteca_pin_fallos")
        G_reader_settings:delSetting("biblioteca_pin_espera")
        return true
    end
    local fallos = (G_reader_settings:readSetting("biblioteca_pin_fallos") or 0) + 1
    G_reader_settings:saveSetting("biblioteca_pin_fallos", fallos)
    local espera = 0
    if fallos % B.FALLOS_POR_TANDA == 0 then
        local tanda = fallos / B.FALLOS_POR_TANDA
        espera = math.min(B.ESPERA_MAX, B.ESPERA_BASE * 2 ^ (tanda - 1))
        G_reader_settings:saveSetting("biblioteca_pin_espera", os.time() + espera)
    end
    G_reader_settings:flush()
    return false, espera
end

-- Pantalla del teclado ------------------------------------------------------------------

--[[ modos:
  "desbloquear": sin cancelar; al acertar se cierra.
  "verificar":   pide el PIN actual; con «Cancelar»; al acertar llama a al_acertar.
  "nuevo":       pide un PIN nuevo y lo repite; al terminar llama a al_acertar(pin).
]]
local Teclado = InputContainer:extend{
    name = "biblioteca_bloqueo",
    covers_fullscreen = true,
    modal = true, -- siempre encima: lo que se abra después queda debajo
    modo = "desbloquear",
    titulo = nil,
    al_acertar = nil,
}

function Teclado:init()
    self.W, self.H = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = self.W, h = self.H }
    self.escrito = ""
    self.primero = nil -- en modo «nuevo», el PIN de la primera vuelta
    self.aviso = nil
    -- Atrapa todos los toques y deslizamientos que no caen en una tecla.
    self.ges_events = {
        TocarFuera = { GestureRange:new{ ges = "tap", range = function() return self.dimen end } },
        DeslizarFuera = { GestureRange:new{ ges = "swipe", range = function() return self.dimen end } },
        MantenerFuera = { GestureRange:new{ ges = "hold", range = function() return self.dimen end } },
    }
    self:construir()
end

function Teclado:onTocarFuera() return true end
function Teclado:onDeslizarFuera() return true end
function Teclado:onMantenerFuera() return true end

function Teclado:texto_titulo()
    if self.titulo then return self.titulo end
    if self.modo == "nuevo" then return self.primero and "Repite el PIN" or "Elige un PIN" end
    if self.modo == "verificar" then return "Escribe tu PIN actual" end
    return "Escribe tu PIN"
end

--- Tecla redonda de trazo fino. `lado` en píxeles reales.
local function tecla(texto, accion, lado, opciones)
    opciones = opciones or {}
    local apagada = opciones.apagada
    local contenido = U.linea(texto, opciones.tipo or "serif", opciones.tam or 56,
        { color = apagada and U.GRIS_SOMBRA or (opciones.color or U.NEGRO) })
    return U.tocable(U.caja({
        ancho = lado, alto = lado,
        borde = opciones.sin_borde and 0 or U.px(2), radio = math.floor(lado / 2),
        fondo = U.BLANCO,
        color_borde = apagada and U.GRIS_PISTA or U.GRIS_SOMBRA,
        alinear = "center", valinear = "center",
    }, contenido), accion)
end

--- Largo del PIN guardado (nil si se puso antes de guardarlo: entonces hace falta «→»).
local function largo_guardado()
    local g = G_reader_settings:readSetting(B.CLAVE)
    return type(g) == "table" and tonumber(g.largo) or nil
end

--[[ Pantalla minimalista: en blanco, con solo el teclado en el cuadrante de abajo a la
derecha. Al desbloquear no hay hora, título ni puntos: el PIN se comprueba solo al
llegar a su largo (o con «→» si no se conoce); si falla, la pantalla parpadea y se
vuelve a empezar. Durante la espera las teclas salen en gris. Al poner, cambiar o
quitar el PIN (desde ☰) sí hay un título, puntos y «Cancelar» arriba a la izquierda. ]]
function Teclado:construir()
    if self[1] then self[1]:free(); self[1] = nil end
    local W, H = self.W, self.H
    local M = U.px(44)          -- margen a los bordes y al centro de la pantalla
    local hueco = U.px(26)
    local espera = (self.modo ~= "nuevo") and B.espera() or 0
    local apagado = espera > 0
    self.auto_largo = (self.modo ~= "nuevo") and largo_guardado() or nil
    -- teclado 3 × 4 dentro del cuadrante de abajo a la derecha
    local ancho_q, alto_q = math.floor(W / 2) - 2 * M, math.floor(H / 2) - 2 * M
    local lado = math.floor(math.min((ancho_q - 2 * hueco) / 3, (alto_q - 3 * hueco) / 4))
    local tam = math.floor(lado * 0.4)
    local filas = {}
    local function digito(d)
        return tecla(tostring(d), function() self:teclear(tostring(d), apagado) end, lado,
            { apagada = apagado, tam = tam })
    end
    for f = 0, 2 do
        local fila = {}
        for c = 1, 3 do
            table.insert(fila, digito(f * 3 + c))
            if c < 3 then table.insert(fila, U.hueco_h_px(hueco)) end
        end
        table.insert(filas, U.fila(fila, "center"))
        table.insert(filas, U.hueco_v_px(hueco))
    end
    local borrar = tecla("‹", function()
        if self:puede_teclear(apagado) and #self.escrito > 0 then
            self.escrito = self.escrito:sub(1, -2)
            if self.modo ~= "desbloquear" then self:refrescar() end
        end
    end, lado, { sin_borde = true, apagada = apagado, tam = tam, color = U.GRIS_MEDIO })
    local ultima
    if self.auto_largo then
        ultima = U.hueco_h_px(lado)
    else
        ultima = tecla("→", function() self:entrar() end, lado,
            { sin_borde = true, apagada = apagado, tam = tam, tipo = "sans", color = U.GRIS_MEDIO })
    end
    table.insert(filas, U.fila({ borrar, U.hueco_h_px(hueco), digito(0), U.hueco_h_px(hueco), ultima }, "center"))
    local teclado = U.columna(filas, "center")
    local tk = teclado:getSize()

    -- arriba a la izquierda, solo al poner, cambiar o quitar el PIN
    local cabecera
    if self.modo ~= "desbloquear" then
        local ancho_c = W - 2 * M
        local puntos = U.fila({}, "center")
        local lado_p = U.px(22)
        for i = 1, B.MAX do
            local lleno = i <= #self.escrito
            table.insert(puntos, U.rect(lado_p, lado_p, lleno and U.NEGRO or U.GRIS_PISTA,
                math.floor(lado_p / 2), lleno and 0 or U.px(2)))
            if i < B.MAX then table.insert(puntos, U.hueco_h(16)) end
        end
        local aviso = self.aviso
        if apagado then
            aviso = "Demasiados intentos. Espera " .. (espera >= 60 and (math.ceil(espera / 60) .. " min") or (espera .. " s")) .. "."
        end
        local nota = aviso or (self.modo == "nuevo" and ("De " .. B.MIN .. " a " .. B.MAX .. " dígitos") or " ")
        cabecera = U.columna({
            U.linea(self:texto_titulo(), "serif", 44),
            U.hueco_v(14),
            U.linea(nota, "sans", 28, { color = aviso and U.NEGRO or U.GRIS_TEXTO }),
            U.hueco_v(30),
            puntos,
            U.hueco_v(40),
            U.tocable(U.caja({ alto = U.px(60), valinear = "center" },
                U.linea("Cancelar", "sans", 30, { color = U.GRIS_MEDIO })), function() self:cerrar() end),
        })
        cabecera = U.caja({ ancho = ancho_c }, cabecera)
    end
    local alto_cab = cabecera and cabecera:getSize().h or 0
    local partes = {}
    if cabecera then table.insert(partes, cabecera) end
    table.insert(partes, U.hueco_v_px(H - 2 * M - alto_cab - tk.h))
    table.insert(partes, U.fila({ U.hueco_h_px(W - 2 * M - tk.w), teclado }))
    self[1] = U.caja({ ancho = W, alto = H, fondo = U.BLANCO, relleno = { M, M, M, M } }, U.columna(partes))
    if apagado and not self._reloj_espera then
        self._reloj_espera = function()
            self._reloj_espera = nil
            if B.instancia == self then self:refrescar() end
        end
        UIManager:scheduleIn(espera + 1, self._reloj_espera)
    end
end

--- Un dígito. Al desbloquear no se redibuja nada (no hay puntos) y, si se conoce el
--- largo del PIN, se comprueba solo al llegar a él.
function Teclado:teclear(d, apagado)
    if not self:puede_teclear(apagado) or #self.escrito >= B.MAX then return end
    self.escrito = self.escrito .. d
    self.aviso = nil
    if self.auto_largo and #self.escrito >= self.auto_largo then
        self:entrar()
    elseif self.modo ~= "desbloquear" then
        self:refrescar()
    end
end

--- La espera se mira al momento (no la de cuando se dibujó el teclado): si ya pasó,
--- se redibuja con las teclas activas y se acepta el toque.
function Teclado:puede_teclear(estaba_apagado)
    if self.modo ~= "nuevo" and B.espera() > 0 then return false end
    if estaba_apagado then self:construir() end
    return true
end

function Teclado:refrescar(modo)
    self:construir()
    UIManager:setDirty(self, modo or "ui")
end

function Teclado:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.W, h = self.H }
    if self[1] then self[1]:paintTo(bb, x, y) end
end

function Teclado:entrar()
    local pin = self.escrito
    if not self:puede_teclear(false) then return end
    if self.modo == "nuevo" then
        if not B.es_valido(pin) then
            self.aviso = "El PIN debe tener de " .. B.MIN .. " a " .. B.MAX .. " dígitos."
        elseif not self.primero then
            self.primero = pin
        elseif pin ~= self.primero then
            self.primero = nil
            self.aviso = "No coinciden. Empieza de nuevo."
        else
            local cb = self.al_acertar
            self:cerrar()
            if cb then cb(pin) end
            return
        end
        self.escrito = ""
        self:refrescar()
        return
    end
    if #pin == 0 then return end
    local ok, espera = B.comprobar(pin)
    if ok then
        local cb = self.al_acertar
        self:cerrar()
        if cb then cb() end
        return
    end
    self.escrito = ""
    self.aviso = (espera and espera > 0) and nil or "PIN incorrecto."
    -- al desbloquear, el único aviso es un parpadeo completo de la pantalla
    self:refrescar(self.modo == "desbloquear" and "full" or nil)
end

function Teclado:cerrar()
    if self._reloj_espera and UIManager.unschedule then UIManager:unschedule(self._reloj_espera) end
    self._reloj_espera = nil
    if B.instancia == self then B.instancia = nil end
    UIManager:close(self, "full")
end

--- Abre el teclado. opciones = { modo, titulo, al_acertar }.
function B.mostrar(opciones)
    opciones = opciones or {}
    if B.instancia then
        if opciones.modo == nil or opciones.modo == "desbloquear" then return B.instancia end
        B.instancia:cerrar()
    end
    local ok, t = pcall(Teclado.new, Teclado, opciones)
    if not ok then
        logger.err("Biblioteca: no se pudo abrir el bloqueo", t)
        return nil
    end
    B.instancia = t
    UIManager:show(t, "full")
    return t
end

--- Bloquea si hay PIN (al abrir KOReader y al despertar).
function B.bloquear()
    if not B.activo() then return end
    if B.instancia and B.instancia.modo == "desbloquear" then return end
    B.mostrar({ modo = "desbloquear" })
end

-- Exportado para las pruebas.
B.Teclado = Teclado

return B
