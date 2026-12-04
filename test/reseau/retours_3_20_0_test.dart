// RÉSEAU — « Ressources humaines › Congés et absences » (3.20.0), faux serveur « en mémoire » en temps simulé,
// données fictives :
//  - serveur qui répond en 8 s : « Lecture des congés et absences… » visible, aucune erreur, aucune relance ;
//  - aucune réponse : message « trop de temps » au délai de l'application, Réessayer relit ;
//  - serveur coupé : « Serveur injoignable » (jamais « aucune demande » ni « version plus récente »), Réessayer ;
//  - décision envoyée à un serveur coupé : message sous la demande, rien n'est perdu ; retour pendant l'attente : écran
//    fermé sans erreur.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_app/nouvelle_interface/vague4/ressources_humaines_vague4.dart';
import 'package:prestige_app/services/api_service.dart';

import '../support/donnees_3_20_0.dart';
import '../support/faux_serveur_prestige.dart';
import '../support/nouvelle_interface.dart';
import '../support/performance.dart';
import '../support/polices.dart';
import '../support/reseau.dart';

final serveur = FauxServeurPrestige();

Finder cle(String k) => find.byKey(Key(k));

void telephone(WidgetTester tester) {
  tester.view.devicePixelRatio = 2.625;
  tester.view.physicalSize = const Size(411 * 2.625, 891 * 2.625);
  addTearDown(tester.view.reset);
}

Future<void> laisser(WidgetTester tester, [int dixiemes = 30]) async {
  for (var i = 0; i < dixiemes; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

const ecran = RessourcesHumainesScreen(initial: 1);
final id = Donnees3200.enAttente.first;

void main() {
  setUpAll(() async {
    await chargerPolicesReelles();
    await serveur.demarrer();
  });
  tearDownAll(serveur.arreter);
  setUp(() {
    brancherEnMemoire(serveur);
    preparerNouvelle(serveur);
  });

  testWidgets('réponse en 8 s : attente visible, aucune erreur, aucune relance', (tester) async {
    telephone(tester);
    serveur.route('/rh/absences', (r) {
      return ReponseFausse.json(Donnees3200.absences(r.parametres['du'], r.parametres['au'], r.parametres['statut']))
          .apres(const Duration(seconds: 8));
    }, methode: 'GET');
    await ouvrirDepuisAccueil(tester, serveur, ecran);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Lecture des congés et absences…'), findsOneWidget);
    await attendreServeurLent(tester, const Duration(seconds: 8), 'Congés et absences', deja: const Duration(milliseconds: 300));
    expect(cle('rh_attente_$id'), findsOneWidget);
    expect(serveur.recues('/rh/absences'), hasLength(2), reason: 'aucune relance');
    await fermerApplication(tester);
  });

  testWidgets('aucune réponse : « trop de temps » au délai, Réessayer relit', (tester) async {
    telephone(tester);
    serveur.quand('/rh/absences', ReponseFausse.sansReponse(), methode: 'GET');
    await ouvrirDepuisAccueil(tester, serveur, ecran);
    await attendreServeurLent(tester, const Duration(seconds: 44), 'Congés (sans réponse)', attente: find.text('Lecture des congés et absences…'));
    await laisser(tester, 30);
    expect(find.text(ApiLoadException.messageDelai), findsOneWidget);
    expect(cle('rh_attente_vide'), findsNothing);
    serveur.installerRoutesParDefaut();
    await tester.tap(cle('bouton_reessayer'));
    await laisser(tester);
    expect(cle('rh_attente_$id'), findsOneWidget);
    await fermerApplication(tester);
  });

  testWidgets('serveur coupé : « Serveur injoignable », jamais « aucune demande » ; retour → Réessayer', (tester) async {
    telephone(tester);
    serveur.coupe = true;
    await ouvrirDepuisAccueil(tester, serveur, ecran);
    await laisser(tester);
    expect(cle('erreur_reseau'), findsOneWidget);
    expect(cle('rh_attente_vide'), findsNothing);
    expect(cle('rh_route_absente'), findsNothing);
    serveur.coupe = false;
    await tester.tap(cle('bouton_reessayer'));
    await laisser(tester);
    expect(cle('rh_attente_$id'), findsOneWidget);
    await fermerApplication(tester);
  });

  testWidgets('décision vers un serveur coupé : message sous la demande, la demande reste à valider', (tester) async {
    telephone(tester);
    await ouvrirDepuisAccueil(tester, serveur, ecran);
    await laisser(tester);
    await tester.ensureVisible(cle('rh_valider_$id'));
    await tester.tap(cle('rh_valider_$id'));
    await laisser(tester, 3);
    serveur.coupe = true;
    await tester.tap(cle('rh_valider_$id'));
    await laisser(tester);
    expect(cle('rh_refus_$id'), findsOneWidget);
    expect(cle('rh_attente_$id'), findsOneWidget);
    expect(cle('rh_valider_$id'), findsOneWidget);
    serveur.coupe = false;
    await fermerApplication(tester);
  });

  testWidgets('retour pendant l\'attente : écran fermé sans erreur', (tester) async {
    telephone(tester);
    serveur.route('/rh/absences', (r) {
      return ReponseFausse.json(Donnees3200.absences(r.parametres['du'], r.parametres['au'], r.parametres['statut']))
          .apres(const Duration(seconds: 8));
    }, methode: 'GET');
    await ouvrirDepuisAccueil(tester, serveur, ecran);
    await laisser(tester, 20);
    await retourTelephone(tester);
    expect(find.byType(RessourcesHumainesScreen), findsNothing);
    await laisser(tester, 100);
    expect(tester.takeException(), isNull);
    await fermerApplication(tester);
  });
}
