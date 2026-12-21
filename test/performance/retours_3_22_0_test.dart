// PERFORMANCE — point de caisse (3.22.0), données FICTIVES, faux serveur en mémoire, notifications et réveils simulés :
//  - lecture d'un grand récap de caisse (40 caissiers × 8 modes) et texte de la notification ;
//  - réveil complet (lecture + notification) : UNE requête (POST /caisse/fetch-tickez), rien d'autre ; sans session :
//    AUCUNE requête ;
//  - planification de 12 heures ;
//  - ouverture des réglages du point de caisse ;
//  - lancement de l'application sans point de caisse réglé : aucun appel aux notifications ni aux réveils.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_app/donnees/recap_caisse_donnees.dart';
import 'package:prestige_app/point_caisse/point_caisse.dart';
import 'package:prestige_app/point_caisse/point_caisse_textes.dart';
import 'package:prestige_app/point_caisse/reglages_point_caisse.dart';
import 'package:prestige_app/point_caisse/reglages_point_caisse_screen.dart';
import 'package:prestige_app/services/api_service.dart';

import '../support/application.dart';
import '../support/faux_serveur_prestige.dart';
import '../support/grandes_donnees.dart';
import '../support/performance.dart';
import '../support/point_caisse_tests.dart';
import '../support/polices.dart';

final serveur = FauxServeurPrestige();

const douze = ReglagesPointCaisse(actif: true, heures: [
  HeurePoint(8, 0), HeurePoint(9, 0), HeurePoint(10, 0), HeurePoint(11, 0), HeurePoint(12, 0), HeurePoint(13, 0), //
  HeurePoint(14, 0), HeurePoint(15, 0), HeurePoint(16, 0), HeurePoint(17, 0), HeurePoint(18, 0), HeurePoint(19, 0),
]);

void main() {
  setUpAll(() async {
    await chargerPolicesReelles();
    await serveur.demarrer();
  });
  tearDownAll(serveur.arreter);
  setUp(() {
    brancherEnMemoire(serveur);
    simulerTelephone();
    PointCaisse.horloge = () => DateTime(2026, 12, 21, 12, 0, 2);
  });
  tearDown(oublierSimulation);

  test('lecture d\'un grand récap de caisse (40 caissiers × 8 modes) et texte de la notification', () {
    final brut = GrandesDonnees.ticketZ();
    final sw = Stopwatch()..start();
    late String texte;
    for (var i = 0; i < 20; i++) {
      texte = TextesPointCaisse.texte(ChiffresPointCaisse.depuis(RecapCaisse.lire(brut)));
    }
    sw.stop();
    expect(texte, '658 900 F');
    mesurer('Point de caisse — lecture d\'un récap de 40 caissiers et texte (moyenne)', sw.elapsedMicroseconds / 1000 / 20, seuil: 20, unite: 'ms');
  });

  test('réveil complet : une seule requête (POST /caisse/fetch-tickez) ; sans session : aucune', () async {
    serveur.quand('/caisse/fetch-tickez', ReponseFausse.json(ticketZFictif(ventes: 87)), methode: 'POST');
    telephonePointCaisse(serveur, reglages: douze);
    final sw = Stopwatch()..start();
    final reveil = await compter(serveur, () => PointCaisse.executer(PointCaisse.idBase + 4, PointCaisse.parametres(const HeurePoint(12, 0), DateTime(2026, 12, 21, 12))));
    sw.stop();
    expect(plateforme.affichees.single.texte, '1 234 500 F, 87 ventes');
    mesurer('Requêtes — réveil du point de caisse', reveil.length, seuil: 1, unite: 'requêtes', detail: detailRequetes(reveil));
    expect(reveil.single.chemin, '/caisse/fetch-tickez');
    mesurer('Point de caisse — réveil complet (lecture + notification, serveur en mémoire)', sw.elapsedMicroseconds / 1000, seuil: 1000, unite: 'ms');

    telephonePointCaisse(serveur, cookie: null, reglages: douze);
    final sansSession = await compter(serveur, () => PointCaisse.executer(PointCaisse.idBase + 4, PointCaisse.parametres(const HeurePoint(12, 0), DateTime(2026, 12, 21, 12))));
    mesurer('Requêtes — réveil du point de caisse sans session', sansSession.length, seuil: 0, unite: 'requêtes', detail: detailRequetes(sansSession));
  });

  test('planification de 12 heures (réveils Android)', () async {
    final sw = Stopwatch()..start();
    final e = await PointCaisse.synchroniser(reglages: douze);
    sw.stop();
    expect(e.planifiees, 12);
    mesurer('Point de caisse — planification de 12 heures', sw.elapsedMicroseconds / 1000, seuil: 200, unite: 'ms');
    expect(serveur.requetes, isEmpty);
  });

  testWidgets('ouverture des réglages du point de caisse ; lancement sans réglage : aucun appel', (tester) async {
    preparerTelephone(serveur, nouvelle: true);
    ApiService.client = serveur.clientMemoire();
    final ms = await ouvrirEcran(tester, serveur, const ReglagesPointCaisseScreen(), pret: find.byKey(const Key('point_caisse_actif')));
    mesurer('Point de caisse — ouverture des réglages', ms, seuil: Seuils.ouvertureListeMs, unite: 'ms');
    mesurer('Point de caisse — appels aux notifications et réveils au lancement (jamais réglé)', alarmes.appels + plateforme.appels,
        seuil: 0, unite: 'appels');
    await fermerApplication(tester);
  });
}
