// Page admin (admin.qmd) : lit suivi.json dans le dépôt GitHub, le montre dans un formulaire et
// l'enregistre avec la clé du prof. L'enregistrement est un commit sur main : il relance
// .github/workflows/site.yml, et le site est à jour deux minutes plus tard.
// * La clé n'est jamais gardée par la page : seul le gestionnaire de mots de passe la retient.
// * Les changements non publiés restent dans le navigateur (localStorage), pour survivre à un rechargement.
// * Tout s'affiche par textContent ou value : aucun texte n'est interprété comme du HTML.
(function () {
  "use strict";
  var racine = document.querySelector(".admin");
  if (!racine) return;
  var DEPOT = racine.dataset.depot, BRANCHE = racine.dataset.branche, FICHIER = "suivi.json";
  var API = "https://api.github.com/repos/" + DEPOT + "/contents/" + FICHIER;
  var CLE_BROUILLON = "suivi-brouillon", CLE_INTERDITS = "suivi-mots-interdits";
  var q = function (s) { return racine.querySelector(s); };
  var form = q("[data-formulaire]"), etatPage = q("[data-etat-page]"), message = q("[data-message]");
  var publier = q("[data-publier]"), annuler = q("[data-annuler]"), cle = q("[data-cle]"), interdits = q("[data-interdits]");
  var seances = JSON.parse(document.getElementById("donnees-admin").textContent).seances;
  var enLigne = null, sha = null, suivi = null, toutes = false;

  // ---------- Outils
  function creer(tag, props) {
    var e = document.createElement(tag);
    Object.keys(props || {}).forEach(function (k) {
      if (k === "texte") e.textContent = props[k];
      else if (k in e) e[k] = props[k];
      else e.setAttribute(k, props[k]);
    });
    return e;
  }
  function lireLocal(k) { try { return localStorage.getItem(k); } catch (e) { return null; } }
  function ecrireLocal(k, v) { try { if (v === null) localStorage.removeItem(k); else localStorage.setItem(k, v); } catch (e) {} }
  function versBase64(t) {
    var o = new TextEncoder().encode(t), s = "";
    o.forEach(function (x) { s += String.fromCharCode(x); });
    return btoa(s);
  }
  function deBase64(b) {
    var s = atob(b.replace(/\s/g, "")), o = new Uint8Array(s.length);
    for (var i = 0; i < s.length; i++) o[i] = s.charCodeAt(i);
    return new TextDecoder().decode(o);
  }
  function sansAccent(t) { return t.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase(); }
  function dire(texte, genre) {
    message.textContent = texte;
    message.className = "admin-message" + (genre ? " est-" + genre : "");
    message.hidden = !texte;
  }

  // Le contenu, toujours complet et dans le même ordre : l'historique du dépôt reste lisible.
  function normaliser(x) {
    x = x || {};
    var ordre = {};
    seances.forEach(function (s) {
      var v = (x.seances || {})[s.num];
      if (!v || (v.etat !== "faite" && v.etat !== "moitie")) return;
      var o = { etat: v.etat };
      if (v.date) o.date = v.date;
      if (v.etat === "moitie" && v.reste && v.reste.trim()) o.reste = v.reste.trim();
      ordre[s.num] = o;
    });
    function lignes(l, garder) {
      return (l || []).filter(function (y) { return y && y.texte && y.texte.trim(); }).map(function (y) {
        var o = { texte: y.texte.trim().replace(/\s*\n\s*/g, " ") };
        garder(o, y);
        return o;
      });
    }
    return {
      version: 1,
      maj: x.maj || "",
      prochaine: { quand: ((x.prochaine || {}).quand || "").trim() },
      seances: ordre,
      a_faire: lignes(x.a_faire, function (o, y) { if (y.page) o.page = y.page; }),
      notes: lignes(x.notes, function () {}),
      demandes: lignes(x.demandes, function (o, y) { o.fait = y.fait === true; })
    };
  }
  function copie(x) { return JSON.parse(JSON.stringify(x)); }
  // Même contenu, sans compter l'heure d'enregistrement ?
  function memeContenu(a, b) {
    a = normaliser(a); b = normaliser(b);
    a.maj = b.maj = "";
    return JSON.stringify(a) === JSON.stringify(b);
  }

  // ---------- Affichage
  function change() {
    var modifie = !memeContenu(suivi, enLigne);
    annuler.hidden = !modifie;
    ecrireLocal(CLE_BROUILLON, modifie ? JSON.stringify({ sha: sha, suivi: suivi }) : null);
    etatPage.textContent = modifie ? "Tu as des changements non publiés." : "Tout ce qui est ici est publié.";
    etatPage.classList.toggle("est-modifie", modifie);
  }

  function ligneSeance(s) {
    var v = suivi.seances[s.num] || {}, li = creer("li", { className: "admin-seance" });
    var groupe = creer("fieldset"), details = creer("div", { className: "admin-seance-details" });
    groupe.appendChild(creer("legend", { texte: "Séance " + s.num + " · " + s.titre }));
    var choix = creer("div", { className: "admin-choix" });
    [["", "À faire"], ["moitie", "À moitié"], ["faite", "Faite"]].forEach(function (c) {
      var id = "s" + s.num + "-" + (c[0] || "rien");
      var r = creer("input", { type: "radio", name: "seance-" + s.num, id: id, value: c[0], checked: (v.etat || "") === c[0] });
      r.addEventListener("change", function () {
        if (c[0]) { suivi.seances[s.num] = suivi.seances[s.num] || {}; suivi.seances[s.num].etat = c[0]; }
        else delete suivi.seances[s.num];
        remplirDetails();
        change();
      });
      choix.appendChild(r);
      choix.appendChild(creer("label", { htmlFor: id, texte: c[1] }));
    });
    function remplirDetails() {
      var x = suivi.seances[s.num];
      details.textContent = "";
      details.hidden = !x;
      if (!x) return;
      var d = creer("input", { type: "date", id: "d" + s.num, value: x.date || "" });
      d.addEventListener("change", function () { if (d.value) x.date = d.value; else delete x.date; change(); });
      var bd = creer("div");
      bd.appendChild(creer("label", { htmlFor: "d" + s.num, texte: "Date (facultatif)" }));
      bd.appendChild(d);
      details.appendChild(bd);
      if (x.etat === "moitie") {
        var t = creer("input", { type: "text", id: "r" + s.num, value: x.reste || "", maxLength: 120, autocomplete: "off",
          placeholder: "les puissances de 10 (parties 5 à 7)" });
        t.addEventListener("input", function () { x.reste = t.value; change(); });
        var bt = creer("div", { className: "admin-large" });
        bt.appendChild(creer("label", { htmlFor: "r" + s.num, texte: "Ce qu’il reste à voir" }));
        bt.appendChild(t);
        details.appendChild(bt);
      }
    }
    remplirDetails();
    groupe.appendChild(choix);
    groupe.appendChild(details);
    li.appendChild(groupe);
    return li;
  }
  function afficherSeances() {
    var liste = q("[data-liste-seances]"), derniere = -1;
    liste.textContent = "";
    seances.forEach(function (s, i) { if (suivi.seances[s.num]) derniere = i; });
    // Les séances commencées et les deux suivantes ; le reste sur demande.
    seances.forEach(function (s, i) { if (toutes || i <= derniere + 2) liste.appendChild(ligneSeance(s)); });
    q("[data-toutes]").hidden = toutes || derniere + 3 >= seances.length;
  }

  var PAGES = [["", "Aucune page"], ["autres-matieres.html", "Autres matières"], ["rediger.html", "Rédiger comme au bac"],
    ["application.html", "Application iPhone"], ["ressources.html", "Ressources"]];
  seances.forEach(function (s) {
    (s.pages || []).forEach(function (p) { PAGES.push([p.href, "Séance " + s.num + " · " + p.nom]); });
  });
  var NOMS = { a_faire: "Consigne", notes: "Note", demandes: "Demande" };

  function afficherLignes(genre, focus) {
    var ul = q('[data-lignes="' + genre + '"]');
    ul.textContent = "";
    suivi[genre].forEach(function (x, i) {
      var li = creer("li"), nom = NOMS[genre] + " " + (i + 1);
      var t = creer("textarea", { value: x.texte || "", rows: 2, maxLength: 300, "aria-label": nom });
      function hauteur() { t.style.height = "auto"; t.style.height = (t.scrollHeight + 2) + "px"; }
      t.addEventListener("input", function () { x.texte = t.value; hauteur(); change(); });
      li.appendChild(t);
      var bas = creer("div", { className: "admin-ligne-bas" });
      if (genre === "a_faire") {
        var sel = creer("select", { "aria-label": nom + ", page à ouvrir" });
        var connue = PAGES.some(function (p) { return p[0] === (x.page || ""); });
        PAGES.concat(connue ? [] : [[x.page, x.page]]).forEach(function (p) { sel.appendChild(creer("option", { value: p[0], texte: p[1] })); });
        sel.value = x.page || "";
        sel.addEventListener("change", function () { if (sel.value) x.page = sel.value; else delete x.page; change(); });
        bas.appendChild(sel);
      }
      if (genre === "demandes") {
        var id = "demande-" + i, c = creer("input", { type: "checkbox", id: id, checked: x.fait === true });
        c.addEventListener("change", function () { x.fait = c.checked; change(); });
        var l = creer("label", { htmlFor: id, className: "admin-case" });
        l.appendChild(c);
        l.appendChild(document.createTextNode("C’est fait"));
        bas.appendChild(l);
      }
      var b = creer("button", { type: "button", className: "admin-retirer", texte: "Retirer", "aria-label": "Retirer : " + nom });
      b.addEventListener("click", function () { suivi[genre].splice(i, 1); afficherLignes(genre); change(); });
      bas.appendChild(b);
      li.appendChild(bas);
      ul.appendChild(li);
      hauteur();
      if (focus === i) t.focus();
    });
  }
  function toutAfficher() {
    form.hidden = false;
    afficherSeances();
    q("[data-quand-libre]").value = suivi.prochaine.quand;
    ["a_faire", "notes", "demandes"].forEach(function (g) { afficherLignes(g); });
    change();
  }

  // ---------- Chargement : la version du dépôt, sinon celle du site.
  function charger() {
    return fetch(API + "?ref=" + BRANCHE, { cache: "no-store", headers: { Accept: "application/vnd.github+json" } })
      .then(function (r) { if (!r.ok) throw new Error(String(r.status)); return r.json(); })
      .then(function (d) { sha = d.sha; return JSON.parse(deBase64(d.content)); })
      .catch(function () {
        sha = null;
        return fetch(FICHIER, { cache: "no-store" }).then(function (r) { if (!r.ok) throw new Error(); return r.json(); });
      })
      .then(function (x) {
        enLigne = normaliser(x);
        suivi = copie(enLigne);
        var b = null;
        try { b = JSON.parse(lireLocal(CLE_BROUILLON) || "null"); } catch (e) {}
        if (b && b.suivi && b.sha === sha) suivi = normaliser(b.suivi);
        else if (b) dire("Le suivi a changé depuis un autre appareil. Tes changements non publiés d’ici ont été abandonnés.", "alerte");
        toutAfficher();
      })
      .catch(function () { etatPage.textContent = "Impossible de charger le suivi. Vérifie ta connexion, puis recharge la page."; });
  }

  // ---------- Publication
  function motInterdit(x) {
    var tout = " " + sansAccent(JSON.stringify(x)).replace(/[^a-z0-9]+/g, " ") + " ";
    return interdits.value.split(",").map(function (m) { return m.trim(); }).filter(function (m) {
      var n = sansAccent(m).replace(/[^a-z0-9]+/g, " ").trim();
      return n && tout.indexOf(" " + n + " ") >= 0;
    })[0];
  }
  var ERREURS = {
    401: "GitHub refuse cette clé : elle est fausse ou expirée. Crée-en une nouvelle.",
    403: "Cette clé n’a pas le droit d’écrire dans le dépôt. Il lui faut « Contents : Read and write ».",
    404: "Cette clé ne voit pas le dépôt. À sa création, choisis cours-de-maths dans « Repository access ».",
    409: "Le suivi a changé depuis un autre appareil. Copie ce que tu viens d’écrire, puis recharge la page.",
    422: "Le suivi a changé depuis un autre appareil. Copie ce que tu viens d’écrire, puis recharge la page."
  };
  function attendreEnLigne(maj, essais) {
    if (!essais) { dire("C’est enregistré, mais le site n’est pas encore à jour. Regarde l’onglet Actions du dépôt sur GitHub.", "alerte"); return; }
    setTimeout(function () {
      fetch(FICHIER + "?t=" + Date.now(), { cache: "no-store" }).then(function (r) { return r.json(); })
        .then(function (x) { if (x.maj === maj) dire("C’est en ligne.", "ok"); else attendreEnLigne(maj, essais - 1); })
        .catch(function () { attendreEnLigne(maj, essais - 1); });
    }, 10000);
  }
  form.addEventListener("submit", function (ev) {
    ev.preventDefault();
    var envoi = normaliser(suivi), jeton = cle.value.trim();
    if (!interdits.value.trim()) { dire("Écris d’abord les mots à ne jamais publier, au moins son prénom.", "erreur"); interdits.focus(); return; }
    ecrireLocal(CLE_INTERDITS, interdits.value);
    var mot = motInterdit(envoi);
    if (mot) { dire("Un de tes textes contient « " + mot + " ». Remplace-le par « tu » ou « l’élève », puis publie.", "erreur"); return; }
    if (memeContenu(envoi, enLigne)) { dire("Rien de nouveau à publier."); return; }
    if (!jeton) { dire("Colle ta clé GitHub pour publier.", "erreur"); cle.focus(); return; }
    envoi.maj = new Date().toISOString();
    var corps = { message: "Suivi des séances mis à jour depuis la page admin", branch: BRANCHE,
      content: versBase64(JSON.stringify(envoi, null, 2) + "\n") };
    if (sha) corps.sha = sha;
    publier.disabled = true;
    dire("Enregistrement…");
    fetch(API, { method: "PUT", body: JSON.stringify(corps), headers: { Accept: "application/vnd.github+json",
      Authorization: "Bearer " + jeton, "Content-Type": "application/json", "X-GitHub-Api-Version": "2022-11-28" } })
      .then(function (r) {
        if (!r.ok) throw new Error(ERREURS[r.status] || "GitHub a répondu par une erreur (" + r.status + "). Réessaie dans un instant.");
        return r.json();
      })
      .then(function (d) {
        sha = d.content.sha;
        enLigne = envoi;
        suivi = copie(envoi);
        toutAfficher();
        dire("Enregistré. Le site se met à jour, compte environ deux minutes.", "ok");
        // Chrome et Edge : propose de retenir la clé. Safari le propose de lui-même.
        if (window.PasswordCredential) navigator.credentials.store(new window.PasswordCredential({ id: "cours-de-maths", password: jeton })).catch(function () {});
        attendreEnLigne(envoi.maj, 36);
      })
      .catch(function (e) { dire(e instanceof TypeError ? "Pas de connexion à GitHub. Tes changements restent sur cet appareil." : e.message, "erreur"); })
      .then(function () { publier.disabled = false; });
  });

  // ---------- Boutons
  q("[data-toutes]").addEventListener("click", function () { toutes = true; afficherSeances(); });
  q("[data-quand-libre]").addEventListener("input", function (e) { suivi.prochaine.quand = e.target.value; change(); });
  racine.querySelectorAll("[data-ajouter]").forEach(function (b) {
    b.addEventListener("click", function () {
      var g = b.dataset.ajouter;
      suivi[g].push({ texte: "" });
      afficherLignes(g, suivi[g].length - 1);
    });
  });
  annuler.addEventListener("click", function () { suivi = copie(enLigne); dire(""); toutAfficher(); });
  interdits.value = lireLocal(CLE_INTERDITS) || "";
  // Formulaire de GitHub prérempli : nom, durée (jusqu'après l'épreuve du 21 juin) et droit d'écriture.
  q("[data-lien-cle]").href = "https://github.com/settings/personal-access-tokens/new?" + new URLSearchParams({
    name: "Page admin du cours de maths", description: "Écrit suivi.json depuis la page admin du site.",
    target_name: DEPOT.split("/")[0], expires_in: "210", contents: "write" });
  charger();
})();
