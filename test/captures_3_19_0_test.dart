// Captures PNG RÉELLES de la 3.19.0 (« Évolution du CA par mois », données fictives), à la demande seulement :
//   CAPTURES_3_19=1 flutter test test/captures_3_19_0_test.dart --update-goldens
// Fichiers produits : docs/maquettes/captures_3_19_0/*.png : téléphone 411 dp (N-1 par défaut, 3 dernières années,
// mois par mois), Sunmi 720 × 1440 px texte ×1,3, tablette 1920 × 1200 px, serveur sans la route, et la démonstration
// (onglet Analyses → Évolution du CA).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_app/nouvelle_interface/accueil_nouveau.dart';
import 'package:prestige_app/nouvelle_interface/vague4/ca_mensuel_vague4.dart';
import 'package:prestige_app/nouvelle_interface/vague4/donnees_ca_mensuel.dart';

import 'support/application.dart';
import 'support/demo.dart' as demo;
import 'support/faux_serveur_prestige.dart';
import 'support/nouvelle_interface.dart';
import 'support/performance.dart';
import 'support/polices.dart';

final _actif = Platform.environment['CAPTURES_3_19'] == '1';
final serveur = FauxServeurPrestige();
const _dossier = '../docs/maquettes/captures_3_19_0';

Future<void> _chargerIcones() async {
  final dossier = dossierPolicesSdk();
  await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(File('$dossier/MaterialIcons-Regular.otf').readAsBytesSync()))))
      .load();
}

Future<void> _photo(WidgetTester tester, String n) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('$_dossier/$n.png'));
}

Future<void> _ecran(WidgetTester tester, Size pixels, double densite, double echelle, Widget ecran, {void Function()? avant}) async {
  tester.view.devicePixelRatio = densite;
  tester.view.physicalSize = pixels;
  tester.platformDispatcher.textScaleFactorTestValue = echelle;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  brancherEnMemoire(serveur);
  ApiCaMensuel.cache.vider();
  preparerNouvelle(serveur);
  avant?.call();
  await ouvrirEcran(tester, serveur, ecran, pret: find.byType(CaMensuelScreen));
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _descendre(WidgetTester tester, double dy) async {
  await tester.drag(find.byKey(const Key('defilement_module')), Offset(0, -dy));
  await tester.pumpAndSettle(const Duration(milliseconds: 100));
}

void main() {
  setUpAll(() async {
    if (!_actif) return;
    await chargerPolicesReelles();
    await _chargerIcones();
    await serveur.demarrer();
  });
  tearDownAll(() async {
    if (_actif) await serveur.arreter();
  });

  const telephone = Size(1080, 2400);

  testWidgets('captures 3.19.0 · téléphone N-1, 3 ans, mois par mois', (tester) async {
    await _ecran(tester, telephone, 2.625, 1.0, const CaMensuelScreen());
    await _photo(tester, '01_telephone_n1_par_defaut');
    await tester.tap(find.byKey(const Key('ca_mensuel_troisAns')));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await _photo(tester, '02_telephone_3_ans');
    await _descendre(tester, 700);
    await _photo(tester, '03_telephone_3_ans_courbes');
    await _descendre(tester, 1400);
    await _photo(tester, '04_telephone_3_ans_mois_par_mois');
    await fermerApplication(tester);
  }, skip: !_actif);

  testWidgets('captures 3.19.0 · Sunmi 720×1440 texte ×1,3', (tester) async {
    await _ecran(tester, const Size(720, 1440), 2.0, 1.3, const CaMensuelScreen(comparaisonInitiale: ComparaisonCa.troisAns));
    await _photo(tester, '05_sunmi_texte_1_3_3_ans');
    await _descendre(tester, 1200);
    await _photo(tester, '06_sunmi_texte_1_3_mois');
    await fermerApplication(tester);
  }, skip: !_actif);

  testWidgets('captures 3.19.0 · tablette', (tester) async {
    await _ecran(tester, const Size(1920, 1200), 1.5, 1.0, const CaMensuelScreen(comparaisonInitiale: ComparaisonCa.troisAns));
    await _photo(tester, '07_tablette_3_ans');
    await fermerApplication(tester);
  }, skip: !_actif);

  testWidgets('captures 3.19.0 · serveur sans la route', (tester) async {
    await _ecran(tester, telephone, 2.625, 1.0, const CaMensuelScreen(),
        avant: () => serveur.quand(ApiCaMensuel.route, ReponseFausse.introuvable(), methode: 'GET'));
    await _photo(tester, '08_serveur_sans_la_route');
    await fermerApplication(tester);
  }, skip: !_actif);

  testWidgets('captures 3.19.0 · démonstration (Analyses → Évolution du CA)', (tester) async {
    tester.view.devicePixelRatio = 2.625;
    tester.view.physicalSize = telephone;
    addTearDown(tester.view.reset);
    ApiCaMensuel.cache.vider();
    await demo.preparerInstallation();
    await lancerApplication(tester);
    await demo.pomper(tester, fois: 10);
    await demo.toucherDemo(tester);
    await ouvrirOnglet(tester, 'Analyses');
    await demo.pomper(tester, fois: 10);
    await _photo(tester, '09_demo_onglet_analyses');
    Navigator.of(tester.element(find.byType(AccueilNouveau, skipOffstage: false)))
        .push(MaterialPageRoute(builder: (_) => const CaMensuelScreen()));
    await demo.pomper(tester, fois: 30);
    await _photo(tester, '10_demo_evolution_ca');
    await demo.finDemo(tester);
  }, skip: !_actif);
}
