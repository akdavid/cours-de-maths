-- Données du tableau de bord du site et du contenu de l'app iPhone (outils/donnees-appli.lua),
-- lues dans les Markdown qui restent les seules sources :
--   progression.md : les blocs et le calendrier semaine par semaine ;
--   README.md      : le journal des séances (liens, PDF) et les deux épreuves de la section
--                    « Les objectifs » ;
--   suivi.json     : l'avancement réel (séance faite ou à moitié), les consignes et les notes,
--                    écrits par la page admin (admin.qmd). Seule source de ce qui est « fait » ;
--   ressources.md  : le lien d'entraînement proposé pendant les pauses.
-- Aucun fichier de données en double. Conventions lues (à garder, sinon le tableau de bord
-- se vide et `quarto render` affiche un avertissement) :
--   progression.md : titres « ## Bloc A – Calcul (2 séances) » ; tableau dont la 1re colonne
--                    s'appelle « Semaine du », avec des dates comme « 30 nov. », « 1er févr. »,
--                    « 4 janvier » ou « 21 et 28 déc. » (deux semaines) ; contenu « A1 – Titre ».
--   README.md      : tableau dont la 1re colonne s'appelle « N° ». Colonne Date : la semaine prévue,
--                    « semaine du 30/11 » (ou une date exacte pour une séance hors calendrier).
local M = {}

-- Année de la rentrée : de août à décembre → RENTREE, de janvier à juillet → RENTREE + 1.
-- À passer à 2027 pour l'année de terminale.
M.RENTREE = 2026

local MOIS = {
  { "janv", 1 }, { "févr", 2 }, { "fevr", 2 }, { "mars", 3 }, { "avr", 4 }, { "mai", 5 },
  { "juin", 6 }, { "juil", 7 }, { "août", 8 }, { "aout", 8 }, { "sept", 9 }, { "oct", 10 },
  { "nov", 11 }, { "déc", 12 }, { "dec", 12 },
}
local NOMS_MOIS = { "janvier", "février", "mars", "avril", "mai", "juin", "juillet",
  "août", "septembre", "octobre", "novembre", "décembre" }

local function lire(chemin)
  local f = io.open(chemin, "r")
  if not f then return nil end
  local t = f:read("a")
  f:close()
  return t
end

local function existe(chemin)
  local f = io.open(chemin, "rb")
  if f then f:close() return true end
  return false
end

local function texte(x)
  return pandoc.utils.stringify(x.contents or x)
end

local function avertir(message)
  if quarto and quarto.log and quarto.log.warning then
    quarto.log.warning("[tableau de bord] " .. message)
  else
    io.stderr:write("WARNING [tableau de bord] " .. message .. "\n")
  end
end
M.avertir = avertir

-- Numéro du mois cité dans un texte (« nov. », « novembre », « Déc »), ou nil.
function M.mois_de(s)
  local bas = s:lower()
  for _, m in ipairs(MOIS) do
    if bas:find(m[1], 1, true) then return m[2] end
  end
  return nil
end

local function iso(an, mois, jour)
  return string.format("%04d-%02d-%02d", an, mois, jour)
end
M.iso = iso

local function annee(mois)
  return mois >= 8 and M.RENTREE or M.RENTREE + 1
end

-- « 30 nov. » → "2026-11-30", 1 semaine ; « 21 et 28 déc. » → "2026-12-21", 2 semaines ;
-- « fin mai » → nil (pas de date précise : c'est une estimation).
function M.date_semaine(s)
  local jour = tonumber(s:match("(%d+)"))
  local mois = M.mois_de(s)
  if not (jour and mois) then return nil end
  local semaines = 0
  for _ in s:gmatch("%d+") do semaines = semaines + 1 end
  return iso(annee(mois), mois, jour), math.max(1, semaines)
end

-- Date exacte du journal : « 29/11/2026 » → "2026-11-29" ; « semaine du 30/11 » → nil.
function M.date_exacte(s)
  if s:lower():find("semaine", 1, true) then return nil end
  local j, m, a = s:match("(%d%d?)/(%d%d?)/(%d%d%d%d)")
  if not j then return nil end
  return iso(tonumber(a), tonumber(m), tonumber(j))
end

-- « semaine du 30/11 » → "2026-11-30" (début de semaine annoncé dans le journal).
local function date_journal(s)
  local exacte = M.date_exacte(s)
  if exacte then return exacte end
  local j, m = s:match("(%d%d?)/(%d%d?)")
  if not j then return nil end
  return iso(annee(tonumber(m)), tonumber(m), tonumber(j))
end

-- "2026-11-30" + 6 jours → "2026-12-06"
function M.plus_jours(d, n)
  local a, m, j = d:match("(%d+)-(%d+)-(%d+)")
  local t = os.time({ year = tonumber(a), month = tonumber(m), day = tonumber(j) + n, hour = 12 })
  return os.date("%Y-%m-%d", t)
end

-- "2026-11-30" → "30 novembre" ; "2027-02-01" → "1er février"
function M.date_lisible(d)
  local _, m, j = d:match("(%d+)-(%d+)-(%d+)")
  local jour = tonumber(j) == 1 and "1er" or tostring(tonumber(j))
  return jour .. "\u{A0}" .. NOMS_MOIS[tonumber(m)]
end

local function lignes(tableau)
  local res = {}
  for _, corps in ipairs(tableau.bodies) do
    for _, ligne in ipairs(corps.body) do
      local cellules = {}
      for _, c in ipairs(ligne.cells) do table.insert(cellules, c) end
      table.insert(res, cellules)
    end
  end
  return res
end

function M.entete(tableau)
  local ligne = tableau.head.rows[1]
  return ligne and ligne.cells[1] and texte(ligne.cells[1]) or ""
end

local function liens(cellule)
  local res = {}
  pandoc.walk_block(pandoc.Div(cellule.contents), {
    Link = function(l) table.insert(res, { texte = pandoc.utils.stringify(l.content), href = l.target }) end,
  })
  return res
end

-- Type d'une ligne du calendrier : "seance", "epreuve" ou "pause" (pause de Noël, semaine de marge).
function M.type_ligne(num, contenu_cellule)
  if num:match("^%d%d$") then return "seance" end
  local gras = false
  pandoc.walk_block(pandoc.Div(contenu_cellule.contents), { Strong = function() gras = true end })
  local t = texte(contenu_cellule)
  if gras or t:match("[ÉE]preuve") or t:match("[ÉE]valuation") then return "epreuve" end
  return "pause"
end

-- Les deux épreuves, d'après les paragraphes en gras de la section « Les objectifs » du README.
-- Une épreuve sans date du type « 21 juin 2027 » est « à confirmer ».
function M.a_une_date(s)
  s = s:gsub("\u{A0}", " ")   -- espaces insécables posées par le filtre du site
  return s:match("%d+%S* %S+ %d%d%d%d") ~= nil
end

-- suivi.json, avec toutes ses clés même si le fichier manque ou est illisible.
function M.suivi(racine)
  local brut = lire(pandoc.path.join({ racine, "suivi.json" }))
  local ok, t = pcall(function() return brut and pandoc.json.decode(brut, false) end)
  if not ok or type(t) ~= "table" then
    avertir("suivi.json absent ou illisible : aucune séance ne sera comptée comme faite.")
    t = {}
  end
  for _, cle in ipairs({ "seances", "a_faire", "notes", "demandes", "prochaine" }) do
    if type(t[cle]) ~= "table" then t[cle] = {} end
  end
  return t
end

local cache = nil
function M.charger(racine)
  if cache then return cache end
  local donnees = { seances = {}, blocs = {}, pauses = {}, epreuves = {}, entrainement = nil }
  local index = {}

  -- 1. progression.md : blocs et calendrier.
  local progression = pandoc.read(lire(pandoc.path.join({ racine, "progression.md" })) or "", "markdown")
  local calendrier_vu = false
  for _, b in ipairs(progression.blocks) do
    if b.t == "Header" and b.level == 2 then
      local t = pandoc.utils.stringify(b.content)
      local lettre, nom = t:match("^Bloc (%u)%s+[^%w%s]+%s+(.-)%s*%(")
      if lettre then
        table.insert(donnees.blocs, { lettre = lettre, nom = nom, nb = tonumber(t:match("%((%d+)%s+séances?%)")) })
      end
    elseif b.t == "Table" and M.entete(b) == "Semaine du" then
      calendrier_vu = true
      for _, c in ipairs(lignes(b)) do
        local quand, num = texte(c[1]), texte(c[2])
        local contenu = texte(c[3])
        local debut, semaines = M.date_semaine(quand)
        local fin = debut and M.plus_jours(debut, 7 * semaines - 1)
        local genre = M.type_ligne(num, c[3])
        if genre == "seance" then
          local code, titre = contenu:match("^(%u%d+)%s+[^%w%s]+%s+(.+)$")
          local s = {
            num = num, code = code or "", bloc = code and code:sub(1, 1) or "",
            titre = titre or contenu, debut = debut, fin = fin,
            quand = debut and ("semaine du " .. M.date_lisible(debut)) or quand, liens = {},
          }
          table.insert(donnees.seances, s)
          index[num] = s
        elseif genre == "pause" and debut then
          table.insert(donnees.pauses, { titre = contenu, debut = debut, fin = fin, semaines = semaines,
            marge = num:lower() == "marge" })
        end
      end
    end
  end
  if not calendrier_vu or #donnees.seances == 0 then
    avertir("progression.md : aucun tableau « Semaine du » avec des séances « 02 », « 03 »… L'accueil n'aura ni calendrier ni jauge.")
  end
  if #donnees.blocs == 0 then
    avertir("progression.md : aucun titre « ## Bloc A – Nom (n séances) ». Le parcours A → E sera vide.")
  end

  -- 2. README.md : journal des séances et épreuves.
  local readme = pandoc.read(lire(pandoc.path.join({ racine, "README.md" })) or "", "markdown")
  local journal_vu, section = false, ""
  for _, b in ipairs(readme.blocks) do
    if b.t == "Header" and b.level == 2 then
      section = pandoc.utils.stringify(b.content)
    elseif b.t == "Para" and section:match("^Les objectifs") and b.content[1] and b.content[1].t == "Strong" then
      local titre = pandoc.utils.stringify(b.content[1]):gsub("%.$", "")
      local reste = pandoc.utils.stringify(pandoc.Inlines({ table.unpack(b.content, 2) }))
      local phrase_date
      for phrase in (reste .. " "):gmatch("[^%.]+%.%s") do
        if phrase:lower():find("date", 1, true) then phrase_date = phrase:gsub("^%s+", ""):gsub("%s+$", "") end
      end
      table.insert(donnees.epreuves, { titre = titre, datee = M.a_une_date(titre), phrase_date = phrase_date,
        reste = reste, suite = "" })
    elseif b.t == "BulletList" and section:match("^Les objectifs") and #donnees.epreuves > 0 then
      -- La liste sous une épreuve (« 2 heures, sans calculatrice… ») : lue par l'appli (outils/donnees-appli.lua).
      local e = donnees.epreuves[#donnees.epreuves]
      e.suite = e.suite .. " " .. pandoc.utils.stringify(b)
    elseif b.t == "Table" and M.entete(b) == "N°" then
      journal_vu = true
      for _, c in ipairs(lignes(b)) do
        local num, quand = texte(c[1]), texte(c[2])
        local s = index[num]
        if not s then
          -- Séance hors calendrier (la séance 01, le test) : datée au jour près dans le journal.
          local d = date_journal(quand)
          local l = liens(c[3])
          s = { num = num, code = "", bloc = "0", titre = l[1] and l[1].texte or texte(c[3]),
                debut = d, fin = d, quand = d and ("le " .. M.date_lisible(d)) or quand, liens = {} }
          table.insert(donnees.seances, s)
          index[num] = s
        end
        for _, l in ipairs(liens(c[3])) do
          if l.href:match("%.md$") then
            local pdf = l.href:gsub("%.md$", ".pdf")
            table.insert(s.liens, { texte = l.texte, href = l.href:gsub("%.md$", ".html"),
              pdf = existe(pandoc.path.join({ racine, pdf })) and pdf or nil })
          end
        end
      end
    end
  end
  if not journal_vu then
    avertir("README.md : aucun tableau « N° » (journal des séances). Les cartes de séance n'auront pas de lien.")
  end
  table.sort(donnees.seances, function(a, b) return a.num < b.num end)

  -- 3. ressources.md : le site d'entraînement (Coopmaths), proposé pendant les pauses.
  local ressources = pandoc.read(lire(pandoc.path.join({ racine, "ressources.md" })) or "", "markdown")
  local premier
  pandoc.walk_block(pandoc.Div(ressources.blocks), {
    Link = function(l)
      local t = { texte = pandoc.utils.stringify(l.content):gsub("%s+[^%w%s]+%s.*$", ""), href = l.target }
      premier = premier or t
      if l.target:lower():find("coopmaths", 1, true) and not donnees.entrainement then donnees.entrainement = t end
    end,
  })
  donnees.entrainement = donnees.entrainement or premier

  -- 4. suivi.json : ce qui est vraiment fait, et ce que le prof a noté.
  donnees.suivi = M.suivi(racine)
  for num, x in pairs(donnees.suivi.seances) do
    local s = index[num]
    if not s then
      avertir("suivi.json : la séance « " .. tostring(num) .. " » n'est pas dans le calendrier.")
    elseif x.etat == "faite" or x.etat == "moitie" then
      s.etat, s.reste = x.etat, x.reste
      if type(x.date) == "string" and x.date:match("^%d%d%d%d%-%d%d%-%d%d$") then s.fait = x.date end
    end
  end
  -- La prochaine séance : la première, dans l'ordre, qui n'est pas encore commencée.
  for _, s in ipairs(donnees.seances) do
    if not s.etat then s.etat = "suivante" break end
  end

  cache = donnees
  return donnees
end

return M
