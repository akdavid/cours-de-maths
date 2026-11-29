-- Filtre du site Quarto (pages HTML uniquement) :
-- 1. donne à chaque page le titre de son premier titre « # … » (onglet du navigateur, favoris) ;
-- 2. si un PDF du même nom est à côté de la page (fiche.md → fiche.pdf),
--    ajoute un lien « Version PDF à imprimer » juste sous ce titre.
function Pandoc(doc)
  if not quarto.doc.is_format("html") then
    return doc
  end
  local premier = doc.blocks[1]
  local a_un_titre = premier and premier.t == "Header" and premier.level == 1

  -- Sans titre explicite, Quarto prend le nom du fichier (« fiche ») : on le remplace.
  local entree = quarto.doc.input_file
  local nom_fichier = entree:match("([^/\\]+)%.[^.]+$")
  local titre_actuel = doc.meta.pagetitle and pandoc.utils.stringify(doc.meta.pagetitle)
  if a_un_titre and not doc.meta.title and (titre_actuel == nil or titre_actuel == nom_fichier) then
    doc.meta.pagetitle = pandoc.utils.stringify(premier.content)
  end

  local pdf = entree:gsub("%.md$", ".pdf")
  if pdf ~= entree then
    local f = io.open(pdf, "r")
    if f then
      f:close()
      local nom = pdf:match("([^/\\]+)$")
      local lien = pandoc.Para({ pandoc.Link({ pandoc.Str("Version PDF à imprimer") }, nom) })
      table.insert(doc.blocks, a_un_titre and 2 or 1, lien)
    end
  end
  return doc
end
