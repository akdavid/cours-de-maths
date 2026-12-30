-- Après le rendu (post-render dans _quarto.yml) : écrit _site/app/donnees.json, le contenu que l'app
-- iPhone télécharge (ios/CoursDeMaths/Logique/AdresseSite.swift). Aucun fichier à tenir à la main :
--   * séances, liens des fiches et des PDF, blocs, pauses et épreuves viennent des Markdown, comme le
--     tableau de bord du site (outils/calendrier.lua : progression.md et le journal du README) ;
--   * l'avancement réel, les consignes et les notes viennent de suivi.json (page admin) ;
--   * les notions et les questions d'automatismes, propres à l'app, viennent de l'instantané embarqué
--     ios/CoursDeMaths/Resources/donnees.json (clés « notions » et « automatismes »), seul endroit où
--     elles sont écrites. Ses autres clés ne servent qu'au premier lancement hors connexion.
-- Quand l'académie publiera la date de l'évaluation ponctuelle, il suffira de l'écrire dans le titre
-- en gras du README (« L'évaluation ponctuelle de maths, mardi 25 mai 2027, … ») : la date passe
-- alors en « confirmée » dans l'app. Tant qu'elle n'y est pas, l'app la traite comme une estimation.
-- En cas de problème (calendrier ou questions illisibles), le fichier n'est pas écrit : l'app garde
-- son contenu plutôt que de recevoir un contenu vide.
local racine = os.getenv("QUARTO_PROJECT_DIR") or "."
local sortie_dir = os.getenv("QUARTO_PROJECT_OUTPUT_DIR") or pandoc.path.join({ racine, "_site" })
local cal = dofile(pandoc.path.join({ racine, "outils", "calendrier.lua" }))
local INSTANTANE = pandoc.path.join({ racine, "ios", "CoursDeMaths", "Resources", "donnees.json" })
local NULL = pandoc.json.null

local function avertir(m) io.stderr:write("WARNING [app/donnees.json] " .. m .. "\n") end

local function lire(chemin)
  local f = io.open(chemin, "r")
  if not f then return nil end
  local t = f:read("a")
  f:close()
  return t
end

----------------------------------------------------------------------------
-- JSON lisible, clés dans un ordre fixe (pandoc.json.encode écrit {} pour une liste vide).
----------------------------------------------------------------------------
local OBJET = {}
local function objet(paires) return setmetatable(paires, OBJET) end

local function chaine(s)
  return '"' .. s:gsub('[%c"\\]', function(c)
    local echap = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }
    return echap[c] or string.format("\\u%04x", c:byte())
  end) .. '"'
end

local function encoder(v, marge)
  marge = marge or ""
  local dedans = marge .. "  "
  if v == nil or v == NULL then return "null" end
  local t = type(v)
  if t == "boolean" then return tostring(v) end
  if t == "number" then
    if v == math.floor(v) and math.abs(v) < 2 ^ 53 then return string.format("%d", v) end
    return tostring(v)
  end
  if t == "string" then return chaine(v) end
  if t ~= "table" then return "null" end
  local morceaux = {}
  if getmetatable(v) == OBJET then
    for _, p in ipairs(v) do table.insert(morceaux, dedans .. chaine(p[1]) .. ": " .. encoder(p[2], dedans)) end
  elseif next(v) == nil then
    return "[]"
  elseif v[1] ~= nil then
    for _, x in ipairs(v) do table.insert(morceaux, dedans .. encoder(x, dedans)) end
    return "[\n" .. table.concat(morceaux, ",\n") .. "\n" .. marge .. "]"
  else
    -- Objet lu dans l'instantané (notions, questions) : clés triées, comme l'encodeur de l'app.
    local cles = {}
    for k in pairs(v) do table.insert(cles, k) end
    table.sort(cles)
    for _, k in ipairs(cles) do table.insert(morceaux, dedans .. chaine(k) .. ": " .. encoder(v[k], dedans)) end
  end
  return "{\n" .. table.concat(morceaux, ",\n") .. "\n" .. marge .. "}"
end

----------------------------------------------------------------------------
-- Textes
----------------------------------------------------------------------------
local MAJUSCULES = { ["é"] = "É", ["è"] = "È", ["ê"] = "Ê", ["à"] = "À", ["â"] = "Â", ["î"] = "Î", ["ô"] = "Ô" }
local function majuscule(s)
  local premier = s:match("^[%z\1-\127\194-\244][\128-\191]*") or ""
  return (MAJUSCULES[premier] or premier:upper()) .. s:sub(#premier + 1)
end

local function nettoyer(s) return (s:gsub("\u{A0}", " "):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")) end

-- « lundi 21 juin 2027, de 8 h à 10 h » → "2027-06-21"
local function date_precise(s)
  local jour, mois, an = s:match("(%d+)%S*%s+(%S+)%s+(%d%d%d%d)")
  mois = mois and cal.mois_de(mois)
  if not mois then return nil end
  return cal.iso(tonumber(an), mois, tonumber(jour))
end

-- Une épreuve du README → { id, titre, date, date_confirmee, detail } pour l'app.
local function epreuve(e)
  local titre = nettoyer(e.titre)
  local nom, quand = titre:match("^(.-),%s*(.+)$")
  nom = majuscule((nom or titre):gsub("^L'", ""):gsub("^L’", ""))
  quand = quand or ""
  local bas = titre:lower()
  local id = bas:find("ponctuelle", 1, true) and "ponctuelle" or bas:find("anticip", 1, true) and "anticipee"
    or (nom:lower():gsub("[^%w]+", "-"))
  local date, detail
  if e.datee then
    date = date_precise(quand)
    detail = majuscule(quand)
    if (e.suite or ""):lower():find("sans calculatrice", 1, true) then detail = detail .. ", sans calculatrice" end
    detail = detail .. "."
  else
    -- « fin mai 2027 » : date estimée d'après l'an passé (« en 2026, c'était le 26 mai »), jamais confirmée.
    local mois, an = cal.mois_de(quand), tonumber(quand:match("%d%d%d%d"))
    local reste = nettoyer(e.reste or "")
    local an_passe, le = reste:match("[Ee]n (%d%d%d%d)[^%.;]-le (%d+%S*%s+[^%s%.;,]+)")
    local jour = le and cal.mois_de(le) == mois and tonumber(le:match("%d+"))
    if not jour then
      avertir("README.md : pas de date de l'an passé pour « " .. titre .. " » ; date estimée au 15.")
      jour = 15
    end
    if mois and an then date = cal.iso(an, mois, jour) end
    detail = majuscule(quand) .. ", date à confirmer" .. (le and (" (le " .. le .. " en " .. an_passe .. ")") or "") .. "."
  end
  if not date then
    avertir("README.md : date illisible pour « " .. titre .. " » ; épreuve ignorée par l'app.")
    return nil
  end
  return objet({ { "id", id }, { "titre", nom }, { "date", date }, { "date_confirmee", e.datee == true },
    { "detail", detail } })
end

----------------------------------------------------------------------------
-- Contenu
----------------------------------------------------------------------------
local CHEMIN_OK = "^[%w%._/%-]+$"
local function chemin(p, quoi)
  if not p then return NULL end
  if not p:match(CHEMIN_OK) or p:find("..", 1, true) then
    avertir(quoi .. " : chemin « " .. p .. " » refusé par l'app (lettres sans accent, chiffres, . _ / - seulement).")
  end
  return p
end

local d = cal.charger(racine)

local brut = lire(INSTANTANE)
local instantane = brut and pandoc.json.decode(brut, false)
if type(instantane) ~= "table" or type(instantane.automatismes) ~= "table" or #instantane.automatismes == 0
    or type(instantane.notions) ~= "table" then
  avertir(INSTANTANE .. " : notions ou questions illisibles. app/donnees.json n'est pas écrit.")
  return
end

local epreuves = {}
for _, e in ipairs(d.epreuves) do
  local x = epreuve(e)
  if x then table.insert(epreuves, x) end
end

local blocs = {}
for _, b in ipairs(d.blocs) do
  local nb = b.nb
  if not nb then
    nb = 0
    for _, s in ipairs(d.seances) do if s.bloc == b.lettre then nb = nb + 1 end end
  end
  table.insert(blocs, objet({ { "id", b.lettre }, { "titre", b.nom }, { "nb_seances", nb } }))
end

local seances, numeros = {}, {}
for _, s in ipairs(d.seances) do
  local numero = tonumber(s.num)
  if not (numero and s.debut) then
    avertir("séance « " .. tostring(s.num) .. " » sans numéro ou sans date : ignorée par l'app.")
  else
    numeros[numero] = true
    local principal = s.liens[1]
    local documents = {}
    for i = 2, #s.liens do
      local l = s.liens[i]
      table.insert(documents, objet({ { "titre", majuscule(l.texte) },
        { "page", chemin(l.href, "séance " .. s.num) }, { "pdf", chemin(l.pdf, "séance " .. s.num) } }))
    end
    table.insert(seances, objet({
      { "numero", numero }, { "titre", s.titre },
      { "bloc", (s.bloc ~= "" and s.bloc ~= "0") and s.bloc or NULL },
      { "semaine", s.debut },
      -- Avancement réel (suivi.json) : « faite », « moitie » ou null. Ignoré par les builds 1 et 2.
      { "etat", (s.etat == "faite" or s.etat == "moitie") and s.etat or NULL },
      { "reste", s.reste or NULL },
      { "page", chemin(principal and principal.href, "séance " .. s.num) },
      { "pdf", chemin(principal and principal.pdf, "séance " .. s.num) },
      { "documents", documents },
    }))
  end
end

-- Une ligne par semaine : « 21 et 28 déc. » donne deux semaines de pause.
local marges = {}
for _, p in ipairs(d.pauses) do
  local titre = p.marge and ("Marge : " .. p.titre:gsub("^%u", string.lower)) or p.titre
  for k = 0, (p.semaines or 1) - 1 do
    table.insert(marges, objet({ { "semaine", cal.plus_jours(p.debut, 7 * k) }, { "titre", titre } }))
  end
end

for _, n in ipairs(instantane.notions) do
  if type(n) == "table" and not numeros[n.seance] then
    avertir("notion « " .. tostring(n.id) .. " » : séance " .. tostring(n.seance) .. " absente du calendrier.")
  end
end

if #seances == 0 or #blocs == 0 then
  avertir("progression.md ou README.md illisible (aucune séance ou aucun bloc). app/donnees.json n'est pas écrit.")
  return
end

-- Jamais plus ancien que l'instantané : sinon l'app ignorerait le fichier du site.
local aujourdhui = os.date("!%Y-%m-%d")
local mis_a_jour = aujourdhui
if type(instantane.mis_a_jour) == "string" and instantane.mis_a_jour > mis_a_jour then mis_a_jour = instantane.mis_a_jour end

-- Ce que le prof a noté sur la page admin (suivi.json), pour les prochaines versions de l'app.
-- Les builds 1 et 2 ne lisent pas ces clés et les ignorent.
local function lignes_suivi(liste, avec)
  local res = {}
  for _, x in ipairs(liste) do
    if type(x) == "table" and type(x.texte) == "string" and x.texte:match("%S") then table.insert(res, objet(avec(x))) end
  end
  return res
end
local suivi = objet({
  { "prochaine", type(d.suivi.prochaine.quand) == "string" and d.suivi.prochaine.quand:match("%S") and d.suivi.prochaine.quand or NULL },
  { "a_faire", lignes_suivi(d.suivi.a_faire, function(x)
      local page = type(x.page) == "string" and x.page:match("^[%w%-_/]+%.html$") and x.page or nil
      return { { "texte", x.texte }, { "page", page or NULL } }
    end) },
  { "notes", lignes_suivi(d.suivi.notes, function(x) return { { "texte", x.texte } } end) },
  { "demandes", lignes_suivi(d.suivi.demandes, function(x) return { { "texte", x.texte }, { "fait", x.fait == true } } end) },
})

local contenu = objet({
  { "version", 1 },
  { "mis_a_jour", mis_a_jour },
  { "epreuves", epreuves },
  { "blocs", blocs },
  { "seances", seances },
  { "suivi", suivi },
  { "marges", marges },
  { "notions", instantane.notions },
  { "automatismes", instantane.automatismes },
})

local dossier = pandoc.path.join({ sortie_dir, "app" })
pandoc.system.make_directory(dossier, true)
local f = io.open(pandoc.path.join({ dossier, "donnees.json" }), "w")
f:write(encoder(contenu), "\n")
f:close()

-- Pour information : l'instantané embarqué a-t-il les mêmes fiches et épreuves que le site ?
local function signature(liste_seances, liste_epreuves)
  local t = {}
  for _, s in ipairs(liste_seances) do
    local function v(x) return encoder(x) end
    local get = getmetatable(s) == OBJET and function(k) for _, p in ipairs(s) do if p[1] == k then return p[2] end end end
      or function(k) return s[k] end
    table.insert(t, v(get("numero")) .. ":" .. v(get("page")) .. ":" .. v(get("pdf")))
  end
  for _, e in ipairs(liste_epreuves) do
    local get = getmetatable(e) == OBJET and function(k) for _, p in ipairs(e) do if p[1] == k then return p[2] end end end
      or function(k) return e[k] end
    table.insert(t, encoder(get("id")) .. ":" .. encoder(get("date")) .. ":" .. encoder(get("date_confirmee")))
  end
  return table.concat(t, " ")
end
if type(instantane.seances) == "table" and type(instantane.epreuves) == "table"
    and signature(instantane.seances, instantane.epreuves) ~= signature(seances, epreuves) then
  io.stderr:write("NOTE [app/donnees.json] L'instantané embarqué dans l'app n'a plus les mêmes fiches ou épreuves " ..
    "que le site (normal après une nouvelle séance) : l'app installée se met à jour toute seule depuis le site.\n")
end
