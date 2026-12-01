--[[
Envío de subrayados a una base de datos de Notion.

Cada libro es una página de la base (se busca por título; si no existe se crea)
y cada subrayado es un bloque de cita, con su nota debajo si la tiene.
El token y la base los escribe Mariano en el Kindle; se guardan solo en
koreader/settings/biblioteca.lua. Los subrayados enviados se recuerdan ahí
para no mandarlos dos veces.
]]

local DataStorage = require("datastorage")
local InfoMessage = require("ui/widget/infomessage")
local LuaSettings = require("luasettings")
local UIManager = require("ui/uimanager")
local logger = require("logger")

local N = {}

local API = "https://api.notion.com/v1/"
local VERSION = "2022-06-28"

local ajustes
local function A()
    if not ajustes then
        ajustes = LuaSettings:open(DataStorage:getSettingsDir() .. "/biblioteca.lua")
    end
    return ajustes
end

function N.token() return A():readSetting("notion_token") end
function N.base() return A():readSetting("notion_base") end
function N.configurado() return (N.token() or "") ~= "" and (N.base() or "") ~= "" end

--- Acepta el id de la base o la URL completa de Notion.
function N.extraer_id(texto)
    local limpio = (texto or ""):gsub("%-", "")
    local id
    for bloque in limpio:gmatch("%x+") do
        if #bloque == 32 then id = bloque end
    end
    return id
end

function N.guardar(token, base)
    A():saveSetting("notion_token", token)
    A():saveSetting("notion_base", base)
    A():delSetting("notion_prop_titulo")
    A():flush()
end

-- Registro de enviados ------------------------------------------------------------------

local function enviados()
    local t = A():readSetting("enviados")
    if type(t) ~= "table" then
        t = {}
        A():saveSetting("enviados", t)
    end
    return t
end

local function clave_libro(libro)
    return libro.md5 or libro.ruta
end

function N.enviado(libro, sub)
    local del_libro = enviados()[clave_libro(libro)]
    return del_libro and del_libro[sub.id] == true or false
end

function N.pendientes(libro)
    local D = require("bib_datos")
    local res = {}
    for _, s in ipairs(D.subrayados(libro)) do
        if not N.enviado(libro, s) then table.insert(res, s) end
    end
    return res
end

local function marcar(libro, subs)
    local t = enviados()
    local k = clave_libro(libro)
    t[k] = t[k] or {}
    for _, s in ipairs(subs) do t[k][s.id] = true end
    A():saveSetting("enviados", t)
    A():flush()
end

-- HTTP --------------------------------------------------------------------------------------

local function peticion(metodo, ruta, cuerpo)
    local http = require("socket.http")
    local ltn12 = require("ltn12")
    local rapidjson = require("rapidjson")
    local socket = require("socket")
    local socketutil = require("socketutil")

    local datos = cuerpo and rapidjson.encode(cuerpo) or nil
    local respuesta = {}
    local req = {
        url = API .. ruta,
        method = metodo,
        sink = ltn12.sink.table(respuesta),
        headers = {
            ["Authorization"] = "Bearer " .. (N.token() or ""),
            ["Notion-Version"] = VERSION,
            ["Content-Type"] = "application/json",
        },
    }
    if datos then
        req.source = ltn12.source.string(datos)
        req.headers["Content-Length"] = #datos
    end
    socketutil:set_timeout(socketutil.LARGE_BLOCK_TIMEOUT, socketutil.LARGE_TOTAL_TIMEOUT)
    local codigo, _, estado = socket.skip(1, http.request(req))
    socketutil:reset_timeout()
    local texto = table.concat(respuesta)
    local ok_json, json = pcall(rapidjson.decode, texto)
    if codigo ~= 200 then
        local detalle = ok_json and type(json) == "table" and json.message or estado or tostring(codigo)
        logger.warn("Biblioteca/Notion:", metodo, ruta, codigo, detalle)
        if codigo == 401 then return nil, "Notion rechazó el token. Revisa la configuración." end
        if codigo == 404 then
            return nil, "No se encontró la base. Compártela con la integración de Notion."
        end
        return nil, "Notion respondió: " .. tostring(detalle or "sin conexión")
    end
    if not ok_json then return nil, "Respuesta de Notion ilegible." end
    return json
end

local function propiedad_titulo()
    local guardada = A():readSetting("notion_prop_titulo")
    if guardada then return guardada end
    local base, err = peticion("GET", "databases/" .. N.base())
    if not base then return nil, err end
    for nombre, prop in pairs(base.properties or {}) do
        if type(prop) == "table" and prop.type == "title" then
            A():saveSetting("notion_prop_titulo", nombre)
            A():flush()
            return nombre
        end
    end
    return nil, "La base de Notion no tiene columna de título."
end

local function recortar(t, max)
    t = t or ""
    if #t <= max then return t end
    -- corta sin partir un carácter UTF-8
    local corte = max
    while corte > 0 and t:byte(corte + 1) and t:byte(corte + 1) >= 0x80 and t:byte(corte + 1) < 0xC0 do
        corte = corte - 1
    end
    return t:sub(1, corte) .. "…"
end

local function texto_rico(t)
    return { { type = "text", text = { content = recortar(t, 1900) } } }
end

local function bloques(libro, subs, con_cabecera)
    local res = {}
    if con_cabecera then
        local linea = (libro.autor or "") .. (libro.genero and (" · " .. libro.genero) or "")
        if linea ~= "" then
            table.insert(res, { object = "block", type = "paragraph", paragraph = { rich_text = texto_rico(linea) } })
        end
    end
    for _, s in ipairs(subs) do
        table.insert(res, { object = "block", type = "quote", quote = { rich_text = texto_rico(s.texto) } })
        local extra = {}
        if s.nota and s.nota ~= "" then table.insert(extra, "Nota: " .. s.nota) end
        if s.capitulo and s.capitulo ~= "" then table.insert(extra, s.capitulo) end
        if s.pagina then table.insert(extra, "pág. " .. tostring(s.pagina)) end
        if #extra > 0 then
            table.insert(res, { object = "block", type = "paragraph",
                paragraph = { rich_text = texto_rico(table.concat(extra, " · ")) } })
        end
    end
    return res
end

local function en_trozos(lista, n)
    local trozos, actual = {}, {}
    for _, x in ipairs(lista) do
        table.insert(actual, x)
        if #actual == n then table.insert(trozos, actual); actual = {} end
    end
    if #actual > 0 then table.insert(trozos, actual) end
    return trozos
end

--- Envía subrayados de un libro. Devuelve true o nil, mensaje.
function N.enviar(libro, subs)
    if not N.configurado() then return nil, "Falta configurar Notion." end
    if #subs == 0 then return true end
    local prop, err = propiedad_titulo()
    if not prop then return nil, err end
    local consulta, err2 = peticion("POST", "databases/" .. N.base() .. "/query", {
        page_size = 1,
        filter = { property = prop, title = { equals = libro.titulo } },
    })
    if not consulta then return nil, err2 end
    local pagina_id = consulta.results and consulta.results[1] and consulta.results[1].id
    local todos = bloques(libro, subs, pagina_id == nil)
    local trozos = en_trozos(todos, 90)
    if not pagina_id then
        local creada, err3 = peticion("POST", "pages", {
            parent = { database_id = N.base() },
            properties = { [prop] = { title = texto_rico(libro.titulo) } },
            children = trozos[1],
        })
        if not creada then return nil, err3 end
        pagina_id = creada.id
        table.remove(trozos, 1)
    end
    for _, trozo in ipairs(trozos) do
        local ok, err4 = peticion("PATCH", "blocks/" .. pagina_id .. "/children", { children = trozo })
        if not ok then return nil, err4 end
    end
    marcar(libro, subs)
    return true
end

-- Con avisos en pantalla ------------------------------------------------------------------

local function con_red(accion)
    local NetworkMgr = require("ui/network/manager")
    NetworkMgr:runWhenOnline(accion)
end

local function ejecutar_con_aviso(texto, trabajo, al_terminar)
    local aviso = InfoMessage:new{ text = texto }
    UIManager:show(aviso)
    UIManager:forceRePaint()
    local ok, resultado = pcall(trabajo)
    UIManager:close(aviso)
    if not ok then
        logger.err("Biblioteca/Notion:", resultado)
        resultado = "Error inesperado: " .. tostring(resultado)
    end
    UIManager:show(InfoMessage:new{ text = resultado, timeout = 4 })
    if al_terminar then al_terminar() end
end

function N.enviar_con_avisos(P, libro, subs, al_terminar)
    if not N.configurado() then
        N.configurar(function() N.enviar_con_avisos(P, libro, subs, al_terminar) end)
        return
    end
    con_red(function()
        ejecutar_con_aviso("Enviando a Notion…", function()
            local ok, err = N.enviar(libro, subs)
            if ok then
                return #subs == 1 and "Subrayado enviado a Notion." or (#subs .. " subrayados enviados a Notion.")
            end
            return err
        end, al_terminar)
    end)
end

function N.enviar_todo_con_avisos(P, lista, al_terminar)
    con_red(function()
        ejecutar_con_aviso("Enviando a Notion…", function()
            local total, fallos = 0, {}
            for _, x in ipairs(lista) do
                local pend = N.pendientes(x.libro)
                if #pend > 0 then
                    local ok, err = N.enviar(x.libro, pend)
                    if ok then total = total + #pend else table.insert(fallos, x.libro.titulo .. ": " .. err) end
                end
            end
            local msg = total .. " subrayados enviados a Notion."
            if #fallos > 0 then msg = msg .. "\n\nNo se pudo:\n" .. table.concat(fallos, "\n") end
            return msg
        end, al_terminar)
    end)
end

-- Configuración -------------------------------------------------------------------------

function N.configurar(al_guardar)
    local MultiInputDialog = require("ui/widget/multiinputdialog")
    local dialogo
    dialogo = MultiInputDialog:new{
        title = "Conectar con Notion",
        fields = {
            { description = "Token de la integración (empieza por ntn_ o secret_)",
              text = N.token() or "", hint = "ntn_…", text_type = "password" },
            { description = "Base de datos: pega su enlace o su id",
              text = N.base() or "", hint = "https://www.notion.so/…" },
        },
        buttons = { {
            { text = "Cancelar", id = "close", callback = function() UIManager:close(dialogo) end },
            { text = "Guardar", is_enter_default = true, callback = function()
                local campos = dialogo:getFields()
                local token = (campos[1] or ""):gsub("%s", "")
                local base = N.extraer_id(campos[2])
                if token == "" or not base then
                    UIManager:show(InfoMessage:new{ text = "Falta el token o la base no es válida.", timeout = 3 })
                    return
                end
                N.guardar(token, base)
                UIManager:close(dialogo)
                UIManager:show(InfoMessage:new{ text = "Notion conectado.", timeout = 2 })
                if al_guardar then al_guardar() end
            end },
        } },
    }
    UIManager:show(dialogo)
    dialogo:onShowKeyboard()
end

function N.olvidar_conexion()
    A():delSetting("notion_token")
    A():delSetting("notion_base")
    A():delSetting("notion_prop_titulo")
    A():flush()
end

return N
