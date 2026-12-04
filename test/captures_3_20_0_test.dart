// Captures PNG RÉELLES de la 3.20.0 (menu « Ressources humaines », données FICTIVES), à la demande seulement :
//   CAPTURES_3_20=1 flutter test test/captures_3_20_0_test.dart --update-goldens
// Fichiers produits : docs/maquettes/captures_3_20_0/*.png (autre dossier : CAPTURES_3_20_DOSSIER=<chemin absolu>) :
// téléphone 411 dp (présence du jour, congés et absences, confirmation dans le bouton, traitées du mois, lecture
// seule, serveur sans la route), Sunmi 720 × 1440 px texte ×1,3, et la démonstration (onglet Équipe → Congés et
// absences).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_app/demo/mode_demo.dart';
import 'package:prestige_app/nouvelle_interface/vague4/ressources_humaines_vague4.dart';
import 'package:prestige_app/presences/presences_modeles.dart';

import 'support/application.dart';
import 'support/demo.dart' as demo;
import 'support/donnees_3_20_0.dart';
import 'support/donnees_fictives.dart';
import 'support/faux_serveur_prestige.dart';
import 'support/nouvelle_interface.dart';
import 'support/performance.dart';
import 'support/polices.dart';

final _actif = Platform.environment['CAPTURES_3_20'] == '1';
final serveur = FauxServeurPrestige();
final _dossier = Platform.environment['CAPTURES_3_20_DOSSIER'] ?? '../docs/maquettes/captures_3_20_0';

/// Vendredi 4/12/2026, 10 h 30 (dates fictives stables).
final _maintenant = DateTime(2026, 12, 4, 10, 30);

Future<void> _chargerIcones() async {
  final dossier = dossierPolicesSdk();
  await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(File('$dossier/MaterialIcons-Regular.otf').readAsBytesSync()))))
      .load();
}

Future<void> _photo(WidgetTester tester, String n) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await expectLater(find.byType(MaterialApp), matchesGoldenFile(Uri.file('$_dossier/$n.png', windows: false)));
}

void _donnees(FauxServeurPrestige s) {
  s.route('/rh/presence', (r) => ReponseFausse.json(DonneesFictives.presenceEquipe(r.parametres['jour'] ?? '2026-12-04')), methode: 'GET');
}

Future<void> _ecran(WidgetTester tester, Size pixels, double densite, double echelle, Widget ecran, {required Finder pret, void Function()? avant}) async {
  tester.view.devicePixelRatio = densite;
  tester.view.physicalSize = pixels;
  tester.platformDispatcher.textScaleFactorTestValue = echelle;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  brancherEnMemoire(serveur);
  preparerNouvelle(serveur);
  _donnees(serveur);
  avant?.call();
  await ouvrirEcran(tester, serveur, ecran, pret: pret);
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _descendre(WidgetTester tester, double dy) async {
  await tester.drag(find.byKey(const Key('rh_conges_liste')), Offset(0, -dy));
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
  setUp(() {
    Donnees3200.horloge = () => _maintenant;
    HorlogePresences.maintenant = () => _maintenant;
  });
  tearDown(() {
    Donnees3200.horloge = DateTime.now;
    HorlogePresences.maintenant = DateTime.now;
  });

  const telephone = Size(1080, 2400);
  Finder conges() => find.byKey(const Key('rh_conges_liste'));

  testWidgets('captures 3.20.0 · téléphone', (tester) async {
    await _ecran(tester, telephone, 2.625, 1.0, const RessourcesHumainesScreen(), pret: find.byKey(const Key('presences_jour_liste')));
    await _photo(tester, '01_telephone_presence_du_jour');
    await tester.tap(find.byKey(const Key('onglet_menu_1')));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await _photo(tester, '02_telephone_conges_et_absences');
    await tester.tap(find.byKey(Key('rh_valider_${Donnees3200.enAttente.first}')));
    await tester.pump(const Duration(milliseconds: 200));
    await _photo(tester, '03_telephone_confirmation_dans_le_bouton');
    await tester.pump(const Duration(seconds: 7));
    await _descendre(tester, 900);
    await _photo(tester, '04_telephone_traitees_du_mois');
    await fermerApplication(tester);
  }, skip: !_actif);

  testWidgets('captures 3.20.0 · lecture seule et serveur sans la route', (tester) async {
    await _ecran(tester, telephone, 2.625, 1.0, const RessourcesHumainesScreen(initial: 1),
        pret: conges(),
        avant: () => serveur.quand('/rh/droits', ReponseFausse.json({'success': true, 'gerer': true, 'valider': false}), methode: 'GET'));
    await _photo(tester, '05_telephone_lecture_seule');
    await fermerApplication(tester);
    await _ecran(tester, telephone, 2.625, 1.0, const RessourcesHumainesScreen(initial: 1),
        pret: conges(), avant: () => serveur.quand('/rh/absences', ReponseFausse.introuvable(), methode: 'GET'));
    await _photo(tester, '06_telephone_serveur_sans_la_route');
    await fermerApplication(tester);
  }, skip: !_actif);

  testWidgets('captures 3.20.0 · Sunmi 720×1440 texte ×1,3', (tester) async {
    await _ecran(tester, const Size(720, 1440), 2.0, 1.3, const RessourcesHumainesScreen(initial: 1), pret: conges());
    await _photo(tester, '07_sunmi_texte_1_3_conges');
    await fermerApplication(tester);
  }, skip: !_actif);

  testWidgets('captures 3.20.0 · démonstration (Équipe → Congés et absences)', (tester) async {
    tester.view.devicePixelRatio = 2.625;
    tester.view.physicalSize = telephone;
    addTearDown(tester.view.reset);
    await demo.preparerInstallation();
    ModeDemo.horloge = () => _maintenant;
    await lancerApplication(tester);
    await demo.pomper(tester, fois: 10);
    await demo.toucherDemo(tester);
    await ouvrirOnglet(tester, 'Équipe');
    await demo.pomper(tester, fois: 10);
    await _photo(tester, '08_demo_onglet_equipe');
    await tester.tap(find.byKey(const Key('equipe_conges_absences')));
    await demo.pomper(tester, fois: 30);
    await _photo(tester, '09_demo_conges_et_absences');
    await demo.finDemo(tester);
  }, skip: !_actif);
}
