-- Transforme le commentaire HTML <!-- saut de page --> en saut de page dans le PDF.
-- Sur GitHub, le commentaire reste invisible.
function RawBlock(el)
  if el.format == "html" and el.text:match("^<!%-%-%s*saut de page%s*%-%->$") then
    return pandoc.RawBlock("latex", "\\newpage")
  end
end
