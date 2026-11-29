// 3.19.0 — « Évolution du CA par mois », application ENTIÈRE (données fictives) :
//  - contre le faux serveur en HTTP réel : connexion → tableau de bord → « Tous les menus » → « Évolution du CA » :
//    N comparé à N-1 par défaut, puis « 3 dernières années » (N-1, N-2, N-3), retour ; onglet Analyses : le menu y est ;
//    onglet Pilotage : bouton « Évolution du CA par mois » ;
//  - en DÉMONSTRATION (aucune requête réseau) : onglet Analyses → « Évolution du CA » → chiffres fictifs, 3 ans, sortie.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_app/demo/mode_demo.dart';
import 'package:prestige_app/nouvelle_interface/accueil_nouveau.dart';
import 'package:prestige_app/nouvelle_interface/presentation.dart';
import 'package:prestige_app/nouvelle_interface/vague1/profil_acces.dart';
import 'package:prestige_app/nouvelle_interface/vague4/ca_mensuel_vague4.dart';
import 'package:prestige_app/nouvelle_interface/vague4/donnees_ca_mensuel.dart';
import 'package:prestige_app/interface_version.dart';

import '../support/application.dart';
import '../support/demo.dart' as demo;
import '../support/donnees_fictives.dart';
import '../support/donnees_vague1.dart';
import '../support/faux_serveur_prestige.dart';
import '../support/nouvelle_interface.dart';
import '../support/polices.dart';
import 'parcours_3_11_0_test.dart' show retourSysteme, telephone, toucher;

final serveur = FauxServeurPrestige();

/// Tableau de bord → « Tous les menus » → [titre].
Future<void> ouvrirParTousLesMenus(WidgetTester tester, String titre) async {
  await toucher(tester, find.text('Tous les menus'));
  expect(find.byType(TousLesMenusScreen), findsOneWidget);
  final scrollable = find.descendant(of: find.byType(TousLesMenusScreen), matching: find.byType(Scrollable)).first;
  await tester.scrollUntilVisible(find.text(titre), 200, scrollable: scrollable, maxScrolls: 80);
  await toucher(tester, find.text(titre));
}

Future<void> ouvrirDansAnalyses(WidgetTester tester) async {
  await ouvrirOnglet(tester, 'Analyses');
  await stabiliser(tester, tours: 4);
  final cible = find.text('Évolution du CA');
  final scrollable = find.byType(Scrollable).evaluate().isEmpty ? null : find.byType(Scrollable).first;
  if (cible.hitTestable().evaluate().isEmpty && scrollable != null) {
    await tester.scrollUntilVisible(cible, 200, scrollable: scrollable, maxScrolls: 60);
  }
  await toucher(tester, cible);
}

void main() {
  setUpAll(chargerPolicesReelles);

  group('Contre le faux serveur (HTTP réel)', () {
    setUp(() async {
      await serveur.demarrer();
      serveur.oublierRequetes();
      utiliserReseauReel();
      donneesAccueil(serveur);
      listesCommunesVague1(serveur);
      ApiCaMensuel.cache.vider();
    });
    tearDown(() async {
      restaurerClient();
      await serveur.arreter();
      serveur
        ..installerRoutesParDefaut()
        ..controlerSession = true
        ..parDefaut = ((_) => ReponseFausse.json(DonneesFictives.listeVide()));
      ProfilAcces.utilisateur.value = null;
    });

    testWidgets('Tous les menus → Évolution du CA : N-1 par défaut, 3 dernières années, retour ; Analyses ; Pilotage', (tester) async {
      telephone(tester);
      preparerNouvelle(serveur, p: Presentation.automatique, prefs: {PresentationPrefs.cleMigration: false});
      await tester.runAsync(InterfaceVersion.load);
      await jusquAccueilNouveau(tester);
      final an = DateTime.now().year;

      await ouvrirParTousLesMenus(tester, 'Évolution du CA');
      await attendreWidget(tester, find.byKey(const Key('ca_mensuel_cumul')));
      expect(find.text(CaMensuelScreen.titre), findsOneWidget);
      expect(find.text('$an comparé à ${an - 1}'), findsOneWidget);
      expect(serveur.recues(ApiCaMensuel.route).map((r) => r.parametres['annee']), ['$an']);
      expect(serveur.recues(ApiCaMensuel.route).single.sessionEnvoyee, isNotNull, reason: 'session envoyée');

      await toucher(tester, find.byKey(const Key('ca_mensuel_troisAns')));
      await attendreWidget(tester, find.byKey(const Key('ca_mensuel_cumul')));
      expect(find.text('$an comparé à ${an - 1}, ${an - 2}, ${an - 3}'), findsOneWidget);
      expect(serveur.recues(ApiCaMensuel.route).map((r) => r.parametres['annee']), ['$an', '${an - 2}']);
      await retourSysteme(tester);
      await retourSysteme(tester);
      expect(find.byType(CaMensuelScreen), findsNothing);

      // Onglet Analyses : le menu y est et ouvre le même écran (N-1 par défaut, déjà lu : aucune requête).
      final avant = serveur.recues(ApiCaMensuel.route).length;
      await ouvrirDansAnalyses(tester);
      await attendreWidget(tester, find.byKey(const Key('ca_mensuel_cumul')));
      expect(tester.widget<ChoiceChip>(find.byKey(const Key('ca_mensuel_anneePrecedente'))).selected, isTrue);
      expect(serveur.recues(ApiCaMensuel.route).length, avant, reason: 'cache court (5 min)');
      await retourSysteme(tester);

      // Onglet Pilotage : bouton.
      await ouvrirOnglet(tester, 'Pilotage');
      await stabiliser(tester, tours: 6);
      final pilotage = find.descendant(of: find.byKey(const Key('defilement_pilotage')), matching: find.byType(Scrollable)).first;
      await tester.scrollUntilVisible(find.byKey(const Key('pilotage_ca_mensuel')), 300, scrollable: pilotage, maxScrolls: 40);
      await toucher(tester, find.byKey(const Key('pilotage_ca_mensuel')));
      await attendreWidget(tester, find.byKey(const Key('ca_mensuel_cumul')));
      expect(find.byType(CaMensuelScreen), findsOneWidget);
      await terminer(tester);
    });
  });

  group('Démonstration', () {
    late HttpOverrides? precedent;
    late demo.ReseauInterdit reseau;
    setUp(() {
      precedent = HttpOverrides.current;
      reseau = demo.ReseauInterdit();
      HttpOverrides.global = reseau;
      ApiCaMensuel.cache.vider();
    });
    tearDown(() async {
      HttpOverrides.global = precedent;
      if (ModeDemo.estActif) await ModeDemo.quitter();
      ModeDemo.horloge = DateTime.now;
    });

    testWidgets('Analyses → Évolution du CA : chiffres fictifs, N-1 puis 3 ans, aucune requête réseau', (tester) async {
      telephone(tester);
      final client = await demo.preparerInstallation();
      await lancerApplication(tester);
      await demo.pomper(tester, fois: 10);
      await demo.toucherDemo(tester);
      expect(ModeDemo.estActif, isTrue);
      expect(find.byType(AccueilNouveau), findsOneWidget);

      await ouvrirDansAnalyses(tester);
      await demo.pomper(tester, fois: 30);
      final an = DateTime.now().year;
      expect(find.byType(CaMensuelScreen), findsOneWidget);
      expect(find.byKey(const Key('ca_mensuel_cumul')), findsOneWidget);
      expect(find.text('$an comparé à ${an - 1}'), findsOneWidget);
      expect(find.textContaining(RegExp(r'\d\s\d{3}\sF')), findsWidgets, reason: 'montants fictifs au format F');
      await tester.tap(find.byKey(const Key('ca_mensuel_troisAns')));
      await demo.pomper(tester, fois: 30);
      expect(find.text('$an comparé à ${an - 1}, ${an - 2}, ${an - 3}'), findsOneWidget);
      expect(find.byKey(const Key('etat_erreur')), findsNothing);
      expect(find.text(RouteCaMensuelAbsente.titre), findsNothing);
      expect(client.appels, isEmpty, reason: 'aucune requête par le client réel');
      expect(reseau.tentatives, isEmpty, reason: 'aucun client dart:io créé');
      await demo.finDemo(tester);
    });
  });
}
