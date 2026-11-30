-- Après le rendu (post-render dans _quarto.yml) : rend lisibles les extraits de la recherche du site.
-- Quarto indexe le texte brut des pages : les formules y restent en LaTeX (« \(\dfrac{3}{4}\) ») et
-- les pastilles décoratives s'y mêlent aux titres (« A Séance 03 », « 4 Fractions … 15 min »).
-- On réécrit _site/search.json : « 3/4 », « 10⁻³ », « 4. Fractions : exercices guidés ».
-- Rien d'autre n'est modifié ; les pages et les PDF restent tels quels.
local dossier = os.getenv("QUARTO_PROJECT_OUTPUT_DIR") or "_site"
local chemin = pandoc.path.join({ dossier, "search.json" })

local f = io.open(chemin, "r")
if not f then return end
local brut = f:read("a")
f:close()

local SYMBOLES = {
  times = "×", div = "÷", cdot = "·", leq = "≤", le = "≤", geq = "≥", ge = "≥", neq = "≠", ne = "≠",
  approx = "≈", infty = "∞", ldots = "…", dots = "…", cdots = "…", pi = "π", quad = " ", qquad = " ",
  percent = "%", euro = "€", left = "", right = "", displaystyle = "", textstyle = "", mathrm = "",
}
local EXPOSANTS = { ["0"] = "⁰", ["1"] = "¹", ["2"] = "²", ["3"] = "³", ["4"] = "⁴", ["5"] = "⁵",
  ["6"] = "⁶", ["7"] = "⁷", ["8"] = "⁸", ["9"] = "⁹", ["-"] = "⁻", ["n"] = "ⁿ" }

local function sans_accolades(s)
  return (s:gsub("^{(.*)}$", "%1"))
end

local function exposant(s)
  s = sans_accolades(s)
  local res = {}
  for c in s:gmatch(".") do
    if not EXPOSANTS[c] then return "^(" .. s .. ")" end
    table.insert(res, EXPOSANTS[c])
  end
  return table.concat(res)
end

local function groupe(s)
  s = sans_accolades(s)
  return s:find("[%s%+%-=]") and ("(" .. s .. ")") or s
end

local function formule(tex)
  local t = tex
  t = t:gsub("\\text%s*(%b{})", sans_accolades)
  t = t:gsub("\\[dt]?frac%s*(%b{})%s*(%b{})", function(a, b) return groupe(a) .. "/" .. groupe(b) end)
  t = t:gsub("\\[dt]?frac%s*(%d)(%d)", "%1/%2")
  t = t:gsub("{,}", ",")
  t = t:gsub("\\,", " ")
  t = t:gsub("\\%%", "%%")
  t = t:gsub("%^(%b{})", exposant)
  t = t:gsub("%^([%w%-])", exposant)
  t = t:gsub("\\(%a+)", function(nom) return SYMBOLES[nom] or "" end)
  t = t:gsub("[{}]", "")
  t = t:gsub("%s+", " ")
  return (t:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function texte(s)
  if type(s) ~= "string" then return s end
  s = s:gsub("\\%((.-)\\%)", formule)
  s = s:gsub("\\%[(.-)\\%]", formule)
  return s
end

-- « 4 Fractions : exercices guidés 15 min » → « 4. Fractions : exercices guidés »
local function titre_section(s)
  if type(s) ~= "string" or s == "" then return s end
  s = s:gsub("[%s\u{A0}]+%d+[%s\u{A0}]*min$", "")
  s = s:gsub("^(%d+)%s+", "%1. ")
  return s
end

-- Espaces insécables (« 21 juin », « 8 h ») et suites de blancs : une espace ordinaire, sinon une
-- recherche tapée au clavier, « 21 juin », ne trouve rien.
local function espaces(s)
  if type(s) ~= "string" then return s end
  s = s:gsub("\u{A0}", " "):gsub("\u{202F}", " "):gsub("%s%s+", " ")
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local entrees = pandoc.json.decode(brut, false)
for _, e in ipairs(entrees) do
  local avant = e.section
  e.title = texte(e.title)
  -- L'accueil a pour premier titre « Cap sur le 21 juin. » : dans les résultats, on veut « Accueil ».
  if type(e.href) == "string" and e.href:match("^index%.html") then e.title = "Accueil" end
  e.section = titre_section(texte(e.section))
  if type(e.text) == "string" then
    local t = texte(e.text)
    -- Le texte d'une section commence par son titre : même nettoyage.
    if type(avant) == "string" and avant ~= "" then
      local debut = texte(avant)
      if t:sub(1, #debut) == debut then t = e.section .. t:sub(#debut + 1) end
    end
    -- Surtitre des fiches : « A Séance 03 · … » → « Séance 03 · … » (la lettre est la pastille du bloc).
    t = t:gsub("^%u%s+(Séance %d)", "%1"):gsub("^★%s+(Séance %d)", "%1")
    -- Surtitre des pages Accueil, Séances, Parcours et Ressources, collé au texte qui suit.
    t = t:gsub("^Maths · bac STMG 2027%s*", "")
    e.text = t
  end
  e.title, e.section, e.text = espaces(e.title), espaces(e.section), espaces(e.text)
end

local sortie = io.open(chemin, "w")
sortie:write(pandoc.json.encode(entrees))
sortie:close()
