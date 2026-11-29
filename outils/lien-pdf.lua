-- Site Quarto : si une page a un PDF du même nom à côté d'elle (fiche.md → fiche.pdf),
-- ajoute un lien « Version PDF à imprimer » juste sous le titre de la page.
function Pandoc(doc)
  if not quarto.doc.is_format("html") then
    return doc
  end
  local entree = quarto.doc.input_file
  local pdf = entree:gsub("%.md$", ".pdf")
  if pdf == entree then
    return doc
  end
  local f = io.open(pdf, "r")
  if not f then
    return doc
  end
  f:close()
  local nom = pdf:match("([^/\\]+)$")
  local lien = pandoc.Para({ pandoc.Link({ pandoc.Str("Version PDF à imprimer") }, nom) })
  local position = 1
  if doc.blocks[1] and doc.blocks[1].t == "Header" then
    position = 2
  end
  table.insert(doc.blocks, position, lien)
  return doc
end
