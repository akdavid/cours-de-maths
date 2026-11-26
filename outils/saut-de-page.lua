-- Commentaires HTML de mise en page, transformés pour le PDF.
-- Sur GitHub, ces commentaires restent invisibles.
--
--   <!-- saut de page -->   force un saut de page.
--   <!-- espace 3cm -->     laisse 3 cm vides pour répondre (2,5cm ou 2.5cm marchent aussi).
--                          Placé juste après une question, l'espace reste sur la même page qu'elle.
function RawBlock(el)
  if el.format ~= "html" then
    return nil
  end
  if el.text:match("^<!%-%-%s*saut de page%s*%-%->$") then
    return pandoc.RawBlock("latex", "\\newpage")
  end
  local taille = el.text:match("^<!%-%-%s*espace%s+([%d,%.]+)%s*cm%s*%-%->$")
  if taille then
    taille = taille:gsub(",", ".")
    -- \nopagebreak : pas de coupure entre la question et son espace.
    -- \penalty0 : coupure permise juste après l'espace.
    return pandoc.RawBlock("latex", "\\nopagebreak\\vspace{" .. taille .. "cm}\\penalty0")
  end
end
