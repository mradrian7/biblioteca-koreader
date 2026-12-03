-- Simulador mínimo de KOReader para construir y pintar las vistas del plugin.
-- Uso: luajit simulador.lua <carpeta_plugin> <carpeta_frontend_koreader>
local PLUGIN, FRONT = arg[1], arg[2]
package.path = PLUGIN .. "/?.lua;" .. FRONT .. "/?.lua;" .. package.path

local P = package.preload
local llamadas = { pintadas = 0, avisos = {}, abiertos = {}, dialogos = 0 }
_G.LLAMADAS = llamadas

-- Ajustes globales
local ajustes = { twelve_hour_clock = true }
_G.G_reader_settings = {
    readSetting = function(_, k) return ajustes[k] end,
    saveSetting = function(_, k, v) ajustes[k] = v end,
    isTrue = function(_, k) return ajustes[k] == true end,
    nilOrTrue = function(_, k) return ajustes[k] == nil or ajustes[k] == true end,
    flipNilOrTrue = function(_, k) ajustes[k] = not (ajustes[k] == nil or ajustes[k] == true) end,
    delSetting = function(_, k) ajustes[k] = nil end,
    flush = function() end,
}

P["dbg"] = function() return { dassert = function() end, guard = function() end } end
P["ui/bidi"] = function() return { mirroredUILayout = function() return false end } end
P["logger"] = function()
    local function log(nivel) return function(...) if nivel ~= "dbg" then io.stderr:write("[" .. nivel .. "] ", table.concat((function(...) local t = {} for i = 1, select("#", ...) do t[#t + 1] = tostring(select(i, ...)) end return t end)(...), " "), "\n") end end end
    return { dbg = log("dbg"), info = log("info"), warn = log("warn"), err = log("err") }
end
P["gettext"] = function() return function(s) return s end end

-- Blitbuffer falso que valida argumentos
P["ffi/blitbuffer"] = function()
    return { COLOR_BLACK = 0, COLOR_WHITE = 255, Color8 = function(v) return v end }
end
local function bb_falso()
    local bb = {}
    local function validar(nombre, ...)
        local n = select("#", ...)
        for i = 1, n do
            local v = select(i, ...)
            if v == nil then error(nombre .. ": argumento " .. i .. " es nil", 3) end
            if type(v) == "number" and v ~= v then error(nombre .. ": argumento " .. i .. " es NaN", 3) end
        end
        llamadas.pintadas = llamadas.pintadas + 1
    end
    function bb:paintRect(x, y, w, h, c) validar("paintRect", x, y, w, h, c) end
    function bb:paintRoundedRect(x, y, w, h, c, r) validar("paintRoundedRect", x, y, w, h, c, r or 0) end
    function bb:paintBorder(x, y, w, h, bw, c, r) validar("paintBorder", x, y, w, h, bw, c, r) end
    return bb
end
_G.BB_FALSO = bb_falso

local Screen = {
    getWidth = function() return 1072 end,
    getHeight = function() return 1448 end,
    scaleBySize = function(_, v) local s = 1072 / 600 return math.ceil(v * s) end,
}
P["device"] = function()
    return {
        screen = Screen,
        hasKeys = function() return false end,
        hasBattery = function() return true end,
        getPowerDevice = function() return { getCapacity = function() return 96 end } end,
        hasWifiToggle = function() return true end,
    }
end

P["ui/font"] = function()
    return { getFace = function(_, nombre, tam)
        if tam == nil or tam ~= tam then error("getFace con tamaño inválido") end
        return { size = Screen:scaleBySize(tam), nombre = nombre }
    end }
end

P["ui/gesturerange"] = function()
    return { new = function(_, o) return o end }
end

local Widget = require("ui/widget/widget")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local Geom = require("ui/geometry")

P["ui/widget/container/inputcontainer"] = function()
    local IC = WidgetContainer:extend{}
    function IC:paintTo(bb, x, y)
        if not self[1] then return end
        local s = self[1]:getSize()
        self.dimen = Geom:new{ x = x, y = y, w = s.w, h = s.h }
        self[1]:paintTo(bb, x, y)
    end
    return IC
end

local function ancho_texto(t, cara)
    -- aproxima: 0,52 em por carácter (UTF-8 contado por caracteres)
    local n = 0
    for _ in tostring(t):gmatch("[^\128-\191]") do n = n + 1 end
    return math.floor(n * cara.size * 0.52)
end

P["ui/widget/textwidget"] = function()
    local TW = Widget:extend{}
    function TW:getSize()
        if not self.face then error("TextWidget sin face") end
        local w = ancho_texto(self.text, self.face)
        if self.max_width then w = math.min(w, self.max_width) end
        return Geom:new{ w = w, h = math.floor(self.face.size * 1.3) }
    end
    function TW:paintTo(bb, x, y) bb:paintRect(x, y, 1, 1, self.fgcolor or 0) end
    function TW:free() end
    return TW
end

P["ui/widget/textboxwidget"] = function()
    local TB = Widget:extend{}
    function TB:init()
        if not self.face then error("TextBoxWidget sin face") end
        if not self.width then error("TextBoxWidget sin width") end
        self.line_height_px = math.floor((1 + (self.line_height or 0.3)) * self.face.size + 0.5)
        local por_linea = math.max(1, math.floor(self.width / (self.face.size * 0.52)))
        local total = math.max(1, math.ceil(ancho_texto(self.text, { size = 1 / 0.52 }) / por_linea))
        local h = total * self.line_height_px
        if self.height then h = self.height end
        self._h = h
    end
    function TB:getSize() return Geom:new{ w = self.width, h = self._h } end
    function TB:paintTo(bb, x, y) bb:paintRect(x, y, 1, 1, self.fgcolor or 0) end
    function TB:free() end
    return TB
end

P["ui/widget/imagewidget"] = function()
    local IW = Widget:extend{}
    function IW:getSize() return Geom:new{ w = self.width, h = self.height } end
    function IW:paintTo(bb, x, y) bb:paintRect(x, y, self.width, self.height, 0) end
    function IW:free() end
    return IW
end

-- Sistema de archivos virtual
local FS = { dirs = {}, files = {} }
_G.FS = FS
local function agregar_archivo(ruta, tam, mtime)
    FS.files[ruta] = { size = tam, modification = mtime }
    local dir = ruta:match("^(.*)/[^/]+$")
    while dir and dir ~= "" do
        FS.dirs[dir] = true
        dir = dir:match("^(.*)/[^/]+$")
    end
end
_G.AGREGAR_ARCHIVO = agregar_archivo
P["libs/libkoreader-lfs"] = function()
    return {
        attributes = function(ruta, clave)
            local a
            if FS.dirs[ruta] then a = { mode = "directory" }
            elseif FS.files[ruta] then a = { mode = "file", size = FS.files[ruta].size, modification = FS.files[ruta].modification } end
            if not a then return nil end
            if clave then return a[clave] end
            return a
        end,
        dir = function(ruta)
            if not FS.dirs[ruta] then error("no existe " .. ruta) end
            local hijos, vistos = {}, {}
            local pref = ruta .. "/"
            for k in pairs(FS.files) do
                if k:sub(1, #pref) == pref then
                    local n = k:sub(#pref + 1):match("^[^/]+")
                    if not vistos[n] then vistos[n] = true; hijos[#hijos + 1] = n end
                end
            end
            local i = 0
            return function() i = i + 1 return hijos[i] end, nil
        end,
    }
end

P["util"] = function()
    return {
        splitFilePathName = function(p) return p:match("^(.*/)([^/]*)$") end,
        htmlToPlainTextIfHtml = function(t) return (t:gsub("<[^>]+>", "")) end,
        arrayReverse = function() end,
    }
end
P["datastorage"] = function() return { getSettingsDir = function() return "/ajustes" end, getDataDir = function() return "/datos" end } end

-- Sidecars falsos
_G.SIDECARS = {}
P["docsettings"] = function()
    local DS = {}
    function DS:hasSidecarFile(r) return SIDECARS[r] ~= nil end
    function DS:open(r)
        local datos = SIDECARS[r] or {}
        return { readSetting = function(_, k) return datos[k] end }
    end
    return DS
end
P["document/documentregistry"] = function()
    return { hasProvider = function(_, r) return r:match("%.epub$") or r:match("%.pdf$") end }
end
_G.HISTORIAL = {}
P["readhistory"] = function()
    local RH = {}
    RH.hist = HISTORIAL
    function RH:reload() end
    function RH:getIndexByFile(f) for i, h in ipairs(HISTORIAL) do if h.file == f then return i end end end
    function RH:removeItemByPath(f) local i = self:getIndexByFile(f) if i then table.remove(HISTORIAL, i) end end
    return RH
end

-- Estadísticas falsas
P["lua-ljsqlite3/init"] = function()
    return { open = function()
        return {
            exec = function(_, sql)
                if SIN_ESTADISTICAS_NUEVAS then
                    -- como si la base fuera vieja: las consultas nuevas no devuelven nada
                    if sql:match("strftime") or sql:match("LAG%(") or sql:match("JOIN book") then return nil end
                end
                if sql:match("SELECT id, total_read_time") then
                    return { { 1 }, { 19200 }, { 160 } }
                elseif sql:match("count%(DISTINCT date") then
                    return { { 9 }, { os.time() - 20 * 86400 }, { os.time() - 3600 } }
                elseif sql:match("strftime%('%%w'") then
                    return { { "1", "4", "6" }, { 3600, 7200, 600 } }
                elseif sql:match("strftime%('%%H'") then
                    return { { "07", "22", "23" }, { 1800, 5400, 900 } }
                elseif sql:match("LAG%(") then
                    return { { 12 }, { 36000 } }
                elseif sql:match("JOIN book") then
                    return { { "Ender's Game" }, { 18000 } }
                elseif sql:match("SELECT md5, last_open") then
                    return { { "abc123" }, { os.time() } }
                elseif sql:match("SELECT sum%(duration%), count") then
                    return { { 20000 }, { 300 } }
                elseif sql:match("SELECT sum%(duration%) FROM page_stat_data WHERE") then
                    return { { 2400 } }
                elseif sql:match("GROUP BY 1") and LECTURA_DIAS then
                    return LECTURA_DIAS
                elseif sql:match("GROUP BY 1") then
                    return { { os.date("%Y-%m-%d"), os.date("%Y-%m-%d", os.time() - 86400) }, { 3600, 1800 } }
                elseif sql:match("DISTINCT") then
                    return { { os.date("%Y-%m-%d"), os.date("%Y-%m-%d", os.time() - 86400), os.date("%Y-%m-%d", os.time() - 2 * 86400) } }
                elseif sql:match("FROM book WHERE md5") then
                    return { { 7200 }, { 100 } }
                elseif sql:match("sum%(total_read_time%)") then
                    return { { 72000 }, { 1000 } }
                end
            end,
            close = function() end,
        }
    end }
end

P["luasettings"] = function()
    local LS = {}
    function LS:open()
        local d = {}
        return {
            readSetting = function(_, k) return d[k] end,
            saveSetting = function(_, k, v) d[k] = v end,
            delSetting = function(_, k) d[k] = nil end,
            flush = function() end,
        }
    end
    return LS
end

_G.EDICION = nil
P["rapidjson"] = function() return { decode = function() return EDICION end, encode = function() return "{}" end } end
local real_open = io.open
io.open = function(ruta, modo)
    if ruta == "/mnt/us/periodico/edicion.json" then
        if not EDICION then return nil end
        return { read = function() return "{}" end, close = function() end }
    end
    return real_open(ruta, modo)
end

local UIManager = {
    show = function(_, w) llamadas.ultimo = w; llamadas.dialogos = llamadas.dialogos + 1; if w and w.text then table.insert(llamadas.avisos, w.text) end end,
    close = function(_, w) if w and w.handleEvent then w:handleEvent({ handler = "onCloseWidget", args = {} }) end end,
    setDirty = function() end,
    scheduleIn = function() end,
    nextTick = function(_, f) f() end,
    forceRePaint = function() end,
}
P["ui/uimanager"] = function() return UIManager end
-- Huella falsa (no criptográfica) para probar el PIN sin la librería de KOReader.
P["ffi/sha2"] = function() return { sha256 = function(t)
    local h = 2166136261
    for i = 1, #t do h = (h * 31 + t:byte(i) * 16777619 + i) % 4294967296 end
    return string.format("%08x%08x", h, #t * 2654435761 % 4294967296)
end } end
local function dialogo_falso() return { new = function(_, o) o = o or {}; o.getFields = function() return { "", "" } end; o.onShowKeyboard = function() end; o.getInputText = function() return "" end; return o end } end
P["ui/widget/infomessage"] = dialogo_falso
P["ui/widget/buttondialog"] = dialogo_falso
P["ui/widget/textviewer"] = dialogo_falso
P["ui/widget/multiinputdialog"] = dialogo_falso
P["ui/widget/inputdialog"] = dialogo_falso
P["ui/widget/pathchooser"] = dialogo_falso
P["apps/reader/readerui"] = function() return { showReader = function(_, r) table.insert(llamadas.abiertos, r) end } end
-- Wifi de mentira: SIM_WIFI = "conectado" | "encendido" | "apagado"; las pruebas lo cambian.
SIM_WIFI = "conectado"
P["ui/network/manager"] = function() return {
    runWhenOnline = function(_, f) f() end,
    isWifiOn = function() return SIM_WIFI ~= "apagado" end,
    isConnected = function() return SIM_WIFI == "conectado" end,
    toggleWifiOff = function(_, cb) SIM_WIFI = "apagado"; if cb then cb() end end,
    toggleWifiOn = function(_, cb) SIM_WIFI = "conectado"; if cb then cb() end end,
} end
-- Menú de libro: imitaciones de los generadores de botones de KOReader.
_G.PULSADOS = {}
local function boton(nombre, cb) return { text = nombre, callback = function() table.insert(PULSADOS, nombre); if cb then cb() end end } end
P["apps/filemanager/filemanagerutil"] = function() return {
    getDefaultDir = function() return "/mnt/us" end,
    genStatusButtonsRow = function(_, cb) return { boton("Reading", cb), boton("On hold", cb), boton("Finished", cb) } end,
    genResetSettingsButton = function(_, cb) return boton("Reset", cb) end,
    genShowFolderButton = function(_, cb) return boton("Show folder", cb) end,
    genBookInformationButton = function(_, _, cb) return boton("Book information", cb) end,
    genBookCoverButton = function(_, _, cb) return boton("Book cover", cb) end,
    genBookDescriptionButton = function(_, _, cb) return boton("Book description", cb) end,
} end
P["ui/widget/booklist"] = function() return {
    hasBookBeenOpened = function(f) return SIDECARS[f] ~= nil end,
    getDocSettings = function(f) local d = SIDECARS[f] or {}; return { readSetting = function(_, k) return d[k] end } end,
} end
P["apps/filemanager/filemanager"] = function()
    local FM = { file_dialog_added_buttons = { function(_, es) return es and { boton("Ignore cover"), boton("Ignore metadata") } end,
        function() error("plugin roto") end } }
    FM.instance = {
        file_dialog_added_buttons = FM.file_dialog_added_buttons,
        collections = {
            genAddToCollectionButton = function(_, _, cb) return boton("Collections…", cb) end,
            genExportHighlightsButton = function(_, _, cb) return boton("Export highlights", cb) end,
            genBookmarkBrowserButton = function(_, _, cb) return boton("Bookmarks", cb) end,
        },
        coverbrowser = { getBookInfo = function() return { has_cover = true } end },
    }
    function FM:showDeleteFileDialog(_, cb) table.insert(PULSADOS, "borrar-dialogo"); cb() end
    return FM
end
P["ui/trapper"] = function() return { wrap = function(_, f) f() end } end
P["dispatcher"] = function() return { registerAction = function() end } end
P["socket.http"] = function() return { request = function() return nil end } end
P["ltn12"] = function() return { sink = { table = function() end }, source = { string = function() end } } end
P["socket"] = function() return { skip = function(_, ...) return ... end } end
P["socketutil"] = function() return { set_timeout = function() end, reset_timeout = function() end, LARGE_BLOCK_TIMEOUT = 1, LARGE_TOTAL_TIMEOUT = 1 } end
