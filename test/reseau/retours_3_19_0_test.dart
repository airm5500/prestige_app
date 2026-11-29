// RÉSEAU — « Évolution du CA par mois » (3.19.0), faux serveur « en mémoire » en temps simulé, données fictives.
// Sur une grosse base (appaul), le calcul du serveur prend environ 5 s à froid (relevé du serveur, 28/10) :
//  - serveur qui répond en 8 s (N-1) et 25 s (N-2 des 3 ans) : attente visible à chaque pas, aucun message d'erreur,
//    UNE requête par année (aucune relance), résultat affiché ;
//  - aucune réponse : message « trop de temps » au délai de l'application (45 s), Réessayer relit ;
//  - serveur coupé : « Serveur injoignable », jamais « route absente » ni « aucune vente », Réessayer au retour ;
//  - retour pendant l'attente : écran fermé sans erreur ; la lecture abandonnée n'est pas gardée (réouverture : relue).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_app/nouvelle_interface/vague4/ca_mensuel_vague4.dart';
import 'package:prestige_app/nouvelle_interface/vague4/donnees_ca_mensuel.dart';
import 'package:prestige_app/services/api_service.dart';

import '../support/donnees_3_19_0.dart';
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

List<String> annees() => [for (final r in serveur.recues(ApiCaMensuel.route)) r.parametres['annee']!];

Future<void> laisser(WidgetTester tester, [int dixiemes = 30]) async {
  for (var i = 0; i < dixiemes; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void lent(Duration Function(String annee) delai) => serveur.route(ApiCaMensuel.route, (r) {
      final a = r.parametres['annee'] ?? '';
      return ReponseFausse.json(Donnees3190.evolution(a)).apres(delai(a));
    }, methode: 'GET');

void main() {
  setUpAll(() async {
    await chargerPolicesReelles();
    await serveur.demarrer();
  });
  tearDownAll(serveur.arreter);
  setUp(() {
    brancherEnMemoire(serveur);
    preparerNouvelle(serveur);
    ApiCaMensuel.cache.vider();
  });

  testWidgets('N-1 en 8 s : « Calcul du chiffre d\'affaires mensuel… » visible, aucune erreur, une requête, résultat', (tester) async {
    telephone(tester);
    lent((_) => const Duration(seconds: 8));
    await ouvrirDepuisAccueil(tester, serveur, const CaMensuelScreen());
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Calcul du chiffre d\'affaires mensuel…'), findsOneWidget);
    await attendreServeurLent(tester, const Duration(seconds: 8), 'CA mensuel (N-1)', deja: const Duration(milliseconds: 300));
    expect(cle('ca_mensuel_cumul'), findsOneWidget);
    expect(annees(), ['${DateTime.now().year}'], reason: 'aucune relance');
    await fermerApplication(tester);
  });

  testWidgets('3 ans, N-2 en 25 s : attente visible, aucune relance, 4 années affichées', (tester) async {
    telephone(tester);
    final n = DateTime.now().year;
    lent((a) => a == '${n - 2}' ? const Duration(seconds: 25) : Duration.zero);
    await ouvrirDepuisAccueil(tester, serveur, const CaMensuelScreen());
    await laisser(tester, 10);
    await tester.tap(cle('ca_mensuel_troisAns'));
    await tester.pump();
    await attendreServeurLent(tester, const Duration(seconds: 25), 'CA mensuel (3 ans)');
    expect(find.text('$n comparé à ${n - 1}, ${n - 2}, ${n - 3}'), findsOneWidget);
    expect(cle('ca_mensuel_cumul'), findsOneWidget);
    expect(annees(), ['$n', '${n - 2}']);
    await fermerApplication(tester);
  });

  testWidgets('aucune réponse : « trop de temps » à 45 s (pas avant), Réessayer relit', (tester) async {
    telephone(tester);
    serveur.quand(ApiCaMensuel.route, ReponseFausse.sansReponse(), methode: 'GET');
    await ouvrirDepuisAccueil(tester, serveur, const CaMensuelScreen());
    await attendreServeurLent(tester, const Duration(seconds: 44), 'CA mensuel (sans réponse)', attente: find.text('Calcul du chiffre d\'affaires mensuel…'));
    await laisser(tester, 30);
    expect(find.text(ApiLoadException.messageDelai), findsOneWidget);
    expect(find.text(RouteCaMensuelAbsente.titre), findsNothing);
    serveur.installerRoutesParDefaut();
    await tester.tap(cle('bouton_reessayer'));
    await laisser(tester);
    expect(cle('ca_mensuel_cumul'), findsOneWidget);
    await fermerApplication(tester);
  });

  testWidgets('serveur coupé : « Serveur injoignable » (jamais « route absente » ni « aucune vente ») ; retour du serveur → Réessayer', (tester) async {
    telephone(tester);
    serveur.coupe = true;
    await ouvrirDepuisAccueil(tester, serveur, const CaMensuelScreen());
    await laisser(tester);
    expect(cle('erreur_reseau'), findsOneWidget);
    expect(find.text(RouteCaMensuelAbsente.titre), findsNothing);
    expect(find.text('Aucune vente'), findsNothing);
    serveur.coupe = false;
    await tester.tap(cle('bouton_reessayer'));
    await laisser(tester);
    expect(cle('ca_mensuel_cumul'), findsOneWidget);
    await fermerApplication(tester);
  });

  testWidgets('retour pendant l\'attente : écran fermé sans erreur ; réouverture : la lecture est refaite', (tester) async {
    telephone(tester);
    lent((_) => const Duration(seconds: 8));
    await ouvrirDepuisAccueil(tester, serveur, const CaMensuelScreen());
    await laisser(tester, 20);
    await retourTelephone(tester);
    expect(find.byType(CaMensuelScreen), findsNothing);
    await laisser(tester, 100);
    expect(tester.takeException(), isNull);
    serveur.installerRoutesParDefaut();
    await tester.tap(find.byKey(const Key('essai_ouvrir')));
    await laisser(tester);
    expect(cle('ca_mensuel_cumul'), findsOneWidget);
    expect(annees(), hasLength(2), reason: 'lecture abandonnée non gardée : relue');
    await fermerApplication(tester);
  });
}
