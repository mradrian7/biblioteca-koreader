--[[
Frases del día. Lista corta de citas con su autor y obra.
Se pueden añadir frases propias en /mnt/us/frases.txt, una por línea:
    La frase — Autor
Las líneas que empiezan con # se ignoran. Con 10 frases propias o más,
la lista de abajo deja de usarse. El orden es al azar: una frase fija por
día y, al tocarla, otra al azar sin repetir hasta pasar por todas.
]]

local F = {}

F.LISTA = {
    { "El que lee mucho y anda mucho, ve mucho y sabe mucho.", "Miguel de Cervantes, Don Quijote" },
    { "La pluma es lengua del alma.", "Miguel de Cervantes, Don Quijote" },
    { "La libertad, Sancho, es uno de los más preciosos dones que a los hombres dieron los cielos.", "Miguel de Cervantes, Don Quijote" },
    { "Caminante, no hay camino, se hace camino al andar.", "Antonio Machado" },
    { "Toda la vida es sueño, y los sueños, sueños son.", "Calderón de la Barca, La vida es sueño" },
    { "Yo, que me figuraba el Paraíso bajo la especie de una biblioteca.", "Jorge Luis Borges, Poema de los dones" },
    { "Leer es soñar de la mano de otro.", "Fernando Pessoa, Libro del desasosiego" },
    { "Lo esencial es invisible a los ojos.", "Antoine de Saint-Exupéry, El principito" },
    { "Es tan corto el amor, y es tan largo el olvido.", "Pablo Neruda, Poema 20" },
    { "Yo soy yo y mi circunstancia.", "José Ortega y Gasset, Meditaciones del Quijote" },
    { "No es que tengamos poco tiempo, sino que perdemos mucho.", "Séneca, De la brevedad de la vida" },
    { "Nada humano me es ajeno.", "Terencio" },
    { "El corazón tiene razones que la razón no conoce.", "Blaise Pascal, Pensamientos" },
    { "Pienso, luego existo.", "René Descartes, Discurso del método" },
    { "Ningún hombre es una isla.", "John Donne" },
    { "Somos de la misma materia de la que están hechos los sueños.", "William Shakespeare, La tempestad" },
    { "Ser o no ser, esa es la cuestión.", "William Shakespeare, Hamlet" },
    { "Todas las familias felices se parecen; cada familia infeliz lo es a su manera.", "León Tolstói, Anna Karénina" },
    { "Hay que imaginarse a Sísifo dichoso.", "Albert Camus, El mito de Sísifo" },
    { "La palabra es mitad de quien la pronuncia, mitad de quien la escucha.", "Michel de Montaigne, Ensayos" },
    { "Lo que no me mata me hace más fuerte.", "Friedrich Nietzsche, Crepúsculo de los ídolos" },
    { "Ama y haz lo que quieras.", "San Agustín" },
    { "No todos los que vagan están perdidos.", "J. R. R. Tolkien, El Señor de los Anillos" },
    { "Un lector vive mil vidas antes de morir.", "George R. R. Martin, Danza de dragones" },
    { "Conócete a ti mismo.", "Inscripción del templo de Apolo en Delfos" },
    { "Nadie se baña dos veces en el mismo río.", "Atribuida a Heráclito" },
    { "Solo sé que no sé nada.", "Atribuida a Sócrates" },
}

F.ARCHIVO = "/mnt/us/frases.txt"
F.MINIMO_PROPIAS = 10

--- Frases propias del archivo del Kindle, si existe.
local function propias()
    local res = {}
    local f = io.open(F.ARCHIVO, "r")
    if not f then return res end
    for linea in f:lines() do
        linea = linea:gsub("\r", ""):gsub("^%s+", ""):gsub("%s+$", "")
        if linea ~= "" and not linea:match("^#") then
            local texto, autor = linea, nil
            for _, sep in ipairs({ " — ", " – ", " - " }) do
                local a, b = linea:find(sep, 1, true)
                if a then
                    texto, autor = linea:sub(1, a - 1), linea:sub(b + 1)
                    break
                end
            end
            table.insert(res, { texto, autor })
        end
    end
    f:close()
    return res
end

--- Frase del día: { texto, autor }. `salto` avanza a la siguiente (al tocar).
function F.del_dia(salto)
    -- Con 10 frases propias o más, se usan solo esas; si no, se suman a la lista.
    local todas = {}
    local mias = propias()
    for _, p in ipairs(mias) do table.insert(todas, p) end
    if #mias < F.MINIMO_PROPIAS then
        for _, p in ipairs(F.LISTA) do table.insert(todas, p) end
    end
    local dia = tonumber(os.date("%j")) + 366 * tonumber(os.date("%Y"))
    local orden = F.barajar(#todas, dia)
    local i = orden[((salto or 0) % #todas) + 1]
    return { texto = todas[i][1], autor = todas[i][2] }
end

--- Orden al azar de 1..n, distinto cada día pero fijo durante el día (así la frase
--- no cambia cada vez que se redibuja el inicio y al tocar no se repite ninguna
--- hasta pasar por todas). Generador propio para no tocar math.randomseed.
function F.barajar(n, semilla)
    -- Park-Miller: los productos caben de sobra en un double (< 2^53).
    local estado = (semilla * 48271) % 2147483647
    if estado == 0 then estado = 1 end
    local function azar(m)
        estado = (estado * 48271) % 2147483647
        return math.floor(estado / 2147483647 * m) + 1
    end
    for _ = 1, 3 do azar(2) end
    local orden = {}
    for k = 1, n do orden[k] = k end
    for k = n, 2, -1 do
        local j = azar(k)
        orden[k], orden[j] = orden[j], orden[k]
    end
    return orden
end

return F
