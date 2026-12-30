-- Filtre du site Quarto, pour les pages HTML uniquement : les PDF de build-pdf.sh et GitHub ne le
-- voient jamais, et aucun Markdown n'a besoin de syntaxe propre à Quarto.
-- 1. Donne à chaque page le titre de son premier titre « # … » (onglet du navigateur, favoris).
-- 2. Pages de séance : surtitre « Séance 02 · semaine du 30 novembre » et bouton PDF sous le titre.
-- 3. Habille les fiches à partir des habitudes de rédaction, sans rien changer au Markdown :
--    numéros et durées des parties « ## 1. … (10 min) », numéros de question **1.** / **1.1**,
--    encadrés **Méthode.**, **Erreur fréquente.**, **Attention.**, **À toi.**, **Copie à éviter.**,
--    **Copie modèle.**, pastille **Réponse : …**,
--    panneau « À retenir » pour les parties « … : l'essentiel », tableaux qui défilent sur téléphone,
--    formules courtes jamais coupées en fin de ligne.
-- 4. Accueil, page Séances et page Parcours : tableau de bord tiré de progression.md, du README
--    et de ressources.md (voir outils/calendrier.lua).
if not quarto.doc.is_format("html") then
  return {}
end

local cal = dofile(quarto.utils.resolve_path("calendrier.lua"))
local entree = quarto.doc.input_file
local racine = quarto.project.directory or pandoc.path.directory(entree)
local relatif = pandoc.path.make_relative(entree, racine):gsub("\\", "/"):gsub("^%./", "")
local num_seance = relatif:match("^seances/(%d%d)%-")
local est_accueil = relatif == "index.qmd"
local est_page_seances = relatif == "seances.qmd"
local est_admin = relatif == "admin.qmd"
local est_progression = relatif == "progression.md"
local est_ressources = relatif == "ressources.md"
local _, profondeur = relatif:gsub("/", "")
local vers_racine = string.rep("../", profondeur)

-- Icône d'écran d'accueil (iPhone : Partager → Sur l'écran d'accueil), avec le bon chemin relatif.
quarto.doc.include_text("in-header",
  '<link rel="apple-touch-icon" href="' .. vers_racine .. 'images/icone-180.png">')

local function echapper(s)
  return (tostring(s):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;"))
end

local function calendrier()
  return cal.charger(racine)
end

local function nom_bloc(lettre)
  if lettre == "0" or lettre == "" then return "Point de départ" end
  for _, b in ipairs(calendrier().blocs) do
    if b.lettre == lettre then return "Bloc " .. lettre .. " · " .. b.nom end
  end
  return "Bloc " .. lettre
end

local ICONE_PDF = '<i class="bi bi-file-earmark-arrow-down" aria-hidden="true"></i>'
local NBSP = "\u{A0}"

----------------------------------------------------------------------------
-- Titres de partie : « ## 1. Automatismes flash (10 min) »
-- Transformation jeton par jeton : les formules, l'italique et les liens d'un titre restent intacts.
----------------------------------------------------------------------------
local function grandes_fractions(h)
  -- Dans un titre, « \frac » donne des chiffres minuscules : on prend la taille du texte courant.
  return h:walk({ Math = function(m) m.text = m.text:gsub("\\frac", "\\dfrac"); return m end })
end

local function habiller_titre(h)
  h = grandes_fractions(h)
  if h.level ~= 2 then return h end
  local t = pandoc.utils.stringify(h.content):lower()
  local c = h.content
  if c[1] and c[1].t == "Str" and c[1].text:match("^%d+%.$") then
    c[1] = pandoc.Span({ pandoc.Str(c[1].text:sub(1, -2)) }, { class = "num-section" })
  end
  local n = #c
  if n >= 3 and c[n].t == "Str" and c[n].text == "min)" and c[n - 1].t == "Space"
      and c[n - 2].t == "Str" and c[n - 2].text:match("^%(%d+$") then
    local minutes = c[n - 2].text:sub(2)
    c:remove(n); c:remove(n - 1); c:remove(n - 2)
    while c[#c] and c[#c].t == "Space" do c:remove(#c) end
    c:insert(pandoc.Space())
    c:insert(pandoc.Span({ pandoc.Str(minutes .. "\u{A0}min") }, { class = "duree" }))
  end
  if t:find("l’essentiel", 1, true) or t:find("l'essentiel", 1, true) then h.classes:insert("essentiel") end
  if t:find("comme au bac", 1, true) then h.classes:insert("au-bac") end
  h.content = c
  return h
end

----------------------------------------------------------------------------
-- Formules
-- * Un grand nombre « 1\,900 » est mis entre accolades : MathJax ne coupe jamais à l'intérieur
--   (sinon « + 1 » / « 900 = 11 000 » sur téléphone).
-- * Une formule courte dans le texte ne se coupe jamais en fin de ligne (sinon « 156 − 120 » /
--   « = 36 »). Pour les autres, theme/apres-corps.html n'autorise d'abord que les coupures
--   devant « = », puis devant « + » et « − », et seulement si la formule ne tient pas.
----------------------------------------------------------------------------
local function proteger_nombres(tex)
  local out, i = {}, 1
  while true do
    local s, e = tex:find("%d+\\,%d%d%d", i)
    if not s then break end
    while tex:sub(e + 1):match("^\\,%d%d%d") do e = e + 5 end
    local dec = tex:sub(e + 1):match("^{,}%d+")
    if dec then e = e + #dec end
    local avant = tex:sub(s - 1, s - 1)
    if avant == "^" or avant == "_" then
      table.insert(out, tex:sub(i, e))
    else
      table.insert(out, tex:sub(i, s - 1) .. "{" .. tex:sub(s, e) .. "}")
    end
    i = e + 1
  end
  table.insert(out, tex:sub(i))
  return table.concat(out)
end

local function est_court(tex)
  return utf8.len(tex) and utf8.len(tex) < 40
end

local function habiller_math(m)
  m.text = proteger_nombres(m.text)
  -- Dans le texte, « \frac » donne des chiffres de la taille d'un indice : on prend la taille du
  -- texte courant, comme les « \dfrac » des mêmes encadrés (HTML seulement, les PDF n'y passent pas).
  if m.mathtype == "InlineMath" then m.text = m.text:gsub("\\frac", "\\dfrac") end
  if m.mathtype == "InlineMath" and est_court(m.text) then
    return pandoc.Span({ m }, { class = "math-court" })
  end
  return m
end

local function est_formule(x)
  return x and (x.t == "Math" or (x.t == "Span" and x.classes:includes("math-court")))
end

-- « … $a = b$. » : le point (ou la virgule, la parenthèse…) reste collé à la formule.
-- « b) $5 \times (-8)$ » : l'étiquette ne reste pas seule en fin de ligne, loin de sa formule.
local function coller_etiquettes(inl)
  local res, i = pandoc.List(), 1
  while i <= #inl do
    local a, b, c = inl[i], inl[i + 1], inl[i + 2]
    if a.t == "Str" and a.text:match("^%(?%a%)$") and b and (b.t == "Space" or (b.t == "Str" and b.text == NBSP))
        and c and (est_formule(c) or (c.t == "Span" and c.classes:includes("math-ponct"))) then
      res:insert(pandoc.Span({ a, pandoc.Str(NBSP), c }, { class = "math-ponct" }))
      i = i + 3
    else
      res:insert(a)
      i = i + 1
    end
  end
  return res
end

local function coller_ponctuation(inl)
  local res, i = pandoc.List(), 1
  while i <= #inl do
    local a, b = inl[i], inl[i + 1]
    if est_formule(a) and b and b.t == "Str" and b.text:match("^[%.,;:!%?%)»…]") then
      res:insert(pandoc.Span({ a, b }, { class = "math-ponct" }))
      i = i + 2
    elseif est_formule(a) and b and b.t == "Str" and b.text == NBSP and inl[i + 2] and inl[i + 2].t == "Str"
        and inl[i + 2].text:match("^[:;!%?»]") then
      res:insert(pandoc.Span({ a, b, inl[i + 2] }, { class = "math-ponct" }))
      i = i + 3
    else
      res:insert(a)
      i = i + 1
    end
  end
  return res
end

----------------------------------------------------------------------------
-- Typographie française à l'écran : espace insécable avant « : ; ? ! » et « », et entre un nombre
-- et son unité ou son mois (« 8 h », « 400 € », « 26 mai »), pour éviter « 10 » / « h » sur deux lignes.
----------------------------------------------------------------------------
local UNITES = {}
for _, u in ipairs({ "h", "min", "€", "%", "kg", "g", "km", "cm", "m", "pt", "pts", "points", "Ko", "ans", "mois",
  "jours", "semaines", "séances", "heures", "minutes", "janvier", "février", "mars", "avril", "mai", "juin",
  "juillet", "août", "septembre", "octobre", "novembre", "décembre", "janv", "févr", "avr", "juil", "sept",
  "oct", "nov", "déc" }) do UNITES[u] = true end

local function finit_par_nombre(x)
  if x.t == "Str" then
    return not x.text:match("^%(") and (x.text:match("%d$") or x.text:match("^%d+er$")) ~= nil
  end
  return x.t == "Math" or (x.t == "Span" and x.classes:includes("math-court"))
end

local function insecables(inl)
  local res, i = pandoc.List(), 1
  while i <= #inl do
    local a, b, c = inl[i], inl[i + 1], inl[i + 2]
    res:insert(a)
    if b and b.t == "Space" and c then
      local colle = false
      if c.t == "Str" then
        local debut = c.text
        local mot = debut:gsub("[%.,;:!%?%)]+$", "")
        colle = debut:match("^[:;%?!]") ~= nil or debut:sub(1, 2) == "»"
          or (UNITES[mot] and finit_par_nombre(a))
      end
      if a.t == "Str" and a.text:sub(-2) == "«" then colle = true end
      if colle then
        res:insert(pandoc.Str(NBSP))
        i = i + 2
      else
        i = i + 1
      end
    else
      i = i + 1
    end
  end
  return res
end

----------------------------------------------------------------------------
-- Tableaux : défilement horizontal dans leur cadre ; calendrier de progression.md daté ligne à ligne.
-- Un tableau large et court (5 colonnes ou plus, 3 lignes au plus, une étiquette en tête de chaque
-- ligne) est « transposable » : sur téléphone, s'il ne tient pas, le script le présente en colonnes.
----------------------------------------------------------------------------
local function a_des_maths(cellule)
  local trouve = false
  pandoc.walk_block(pandoc.Div(cellule.contents), { Math = function() trouve = true end })
  return trouve
end

local function transposable(t)
  local ncol = #t.colspecs
  local lignes = {}
  for _, l in ipairs(t.head.rows) do table.insert(lignes, l) end
  for _, corps in ipairs(t.bodies) do
    for _, l in ipairs(corps.body) do table.insert(lignes, l) end
  end
  if ncol < 5 or #lignes < 2 or #lignes > 3 then return false end
  for _, l in ipairs(lignes) do
    local c = l.cells[1]
    if not c or #l.cells ~= ncol or pandoc.utils.stringify(c.contents) == "" or a_des_maths(c) then return false end
  end
  return ncol
end

local function habiller_tableau(t)
  local classes = { "table-defile" }
  local style
  if est_progression and cal.entete(t) == "Semaine du" then
    table.insert(classes, "table-calendrier")
    t.attr.classes:insert("calendrier")
    local faites, fiches = {}, {}
    for _, s in ipairs(calendrier().seances) do
      faites[s.num] = s.etat
      fiches[s.num] = s.liens[1] and s.liens[1].href
    end
    for _, corps in ipairs(t.bodies) do
      for _, ligne in ipairs(corps.body) do
        local quand = pandoc.utils.stringify(ligne.cells[1].contents)
        local num = pandoc.utils.stringify(ligne.cells[2].contents)
        local genre = cal.type_ligne(num, ligne.cells[3])
        ligne.attr.classes:insert("ligne-" .. genre)
        local debut, semaines = cal.date_semaine(quand)
        if debut then
          ligne.attr.attributes["data-debut"] = debut
          -- Une épreuve dure un jour : elle n'est plus « en cours » le lendemain.
          ligne.attr.attributes["data-fin"] = genre == "epreuve" and debut or cal.plus_jours(debut, 7 * semaines - 1)
        end
        -- Le pandoc de Quarto 1.11 n'écrit pas les attributs d'une ligne ni ceux du tableau : on les
        -- pose aussi sur un <span class="ligne-cal"> de la 1re cellule, que theme/apres-corps.html
        -- remonte sur la ligne (classes ligne-seance, ligne-pause, ligne-epreuve et data-*).
        local marque_ligne = pandoc.Attr("", { "ligne-cal" }, { { "data-genre", genre } })
        if debut then
          marque_ligne.attributes["data-debut"] = ligne.attr.attributes["data-debut"]
          marque_ligne.attributes["data-fin"] = ligne.attr.attributes["data-fin"]
        end
        if genre == "seance" then
          marque_ligne.attributes["data-num"] = num
          if faites[num] then marque_ligne.attributes["data-etat"] = faites[num] end
        end
        local premiere = ligne.cells[1].contents[1]
        if premiere and (premiere.t == "Plain" or premiere.t == "Para") then
          premiere.content = pandoc.Inlines({ pandoc.Span(premiere.content, marque_ligne) })
        end
        if genre == "seance" then
          ligne.attr.attributes["data-num"] = num
          if faites[num] then ligne.attr.attributes["data-etat"] = faites[num] end
          -- Une séance dont la fiche est en ligne (journal du README) : son titre y mène.
          local c = ligne.cells[3].contents[1]
          if fiches[num] and c and (c.t == "Plain" or c.t == "Para") then
            local deja = false
            c:walk({ Link = function() deja = true end })
            if not deja then c.content = pandoc.Inlines({ pandoc.Link(c.content, fiches[num]) }) end
          end
        end
      end
    end
  else
    local n = transposable(t)
    if n then
      table.insert(classes, "transposable")
      style = "--nb-col: " .. n
    end
  end
  return pandoc.Div({ pandoc.Div({ t }, { class = table.concat(classes, " "), style = style }) }, { class = "tableau" })
end

----------------------------------------------------------------------------
-- Formules en bloc (HTML seulement ; les PDF gardent le LaTeX d'origine).
-- * Une résolution « aligned » devient une grille : membre de gauche, « = membre de droite »,
--   et la note (« on soustrait 7 des deux côtés ») à droite sur ordinateur, sous l'étape sur
--   téléphone. MathJax ne coupe plus les calculs au milieu d'une cellule.
-- * Plusieurs égalités séparées par \qquad deviennent des formules distinctes, côte à côte si
--   la place le permet, l'une sous l'autre sinon.
----------------------------------------------------------------------------
local function seule_formule(p)
  local m
  for _, x in ipairs(p.content) do
    if x.t == "Math" and x.mathtype == "DisplayMath" then
      if m then return nil end
      m = x
    elseif x.t ~= "SoftBreak" and x.t ~= "Space" then
      return nil
    end
  end
  return m
end

local function nettoyer(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function formule_cellule(tex)
  local m = pandoc.Math("InlineMath", "\\displaystyle " .. tex)
  return pandoc.Span({ m }, { class = "math-court" })
end

-- « \text{on soustrait } 2x \text{ des deux côtés} » → texte ordinaire et formule en ligne.
local function note_en_texte(tex)
  local md, i = {}, 1
  while true do
    local s, e = tex:find("\\text%s*{", i)
    local avant = tex:sub(i, (s or #tex + 1) - 1)
    if nettoyer(avant) ~= "" then table.insert(md, " $" .. nettoyer(avant) .. "$ ") end
    if not s then break end
    local niveau, j = 1, e + 1
    while j <= #tex and niveau > 0 do
      local c = tex:sub(j, j)
      if c == "{" then niveau = niveau + 1 elseif c == "}" then niveau = niveau - 1 end
      j = j + 1
    end
    if niveau ~= 0 then return nil end
    table.insert(md, tex:sub(e + 1, j - 2))
    i = j
  end
  local doc = pandoc.read(table.concat(md):gsub("%s+", " "), "markdown")
  local b = doc.blocks[1]
  if not b or not b.content then return nil end
  return b.content:walk({ Math = function(m) m.text = proteger_nombres(m.text); return pandoc.Span({ m }, { class = "math-court" }) end })
end

local function resolution(m)
  local corps = m.text:match("^%s*\\begin{aligned}(.-)\\end{aligned}%s*$")
  if not corps or corps:find("\\&", 1, true) then return nil end
  corps = corps:gsub("\\\\%s*%[[^%]]*%]", "\\\\")
  local cellules = pandoc.List()
  for ligne in (corps .. "\\\\"):gmatch("(.-)\\\\") do
    if nettoyer(ligne) ~= "" then
      local parts = {}
      for x in (ligne .. "&"):gmatch("(.-)&") do table.insert(parts, x) end
      local note
      if #parts == 4 and nettoyer(parts[3]) == "" then
        note = note_en_texte(parts[4])
        if not note then return nil end
      elseif #parts ~= 2 then
        return nil
      end
      local droite = nettoyer(parts[2])
      if droite:match("^[=<>]") or droite:match("^\\[lgn]eq?") or droite:match("^\\approx") then droite = "{}" .. droite end
      cellules:insert(pandoc.Div({ pandoc.Plain({ formule_cellule(nettoyer(parts[1])) }) }, { class = "res-g" }))
      cellules:insert(pandoc.Div({ pandoc.Plain({ formule_cellule(droite) }) }, { class = "res-d" }))
      if note then cellules:insert(pandoc.Div({ pandoc.Plain(note) }, { class = "res-note" })) end
    end
  end
  if #cellules == 0 then return nil end
  return pandoc.Div(cellules, { class = "resolution" })
end

local function cote_a_cote(m)
  if m.text:find("\\begin", 1, true) or not m.text:find("\\qquad", 1, true) then return nil end
  local morceaux, niveau, debut, i = {}, 0, 1, 1
  local t = m.text
  while i <= #t do
    local c = t:sub(i, i)
    if c == "{" then niveau = niveau + 1
    elseif c == "}" then niveau = niveau - 1
    elseif niveau == 0 and t:sub(i, i + 5) == "\\qquad" and not t:sub(i + 6, i + 6):match("%a") then
      table.insert(morceaux, t:sub(debut, i - 1))
      debut = i + 6
      i = i + 5
    end
    i = i + 1
  end
  table.insert(morceaux, t:sub(debut))
  local formules = pandoc.List()
  for _, x in ipairs(morceaux) do
    if nettoyer(x) ~= "" then formules:insert(pandoc.Math("DisplayMath", nettoyer(x))) end
  end
  if #formules < 2 then return nil end
  return pandoc.Para({ pandoc.Span(formules, { class = "maths-cote" }) })
end

local function habiller_formule_bloc(p)
  local m = seule_formule(p)
  if not m then return nil end
  return resolution(m) or cote_a_cote(m)
end

----------------------------------------------------------------------------
-- Sous-questions « a) » : pandoc en fait une liste ; on garde l'étiquette « a) » du PDF
-- (sinon « a. » en tête de liste et « b) » dans le texte).
----------------------------------------------------------------------------
local ROMAINS = { "i", "ii", "iii", "iv", "v", "vi", "vii", "viii", "ix", "x", "xi", "xii" }
local function marque(n, style)
  if style == "LowerAlpha" and n <= 26 then return string.char(96 + n) end
  if style == "UpperAlpha" and n <= 26 then return string.char(64 + n) end
  if style == "LowerRoman" and ROMAINS[n] then return ROMAINS[n] end
  if style == "UpperRoman" and ROMAINS[n] then return ROMAINS[n]:upper() end
  return tostring(n)
end

local function habiller_liste(ol)
  local d = ol.listAttributes.delimiter
  if d ~= "OneParen" and d ~= "TwoParens" then return nil end
  local debut, style = ol.listAttributes.start, ol.listAttributes.style
  for k, item in ipairs(ol.content) do
    local m = marque(debut + k - 1, style)
    m = d == "TwoParens" and ("(" .. m .. ")") or (m .. ")")
    local etiq = pandoc.Span({ pandoc.Str(m) }, { class = "marque-liste" })
    local premier = item[1]
    if premier and (premier.t == "Plain" or premier.t == "Para") then
      premier.content:insert(1, pandoc.Str(NBSP))
      premier.content:insert(1, etiq)
    else
      item:insert(1, pandoc.Plain({ etiq }))
    end
  end
  return pandoc.Div({ ol }, { class = "liste-paren" })
end

----------------------------------------------------------------------------
-- Parcours A → E : une ligne par bloc, une pastille par séance.
-- L'avancement vient de suivi.json (page admin) : une séance faite compte 1, une séance faite à
-- moitié compte 0,5. Tout est calculé ici, au rendu ; chaque enregistrement relance le rendu.
----------------------------------------------------------------------------
local VALEUR = { faite = 1, moitie = 0.5 }
local function nb_faites(liste)
  local n = 0
  for _, s in ipairs(liste) do n = n + (VALEUR[s.etat] or 0) end
  return n
end
local function mot_faites(n) return n >= 2 and "séances faites" or "séance faite" end
-- 2.5 → « 2,5 » ; 3.0 → « 3 »
local function nombre(n)
  if n == math.floor(n) then return string.format("%d", n) end
  return (string.format("%.1f", n):gsub("%.", ","))
end
-- La semaine prévue, dans un <span> que le navigateur masque si elle est passée sans que la
-- séance ait eu lieu (theme/apres-corps.html) : « semaine du 14 décembre » serait faux.
local function html_quand(s, avant)
  if not s.quand then return "" end
  return string.format('<span data-quand data-fin="%s" data-etat="%s">%s%s</span>', s.fin or "", s.etat or "",
    avant or "", echapper(s.quand))
end

local function html_parcours(d)
  local par_bloc, ordre = {}, { "0" }
  for _, b in ipairs(d.blocs) do table.insert(ordre, b.lettre) end
  for _, s in ipairs(d.seances) do
    local b = s.bloc ~= "" and s.bloc or "0"
    par_bloc[b] = par_bloc[b] or {}
    table.insert(par_bloc[b], s)
  end
  local noms = { ["0"] = "Point de départ" }
  for _, b in ipairs(d.blocs) do noms[b.lettre] = b.nom end
  local LIBELLES = { fini = "terminé", ["en-cours"] = "en cours", ["a-suivre"] = "à suivre" }
  local out = { '<ol class="blocs">' }
  for _, lettre in ipairs(ordre) do
    local liste = par_bloc[lettre] or {}
    if #liste > 0 then
      local pas, n, suivante = {}, nb_faites(liste), false
      for _, s in ipairs(liste) do
        if s.etat == "suivante" then suivante = true end
        table.insert(pas, string.format('<span class="pas est-%s" title="Séance %s · %s"></span>',
          s.etat or "a-venir", s.num, echapper(s.titre)))
      end
      local etat = n == #liste and "fini" or n > 0 and "en-cours" or suivante and "a-suivre" or ""
      table.insert(out, string.format(
        '<li class="bloc bloc-%s" data-bloc="%s" data-etat="%s"><span class="puce-bloc" aria-hidden="true">%s</span>' ..
        '<span class="bloc-nom">%s<span class="bloc-etat">%s</span></span>' ..
        '<span class="bloc-compte">%s/%d<span class="visually-hidden"> séances faites</span></span>' ..
        '<span class="pas-liste" aria-hidden="true">%s</span></li>',
        lettre, lettre, etat, lettre == "0" and '<i class="bi bi-flag-fill"></i>' or lettre,
        (lettre == "0" and "" or ("<span class=\"visually-hidden\">Bloc " .. lettre .. " : </span>")) .. echapper(noms[lettre] or lettre),
        LIBELLES[etat] and (" " .. LIBELLES[etat]) or "", nombre(n), #liste, table.concat(pas)))
    end
  end
  table.insert(out, "</ol>")
  return table.concat(out, "\n")
end

local function html_jauge(d)
  local total, n = #d.seances, nb_faites(d.seances)
  return string.format(
    '<div class="jauge" role="progressbar" aria-label="Séances faites" aria-valuemin="0" aria-valuemax="%d" ' ..
    'aria-valuenow="%.1f" aria-valuetext="%s %s sur %d"><div class="jauge-remplie" style="width: %.2f%%%s"></div></div>',
    total, n, nombre(n), mot_faites(n), total, total > 0 and 100 * n / total or 0,
    n > 0 and string.format("; background-size: %.2f%% 100%%", 100 * total / n) or "")
end

local function html_compteur(d)
  local n = nb_faites(d.seances)
  return string.format('<p class="parcours-compte"><strong>%s</strong> %s sur %d</p>', nombre(n), mot_faites(n), #d.seances)
end

----------------------------------------------------------------------------
-- Cartes de séance (accueil et page Séances)
----------------------------------------------------------------------------
local MOTS_ETAT = { faite = "faite", moitie = "à\u{A0}moitié", suivante = "prochaine séance" }
local function html_meta(s)
  local code = s.code ~= "" and s.code or (s.bloc == "0" and "Point de départ" or "")
  local point = code ~= "" and " · " or ""
  local quand = s.fait and (point .. "le\u{A0}" .. cal.date_lisible(s.fait)) or html_quand(s, point)
  local etat = MOTS_ETAT[s.etat]
  return '<span class="seance-meta">' .. code .. quand ..
    '<span class="seance-statut">' .. (etat and (" · " .. etat) or "") .. "</span></span>"
end

local function ligne_lien(l, s, principale)
  local pdf = ""
  if l.pdf then
    -- Deux PDF pour une même séance (le test et son corrigé) : des libellés visibles différents.
    local corrige = l.texte:lower():find("corrig", 1, true)
    local quoi = corrige and "Corrigé en PDF" or "Version PDF à imprimer"
    pdf = string.format('<a class="seance-pdf%s" href="%s" aria-label="%s, séance %s">%s<span>%s</span></a>',
      corrige and " seance-pdf-corrige" or "", l.pdf, quoi, s.num,
      corrige and '<i class="bi bi-file-earmark-check" aria-hidden="true"></i>' or ICONE_PDF,
      corrige and "Corrigé PDF" or "PDF")
  end
  if principale then
    return string.format(
      '<div class="seance-ligne"><a class="seance-lien" href="%s">' ..
      '<span class="seance-num" aria-hidden="true">%s</span><span class="seance-texte">%s' ..
      '<span class="seance-titre">%s</span></span></a>%s</div>',
      l.href, s.num, html_meta(s), echapper(s.titre), pdf)
  end
  local texte = l.texte:gsub("^%l", string.upper)
  return string.format(
    '<div class="seance-ligne seance-extra"><a class="seance-lien" href="%s">' ..
    '<i class="bi bi-check2-circle" aria-hidden="true"></i><span>%s</span></a>%s</div>', l.href, echapper(texte), pdf)
end

local function carte_seance(s)
  local bloc = s.bloc ~= "" and s.bloc or "0"
  local etat = s.etat or "a-venir"
  if #s.liens == 0 then
    return string.format(
      '<li class="seance sans-fiche bloc-%s est-%s"><div class="seance-ligne"><div class="seance-lien">' ..
      '<span class="seance-num" aria-hidden="true">%s</span><span class="seance-texte">%s' ..
      '<span class="seance-titre"><span class="visually-hidden">Séance %s : </span>%s</span>' ..
      '<span class="seance-bientot">La fiche arrive bientôt.</span></span></div></div></li>',
      bloc, etat, s.num, html_meta(s), s.num, echapper(s.titre))
  end
  local lignes = {}
  for i, l in ipairs(s.liens) do table.insert(lignes, ligne_lien(l, s, i == 1)) end
  return string.format('<li class="seance bloc-%s est-%s">%s</li>', bloc, etat, table.concat(lignes))
end

-- Accueil : les deux dernières séances faites (ou à moitié), la prochaine et celle d'après.
-- Toutes les autres sont sur la page Séances.
local function html_seances_accueil(d)
  local out = { '<ol class="seances seances-accueil">' }
  local suivante = #d.seances + 1
  for i, s in ipairs(d.seances) do if s.etat == "suivante" then suivante = i end end
  for i = math.max(1, suivante - 2), math.min(#d.seances, suivante + 1) do
    table.insert(out, carte_seance(d.seances[i]))
  end
  table.insert(out, "</ol>")
  return table.concat(out, "\n")
end

-- Page Séances : en ligne (avec fiche), puis à venir (dans le calendrier, sans fiche).
local function html_seances_filtre(d, avec_fiche)
  local out = { '<ol class="seances' .. (avec_fiche and "" or " seances-a-venir") .. '">' }
  local n = 0
  for _, s in ipairs(d.seances) do
    if (#s.liens > 0) == avec_fiche then
      n = n + 1
      table.insert(out, carte_seance(s))
    end
  end
  table.insert(out, "</ol>")
  if n == 0 then
    return avec_fiche and '<p class="seances-vide">Les fiches arrivent bientôt.</p>'
      or '<p class="seances-vide">Toutes les séances du calendrier ont leur fiche.</p>'
  end
  return table.concat(out, "\n")
end

----------------------------------------------------------------------------
-- Données pour le script du navigateur (statuts, prochaine séance, pauses)
----------------------------------------------------------------------------
local function json_donnees(d)
  local seances = {}
  for _, s in ipairs(d.seances) do
    table.insert(seances, { num = s.num, code = s.code, bloc = s.bloc ~= "" and s.bloc or "0", titre = s.titre,
      debut = s.debut, fin = s.fin, etat = s.etat, reste = s.reste, quand = s.quand,
      lien = s.liens[1] and s.liens[1].href or nil, pdf = s.liens[1] and s.liens[1].pdf or nil })
  end
  local blocs = {}
  for _, b in ipairs(d.blocs) do table.insert(blocs, { lettre = b.lettre, nom = b.nom }) end
  local json = pandoc.json.encode({ seances = seances, pauses = d.pauses, blocs = blocs,
    entrainement = d.entrainement, prochaine = { quand = d.suivi.prochaine.quand or "" } })
  return '<script type="application/json" id="donnees-parcours">' .. json:gsub("</", "<\\/") .. "</script>"
end

----------------------------------------------------------------------------
-- Suivi (suivi.json, écrit par la page admin) : ce qu'il y a à faire avant la prochaine séance,
-- les points à retravailler et les demandes de l'élève. Du texte simple, toujours échappé.
----------------------------------------------------------------------------
local function lignes_suivi(liste)
  local res = {}
  for _, x in ipairs(liste) do
    if type(x) == "table" and type(x.texte) == "string" and x.texte:match("%S") then table.insert(res, x) end
  end
  return res
end

-- Texte tapé par le prof avec des espaces ordinaires : « 12 000 € », « 0 − 300 », « 4 × 3/8 » et
-- « exercice : » ne se coupent pas en bout de ligne.
local function texte_suivi(t)
  t = t:gsub("(%d) (%d%d%d)%f[%D]", "%1" .. NBSP .. "%2"):gsub("(%d) (%d%d%d)%f[%D]", "%1" .. NBSP .. "%2")
  for _, signe in ipairs({ "−", "-", "+", "×", "÷" }) do
    local s = signe:gsub("%p", "%%%0")
    t = t:gsub("([%d%)]) " .. s .. " ([%d%(])", "%1" .. NBSP .. s .. NBSP .. "%2")
  end
  t = t:gsub("= ", "=" .. NBSP):gsub(" ([:;!%?%%])", NBSP .. "%1"):gsub(" €", NBSP .. "€")
  return echapper(t)
end

-- Le nom de la page citée par une consigne : « Séance 03 · Exercice en plus », ou un nom générique.
local PAGES = { ["autres-matieres.html"] = "Autres matières", ["rediger.html"] = "Rédiger comme au bac",
  ["application.html"] = "Application iPhone", ["ressources.html"] = "Ressources" }
local function nom_page(d, page)
  if PAGES[page] then return PAGES[page] end
  for _, s in ipairs(d.seances) do
    for i, l in ipairs(s.liens) do
      if l.href == page then
        return "Séance " .. s.num .. " · " .. (i == 1 and "la fiche" or (l.texte:gsub("^%l", string.upper)))
      end
    end
  end
  return "Ouvrir la page"
end

local function html_a_faire(d)
  local liste = lignes_suivi(d.suivi.a_faire)
  if #liste == 0 then return "" end
  local out = {}
  for _, x in ipairs(liste) do
    local lien = ""
    -- Une page du site seulement : jamais une adresse extérieure.
    if type(x.page) == "string" and x.page:match("^[%w%-_/]+%.html$") then
      lien = string.format(' <a href="%s">%s</a>', x.page, echapper(nom_page(d, x.page)))
    end
    table.insert(out, "<li><span>" .. texte_suivi(x.texte) .. lien .. "</span></li>")
  end
  return '<section class="carte a-faire" aria-labelledby="titre-a-faire">' ..
    '<h2 class="carte-titre" id="titre-a-faire">À faire avant la prochaine séance</h2>' ..
    '<ul class="liste-suivi">' .. table.concat(out) .. "</ul></section>"
end

local function html_notes(d)
  local notes, demandes = lignes_suivi(d.suivi.notes), lignes_suivi(d.suivi.demandes)
  if #notes + #demandes == 0 then return "" end
  local function colonne(titre, liste, avec_etat)
    if #liste == 0 then return "" end
    local out = {}
    for _, x in ipairs(liste) do
      local fait = avec_etat and x.fait == true
      table.insert(out, string.format("<li%s><span>%s%s</span></li>", fait and ' class="est-fait"' or "",
        texte_suivi(x.texte), avec_etat and ('<span class="suivi-etat"> ' .. (fait and "Fait" or "En cours") .. "</span>") or ""))
    end
    return '<div><h3 class="carte-titre">' .. titre .. '</h3><ul class="liste-suivi">' .. table.concat(out) .. "</ul></div>"
  end
  return '<section class="carte notes-suivi" aria-labelledby="titre-notes"><h2 id="titre-notes">Ce qu’on a noté ensemble</h2>' ..
    '<div class="notes-colonnes">' .. colonne("À retravailler", notes) .. colonne("Tes demandes", demandes, true) ..
    "</div></section>"
end

-- Page admin : les séances et leurs pages (pour les listes de choix), et le suivi tel que publié.
local function json_admin(d)
  local seances = {}
  for _, s in ipairs(d.seances) do
    local pages = {}
    for i, l in ipairs(s.liens) do
      table.insert(pages, { href = l.href, nom = i == 1 and "Fiche" or (l.texte:gsub("^%l", string.upper)) })
    end
    table.insert(seances, { num = s.num, titre = s.titre, pages = #pages > 0 and pages or nil })
  end
  local json = pandoc.json.encode({ seances = seances })
  return '<script type="application/json" id="donnees-admin">' .. json:gsub("</", "<\\/") .. "</script>"
end

-- Accueil, carte du compte à rebours : l'évaluation ponctuelle, telle que le README la décrit.
-- Sans date précise (« fin mai 2027 »), elle porte le badge « Date à confirmer », jamais de chiffre.
local function html_avant(d)
  local ep
  for _, e in ipairs(d.epreuves) do
    if e.titre:lower():find("ponctuelle", 1, true) then ep = e end
  end
  if not ep then
    cal.avertir("README.md : pas de paragraphe en gras sur l'évaluation ponctuelle dans « Les objectifs ».")
    return ""
  end
  local nom, quand = ep.titre:match("^(.-),%s*(.+)$")
  nom = (nom or ep.titre):gsub("^L", "l", 1)
  local badge = ep.datee and "" or '<span class="badge-estimation">Date à confirmer</span>'
  local note = (not ep.datee and ep.phrase_date) and ('<span class="compte-avant-note">' .. echapper(ep.phrase_date) .. "</span>") or ""
  return string.format('<div class="compte-avant" data-avant>%s<p><span class="compte-avant-titre">Avant elle&nbsp;: ' ..
    '<strong>%s</strong>%s</span>%s</p></div>',
    badge, echapper(nom), quand and (", " .. echapper(quand) .. ".") or ".", note)
end

local function remplir(raw)
  if raw.format ~= "html" or not raw.text:find("<!%-%-@") then return nil end
  local d = calendrier()
  local t = raw.text
  local function remplacer(cle, f)
    t = t:gsub("<!%-%-@" .. cle:gsub("%-", "%%-") .. "%-%->", function() return f() end)
  end
  remplacer("parcours", function() return html_parcours(d) end)
  remplacer("jauge", function() return html_jauge(d) end)
  remplacer("compteur", function() return html_compteur(d) end)
  remplacer("seances", function() return html_seances_accueil(d) end)
  remplacer("seances-en-ligne", function() return html_seances_filtre(d, true) end)
  remplacer("seances-a-venir", function() return html_seances_filtre(d, false) end)
  remplacer("avant", function() return html_avant(d) end)
  remplacer("a-faire", function() return html_a_faire(d) end)
  remplacer("notes", function() return html_notes(d) end)
  remplacer("donnees", function() return json_donnees(d) end)
  remplacer("admin", function() return json_admin(d) end)
  raw.text = t
  return raw
end

----------------------------------------------------------------------------
-- Accueil : le README inclus, en cartes. On retire ce qui ne sert que sur GitHub (titre,
-- phrase « Ce dépôt… », organisation du dépôt) et le journal, remplacé par les cartes de séance.
-- Dans « Les objectifs », chaque épreuve devient une carte ; celle qui n'a pas de date précise
-- reçoit le badge « Date à confirmer » ; la liste « Partie 1 (6 points) / Partie 2 (14 points) »
-- reçoit une barre proportionnelle. Tout reste tiré du texte du README.
----------------------------------------------------------------------------
local A_RETIRER = { ["Organisation du dépôt"] = true, ["Journal des séances"] = true }

local function barre_points(liste)
  local parties = {}
  for _, item in ipairs(liste.content) do
    local t = pandoc.utils.stringify(item)
    local n, pts = t:match("Partie (%d+) %((%d+) points?%)")
    if n then table.insert(parties, { n = n, pts = tonumber(pts) }) end
  end
  if #parties < 2 then return nil end
  local morceaux, etiquette = {}, {}
  for i, p in ipairs(parties) do
    table.insert(morceaux, string.format('<span class="barre-points-%d" style="flex-grow:%d" aria-hidden="true">%d&nbsp;pts</span>',
      i, p.pts, p.pts))
    table.insert(etiquette, string.format("partie %s : %d points", p.n, p.pts))
  end
  return pandoc.RawBlock("html", '<div class="barre-points" role="img" aria-label="' ..
    table.concat(etiquette, ", ") .. '">' .. table.concat(morceaux) .. "</div>")
end

local function nettoyer_readme(div)
  if div.identifier ~= "readme" then return nil end
  local res, saute, section, epreuve = pandoc.List(), false, "", nil
  for _, b in ipairs(div.content) do
    if b.t == "Header" and b.level == 1 then
      saute = "titre"
    elseif b.t == "Header" and b.level == 2 then
      section = pandoc.utils.stringify(b.content)
      saute = A_RETIRER[section] or false
      epreuve = nil
      if not saute then res:insert(b) end
    elseif saute == "titre" then
      saute = false -- la phrase « Ce dépôt rassemble… » qui suit le titre
    elseif not saute then
      if section:match("^Les objectifs") and b.t == "Para" and b.content[1] and b.content[1].t == "Strong" then
        local titre = pandoc.utils.stringify(b.content[1])
        -- Le gras devient le titre de la carte : sans son point final.
        local fort = b.content[1].content
        local fin = fort[#fort]
        if fin and fin.t == "Str" and fin.text:match("[^.]%.$") then fin.text = fin.text:sub(1, -2) end
        if not cal.a_une_date(titre) then
          table.insert(b.content, 2, pandoc.Span({ pandoc.Str("Date à confirmer") }, { class = "badge-estimation" }))
          table.insert(b.content, 2, pandoc.Space())
        end
        epreuve = pandoc.Div({ b }, { class = "epreuve" .. (cal.a_une_date(titre) and " epreuve-datee" or " epreuve-a-confirmer") })
        res:insert(epreuve)
      elseif epreuve then
        if b.t == "BulletList" then
          local barre = barre_points(b)
          if barre then epreuve.content:insert(barre) end
        end
        epreuve.content:insert(b)
      else
        res:insert(b)
      end
    end
  end
  div.content = res
  return div
end

----------------------------------------------------------------------------
-- Page Parcours : la ligne « A calcul (2 séances) → B … » devient la carte du parcours.
----------------------------------------------------------------------------
local function habiller_para_progression(p)
  if not est_progression then return nil end
  if pandoc.utils.stringify(p):match("^A .*→ B") then
    local d = calendrier()
    if #d.blocs == 0 then return nil end
    return pandoc.RawBlock("html", '<div class="carte parcours parcours-progression">' ..
      '<div class="parcours-entete"><p class="parcours-titre">Où tu en es</p>' .. html_compteur(d) .. '</div>' ..
      html_jauge(d) .. html_parcours(d) .. '</div>')
  end
end

----------------------------------------------------------------------------
-- Fiches : numéros de question, exercices, réponses et encadrés (deuxième passage).
----------------------------------------------------------------------------
local ENCADRES = {
  { "^Méthode", "methode", "bi-lightbulb" },
  { "^Astuce", "methode", "bi-lightbulb" },
  { "^Rédiger comme au bac", "methode", "bi-pencil-square" },
  { "^Copie à éviter", "attention", "bi-x-circle" },
  { "^Copie modèle", "pret", "bi-check2-circle" },
  { "^Erreur fréquente", "attention", "bi-exclamation-triangle" },
  { "^Attention", "attention", "bi-exclamation-triangle" },
  { "^À toi", "atoi", "bi-pencil" },
  { "^Prêt pour la suite", "pret", "bi-check2-circle" },
  { "^Objectif", "pret", "bi-flag" },
}
-- Étiquettes courtes, affichées en pastille ; les autres (« Méthode 1 : passer par l'unité. »)
-- restent un titre en gras en tête de l'encadré.
local COURTES = { ["Méthode."] = true, ["Astuce."] = true, ["Erreur fréquente."] = true, ["Attention."] = true,
  ["À toi."] = true, ["Prêt pour la suite"] = true, ["Objectif"] = true,
  ["Copie à éviter."] = true, ["Copie modèle."] = true }

local function etiquette(b)
  if (b.t == "Para" or b.t == "Plain") and b.content[1] and b.content[1].t == "Strong" then
    return pandoc.utils.stringify(b.content[1])
  end
end

local function encadre_de(lib)
  for _, e in ipairs(ENCADRES) do
    if lib:match(e[1]) then return e end
  end
end

-- Un encadré garde les blocs qui suivent (calculs, listes, tableaux, sous-questions **a)**)
-- jusqu'au prochain titre, au prochain paragraphe qui commence par du gras, ou à un
-- commentaire HTML (<!-- … -->, invisible sur GitHub et dans les PDF).
local function continue_encadre(b)
  if b.t == "Header" or b.t == "HorizontalRule" or b.t == "RawBlock" then return false end
  local lib = etiquette(b)
  if lib then return lib:match("^%a%)$") ~= nil end
  return true
end

local function retirer_espace(p)
  if p.content[2] and p.content[2].t == "Space" then p.content:remove(2) end
end

-- « **Prêt pour la suite** : calculer… » : la pastille remplace les deux-points qui la suivent.
local function retirer_deux_points(p)
  local c, k = p.content, 2
  while c[k] and (c[k].t == "Space" or (c[k].t == "Str" and c[k].text == NBSP)) do k = k + 1 end
  if not (c[k] and c[k].t == "Str" and c[k].text:match("^:")) then return end
  local reste = c[k].text:sub(2)
  for _ = 2, k do c:remove(2) end
  if reste ~= "" then c:insert(2, pandoc.Str(reste)) end
  if c[2] and c[2].t ~= "Space" then c:insert(2, pandoc.Space()) end
end

-- « Réponds sous chaque question, dans l'espace laissé libre » : vrai sur papier, pas à l'écran.
local function note_web(pdf)
  local quoi = pdf and string.format('<a href="%s">imprime la version PDF</a>', pdf) or "imprime la version PDF"
  return pandoc.RawBlock("html", '<p class="note-web"><i class="bi bi-printer" aria-hidden="true"></i>' ..
    '<span>Sur le site, il n’y a pas d’espace pour répondre&nbsp;: ' .. quoi .. ', ou réponds sur une feuille.</span></p>')
end

local function nom_pdf()
  local pdf = entree:gsub("%.md$", ".pdf")
  if pdf == entree then return nil end
  local f = io.open(pdf, "rb")
  if not f then return nil end
  f:close()
  return pdf:match("([^/\\]+)$")
end

-- Un tableau à deux colonnes dans un encadré compare deux façons de faire (« À éviter | À écrire ») :
-- sur téléphone, s'il ne tient pas, ses colonnes s'empilent, chacune sous son en-tête
-- (theme/apres-corps.html), au lieu de cacher la seconde colonne hors de l'écran.
local function marquer_comparaison(b)
  if b.t ~= "Div" or not b.classes:includes("tableau") then return end
  local boite = b.content[1]
  local t = boite and boite.t == "Div" and boite.content[1]
  if not (t and t.t == "Table" and #t.colspecs == 2) then return end
  local entete = t.head.rows[1]
  if not entete or #entete.cells ~= 2 then return end
  for _, c in ipairs(entete.cells) do
    if pandoc.utils.stringify(c.contents) == "" then return end
  end
  boite.classes:insert("empilable")
end

local function habiller_fiche(blocs)
  local sortie, i = pandoc.List(), 1
  local note_faite = false
  while i <= #blocs do
    local b = blocs[i]
    local lib = etiquette(b)
    if not note_faite and (b.t == "Para" or b.t == "BulletList")
        and pandoc.utils.stringify(b):find("espace laissé libre", 1, true) then
      note_faite = true
      sortie:insert(b)
      sortie:insert(note_web(nom_pdf()))
      i = i + 1
    elseif b.t == "Para" and pandoc.utils.stringify(b):gsub("\u{A0}", " "):match("^Nom :") then
      -- « Nom : …… Date : …… » ne sert que sur papier.
      sortie:insert(pandoc.Div({ b }, { class = "d-none d-print-block" }))
      i = i + 1
    elseif lib and lib:match("^Réponse") then
      sortie:insert(pandoc.Div({ b }, { class = "encart-reponse" }))
      i = i + 1
    elseif lib and encadre_de(lib) then
      local e = encadre_de(lib)
      local icone = pandoc.RawInline("html", '<i class="bi ' .. e[3] .. '" aria-hidden="true"></i>')
      if COURTES[lib] then
        b.content[1] = pandoc.Span({ icone, pandoc.Str((lib:gsub("%.$", ""))) }, { class = "etiquette" })
        retirer_deux_points(b)
      else
        b.content[1] = pandoc.Span({ icone, b.content[1] }, { class = "titre-encart" })
      end
      local contenu, j = pandoc.List({ b }), i + 1
      while j <= #blocs and continue_encadre(blocs[j]) do
        marquer_comparaison(blocs[j])
        contenu:insert(blocs[j])
        j = j + 1
      end
      sortie:insert(pandoc.Div(contenu, { class = "encart encart-" .. e[2] }))
      i = j
    else
      if lib and (lib:match("^%d+%.$") or lib:match("^%d+%.%d+%.?$")) then
        -- **1.** ou **1.1** : numéro de question dans un cartouche.
        b.content[1] = pandoc.Span({ pandoc.Str((lib:gsub("%.$", ""))) }, { class = "num-question" })
      elseif lib and lib:match("^Exercice %d+") then
        b.content[1] = pandoc.Span({ b.content[1] }, { class = "titre-exercice" })
        retirer_espace(b)
      end
      sortie:insert(b)
      i = i + 1
    end
  end
  return sortie
end

----------------------------------------------------------------------------
-- Bouton PDF et surtitre des séances
----------------------------------------------------------------------------
local function bouton_pdf()
  local pdf = entree:gsub("%.md$", ".pdf")
  if pdf == entree then return nil end
  local f = io.open(pdf, "rb")
  if not f then return nil end
  local taille = f:seek("end")
  f:close()
  local nom = pdf:match("([^/\\]+)$")
  local libelle = nom:match("corrige%.pdf$") and "Corrigé en PDF" or "Version PDF à imprimer"
  return pandoc.RawBlock("html", string.format(
    '<p class="ligne-pdf"><a class="bouton-pdf" href="%s" type="application/pdf">%s' ..
    '<span class="bouton-pdf-texte"><strong>%s</strong><small>Format A4 · %d&nbsp;Ko</small></span></a></p>',
    nom, ICONE_PDF, libelle, math.max(1, math.floor(taille / 1024 + 0.5))))
end

local function surtitre()
  if not num_seance then return nil end
  local s
  for _, x in ipairs(calendrier().seances) do if x.num == num_seance then s = x end end
  if not s then return nil end
  local bloc = s.bloc ~= "" and s.bloc or "0"
  local nb = nom_bloc(bloc)
  local morceaux = { string.format('<span class="puce-bloc" title="%s" role="img" aria-label="%s">%s</span> Séance %s',
    echapper(nb), echapper(nb), bloc == "0" and "★" or bloc, s.num) }
  local point = ' <span aria-hidden="true">·</span> '
  local quand = s.fait and (point .. "le\u{A0}" .. cal.date_lisible(s.fait)) or html_quand(s, point)
  return pandoc.RawBlock("html", string.format('<p class="surtitre surtitre-seance bloc-%s">%s%s</p>', bloc,
    table.concat(morceaux), quand))
end

----------------------------------------------------------------------------
-- Pages Parcours et Ressources : le même en-tête que la page Séances (surtitre, grand titre,
-- une phrase d'introduction). Ressources : chaque lien devient une carte (nom, description, site).
----------------------------------------------------------------------------
local INTROS = {
  ["progression.md"] = "Cinq blocs, de A à E, à raison d’une séance par semaine jusqu’à l’épreuve du 21&nbsp;juin. Ici, le calendrier complet.",
  ["ressources.md"] = "Des sites sûrs pour t’entraîner entre deux séances, et les textes officiels de l’épreuve.",
  ["application.md"] = "Tes automatismes du jour, tes fiches et le compte à rebours sur ton iPhone. Voici comment l’installer.",
  ["autres-matieres.md"] = "Le français, la gestion, l’histoire-géo, l’EMC et les langues, de janvier à juin. Une première version, à ajuster ensemble.",
  ["rediger.md"] = "Au bac, le correcteur ne lit que ta copie. Voici comment y écrire tes réponses pour qu’il y trouve tous tes points.",
}

local function en_tete_page(h)
  local id = h.identifier ~= "" and (' id="' .. echapper(h.identifier) .. '"') or ""
  return pandoc.RawBlock("html", string.format(
    '<header class="accueil-hero accueil-hero-court en-tete-page"><p class="surtitre">Maths · bac STMG 2027</p>' ..
    '<h1 class="accueil-titre"%s>%s</h1><p class="accueil-intro">%s</p></header>',
    id, echapper(pandoc.utils.stringify(h.content)), INTROS[relatif] or ""))
end

-- Recherche du site : avant la première partie « ## », Quarto n'indexe que le premier élément de la
-- page et les paragraphes. La liste des épreuves (Parcours) et les cartes de liens (Ressources) qui
-- suivent l'en-tête reçoivent la classe qui les fait indexer quand même.
local CLASSE_INDEX = "quarto-include-in-search-index"
local function indexer_introduction(blocs)
  for i, b in ipairs(blocs) do
    if b.t == "Header" and b.level <= 2 and i > 1 then return end
    if b.t == "BulletList" or b.t == "OrderedList" then
      blocs[i] = pandoc.Div({ b }, { class = CLASSE_INDEX })
    elseif b.t == "RawBlock" and b.text:find('<ul class="cartes-liens">', 1, true) then
      b.text = b.text:gsub('<ul class="cartes%-liens">', '<ul class="cartes-liens ' .. CLASSE_INDEX .. '">', 1)
    end
  end
end

local function domaine(url)
  return (url:match("^https?://([^/]+)") or url):gsub("^www%.", "")
end

local function cartes_liens(liste)
  if not est_ressources then return nil end
  local cartes = {}
  for _, item in ipairs(liste.content) do
    local b = item[1]
    if #item ~= 1 or not b or not b.content or not b.content[1] or b.content[1].t ~= "Link" then return nil end
    local lien = b.content[1]
    local reste = pandoc.utils.stringify(pandoc.Inlines({ table.unpack(b.content, 2) }))
    reste = reste:gsub("^[%s\u{A0}]*:[%s\u{A0}]*", ""):gsub("^%l", string.upper)
    local pdf = lien.target:lower():match("%.pdf$") or lien.target:lower():match("/download$")
    table.insert(cartes, string.format(
      '<li class="carte-lien"><a class="carte-lien-nom" href="%s">%s</a>%s' ..
      '<p class="carte-lien-site"><i class="bi bi-box-arrow-up-right" aria-hidden="true"></i>%s%s</p></li>',
      echapper(lien.target), echapper(pandoc.utils.stringify(lien.content)),
      reste ~= "" and ('<p class="carte-lien-desc">' .. echapper(reste) .. "</p>") or "",
      echapper(domaine(lien.target)), pdf and ' <span class="carte-lien-pdf">PDF</span>' or ""))
  end
  return pandoc.RawBlock("html", '<ul class="cartes-liens">' .. table.concat(cartes) .. "</ul>")
end

return {
  {
    Math = habiller_math,
    Inlines = function(inl) return coller_etiquettes(coller_ponctuation(insecables(inl))) end,
    Header = habiller_titre,
    Para = function(p) return habiller_para_progression(p) or habiller_formule_bloc(p) end,
    OrderedList = habiller_liste,
    BulletList = est_ressources and cartes_liens or nil,
    Table = habiller_tableau,
    RawBlock = (est_accueil or est_page_seances or est_admin) and remplir or nil,
    Div = est_accueil and nettoyer_readme or nil,
  },
  {
    Pandoc = function(doc)
      local premier = doc.blocks[1]
      local a_un_titre = premier and premier.t == "Header" and premier.level == 1
      -- Sans titre explicite, Quarto prend le nom du fichier (« fiche ») : on le remplace.
      local nom_fichier = entree:match("([^/\\]+)%.[^.]+$")
      local titre_actuel = doc.meta.pagetitle and pandoc.utils.stringify(doc.meta.pagetitle)
      if a_un_titre and not doc.meta.title and (titre_actuel == nil or titre_actuel == nom_fichier) then
        -- « Test de positionnement – Maths » : le titre du site dit déjà « Maths ».
        doc.meta.pagetitle = pandoc.utils.stringify(premier.content):gsub("%s*–%s*Maths$", ""):gsub("%s*%-%s*Maths$", "")
      end
      if a_un_titre and INTROS[relatif] then doc.blocks[1] = en_tete_page(premier) end
      if INTROS[relatif] then indexer_introduction(doc.blocks) end
      if not (est_accueil or est_page_seances) then
        doc.blocks = pandoc.Blocks(habiller_fiche(doc.blocks))
      end
      local bouton = bouton_pdf()
      if bouton then table.insert(doc.blocks, a_un_titre and 2 or 1, bouton) end
      local sur = surtitre()
      if sur and a_un_titre then table.insert(doc.blocks, 1, sur) end
      return doc
    end,
  },
}
