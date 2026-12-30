import Foundation
import PDFKit
import Testing
import UIKit
@testable import CoursDeMaths

@MainActor
struct EspaceProfTests {
    private static let liste = Data(#"[{"name":"seance-03-2026-12-20-181500.pdf"},{"name":"notes.md"},{"name":"seance-04-2027-01-06-190000.pdf"}]"#.utf8)
    private static let depot = Data(#"{"permissions":{"push":true}}"#.utf8)

    private func image(_ l: CGFloat, _ h: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: l, height: h), format: format).image { c in
            UIColor.white.setFill()
            c.fill(CGRect(x: 0, y: 0, width: l, height: h))
            for i in 0..<200 {
                UIColor(hue: CGFloat(i) / 200, saturation: 0.6, brightness: 0.5, alpha: 1).setStroke()
                c.cgContext.stroke(CGRect(x: CGFloat(i * 37 % Int(l)), y: CGFloat(i * 91 % Int(h)), width: 180, height: 60))
            }
        }
    }

    private func espace(_ reponses: [ChargeurFactice.Reponse], cle: String? = "abc", dossiers: Dossiers,
                        jour: String = "2027-01-06") -> (EspaceProf, ChargeurFactice, CoffreMemoire) {
        let chargeur = ChargeurFactice(reponses), coffre = CoffreMemoire(cle)
        return (EspaceProf(coffre: coffre, chargeur: chargeur, dossiers: dossiers, horloge: HorlogeFixe(jour: jour, heure: 18, minute: 5)),
                chargeur, coffre)
    }

    @Test func nomDesCopies() throws {
        let c = CopieScannee(seance: 4, date: D.iso("2027-01-06T17:05:09Z"))
        #expect(c.nomFichier == "seance-04-2027-01-06-180509.pdf")
        #expect(c.moment == "Mercredi 6 janvier, 18\u{00A0}h\u{00A0}05")
        #expect(CopieScannee(nomFichier: c.nomFichier) == c)
        for faux in ["seance-04-guide.pdf", "seance-04-2027-13-06-180509.pdf", "../seance-04-2027-01-06-180509.pdf", "x.pdf"] {
            #expect(CopieScannee(nomFichier: faux) == nil)
        }
        #expect(DepotProf.copies(Self.liste).map(\.seance) == [4, 3])
    }

    @Test func requetes() throws {
        #expect(DepotProf.nettoyer("  github_pat_11AB_c-9\n") == "github_pat_11AB_c-9")
        #expect(DepotProf.nettoyer("deux mots") == nil && DepotProf.nettoyer(" ") == nil)
        let c = CopieScannee(seance: 4, date: D.iso("2027-01-06T17:05:09Z"))
        let r = try DepotProf.requeteEnvoi(c, pdf: Data("%PDF".utf8), cle: "abc")
        #expect(r.url?.absoluteString == "https://api.github.com/repos/akdavid/cours-de-maths-prof/contents/copies/seance-04-2027-01-06-180509.pdf")
        #expect(r.httpMethod == "PUT" && r.value(forHTTPHeaderField: "Authorization") == "Bearer abc")
        let corps = try JSONDecoder().decode([String: String].self, from: try #require(r.httpBody))
        #expect(corps["content"] == "JVBERg==" && corps["branch"] == "main")
        #expect(DepotProf.peutEcrire(Data("{}".utf8)) && !DepotProf.peutEcrire(Data(#"{"permissions":{"push":false}}"#.utf8)))
    }

    /// Le vrai trousseau, sous un nom à part.
    @Test func trousseau() {
        let t = Trousseau(service: "espace-prof-tests")
        t.oublier()
        #expect(t.lire() == nil)
        #expect(t.garder("premiere") && t.garder("seconde") && t.lire() == "seconde")
        #expect(Trousseau(service: "autre-tests").lire() == nil)
        t.oublier()
        #expect(t.lire() == nil)
    }

    @Test func pdfLeger() throws {
        let grande = try #require(CopiePDF.page(image(3000, 4000)))
        #expect(UIImage(data: grande)?.size == CGSize(width: 1650, height: 2200))
        let photo = try #require(image(3000, 4000).jpegData(compressionQuality: 0.95))
        let reduite = try #require(CopiePDF.page(photo))
        #expect(UIImage(data: reduite)?.size == CGSize(width: 1650, height: 2200))
        #expect(CopiePDF.page(Data("pas une image".utf8)) == nil)
        let pdf = try #require(CopiePDF.assembler([grande, reduite]))
        let document = try #require(PDFDocument(data: pdf))
        #expect(document.pageCount == 2)
        #expect(abs((document.page(at: 0)?.bounds(for: .mediaBox).height ?? 0) - 793.3) < 1)
        // Les JPEG entrent tels quels : pas de copie décompressée (plus de 10 Mo par page).
        #expect(pdf.count < (grande.count + reduite.count) * 11 / 10 + 20_000)
        #expect(CopiePDF.assembler([]) == nil && CopiePDF.assembler([grande, Data("x".utf8)]) == nil)
    }

    @Test func connexion() async {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let (e, chargeur, coffre) = espace([.statut(401), .statut(404), .ok(Data(#"{"permissions":{"push":false}}"#.utf8)),
                                            .erreur(URLError(.notConnectedToInternet)), .ok(Self.depot)], cle: nil, dossiers: tmp.dossiers)
        #expect(!e.connecte)
        await e.connecter("deux mots")
        #expect(await chargeur.appels == 0 && e.erreur == DepotProf.Erreur.cleRefusee.texte)
        for attendue in [DepotProf.Erreur.cleRefusee, .depotInvisible, .lectureSeule, .horsConnexion] {
            await e.connecter("abc")
            #expect(!e.connecte && e.erreur == attendue.texte && coffre.lire() == nil)
        }
        await e.connecter(" abc\n")
        #expect(e.connecte && e.erreur == nil && coffre.lire() == "abc")
        e.deconnecter()
        #expect(!e.connecte && coffre.lire() == nil)
    }

    @Test func envoiPuisListe() async {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let (e, chargeur, _) = espace([.statut(201), .ok(Self.liste)], dossiers: tmp.dossiers)
        await e.ajouter(seance: 4, nombre: 2) { _ in CopiePDF.page(image(400, 600)) }
        #expect(e.enAttente.isEmpty && e.erreur == nil && !e.preparation && e.envoiEnCours == nil)
        #expect(e.envoyees?.map(\.nomFichier) == ["seance-04-2027-01-06-180500.pdf"])
        #expect(await chargeur.derniereRequete?.httpMethod == "PUT")
        await e.actualiser()
        #expect(e.envoyees?.map(\.seance) == [4, 3])
    }

    /// Sans réseau, la copie reste sur l'iPhone, même après une fermeture de l'app, et part ensuite.
    @Test func copieGardeeSansReseau() async {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let (e, _, _) = espace([.erreur(URLError(.notConnectedToInternet))], dossiers: tmp.dossiers)
        await e.ajouter(seance: 4, nombre: 1) { _ in CopiePDF.page(image(400, 600)) }
        #expect(e.enAttente.count == 1 && e.erreur == DepotProf.Erreur.horsConnexion.texte && e.connecte)
        let (e2, _, _) = espace([.statut(201), .ok(Data("[]".utf8))], dossiers: tmp.dossiers)
        #expect(e2.enAttente.count == 1)
        await e2.actualiser()
        #expect(e2.enAttente.isEmpty && e2.erreur == nil)
    }

    /// Clé expirée au moment de l'envoi : retour à la connexion, la copie attend.
    @Test func cleExpiree() async {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let (e, _, coffre) = espace([.statut(401)], dossiers: tmp.dossiers)
        await e.ajouter(seance: 4, nombre: 1) { _ in CopiePDF.page(image(400, 600)) }
        #expect(!e.connecte && coffre.lire() == nil && e.enAttente.count == 1 && e.erreur == DepotProf.Erreur.cleRefusee.texte)
    }

    /// GitHub avait reçu la copie, mais pas l'iPhone sa réponse : elle n'est effacée que si elle y est bien.
    @Test func dejaRecue() async {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let la = Data(#"[{"name":"seance-04-2027-01-06-180500.pdf"}]"#.utf8)
        let (e, _, _) = espace([.statut(422), .ok(Data("[]".utf8)), .statut(422), .ok(la)], dossiers: tmp.dossiers)
        await e.ajouter(seance: 4, nombre: 1) { _ in CopiePDF.page(image(400, 600)) }
        #expect(e.enAttente.count == 1 && e.erreur != nil)
        await e.envoyerTout()
        #expect(e.enAttente.isEmpty && e.erreur == nil && e.envoyees?.count == 1)
    }

    @Test func pageIllisible() async {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let (e, chargeur, _) = espace([], dossiers: tmp.dossiers)
        await e.ajouter(seance: 4, nombre: 2) { i in i == 0 ? CopiePDF.page(image(400, 600)) : nil }
        #expect(e.enAttente.isEmpty && e.erreur != nil && !e.preparation)
        #expect(await chargeur.appels == 0)
    }

    @Test func suppressionAvantEnvoi() async throws {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let (e, _, _) = espace([.erreur(URLError(.timedOut))], dossiers: tmp.dossiers)
        await e.ajouter(seance: 4, nombre: 1) { _ in CopiePDF.page(image(400, 600)) }
        e.supprimer(try #require(e.enAttente.first))
        #expect(e.enAttente.isEmpty)
    }
}
