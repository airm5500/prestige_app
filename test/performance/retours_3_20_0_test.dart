// PERFORMANCE — « Ressources humaines » (3.20.0), données fictives :
//  - lecture de 3 000 congés et absences (format de GET /rh/absences) : < 500 ms (mode JIT des tests) ;
//  - ouverture de « Congés et absences » : 3 requêtes exactement (droits, en attente, mois) et temps d'ouverture ;
//  - « Présence du jour » : 1 requête (GET /rh/presence) ; passage à l'autre onglet puis retour : aucune relecture ;
//  - 300 demandes en attente : défilement jusqu'en bas sans exception.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_app/nouvelle_interface/vague4/ressources_humaines_vague4.dart';
import 'package:prestige_app/presences/conges_modeles.dart';

import '../support/faux_serveur_prestige.dart';
import '../support/nouvelle_interface.dart';
import '../support/performance.dart';
import '../support/polices.dart';

final serveur = FauxServeurPrestige();

Map<String, Object?> ligne(int i, {String statut = 'DEMANDE'}) => {
      'id': 'ABS-PERF-$i', 'employeId': 'EMP-PERF-${i % 40}', 'employe': 'EMPLOYE Fictif ${i % 40}', 'type': 'CONGE',
      'debut': '2026-12-${(i % 28 + 1).toString().padLeft(2, '0')}', 'fin': '2026-12-28', 'demiJournee': '', 'motif': 'Motif fictif $i',
      'statut': statut, 'demandeLe': '2026-11-${(i % 28 + 1).toString().padLeft(2, '0')} 09:14', 'demandePar': 'RESPONSABLE Fictif',
      'decidePar': '', 'decideLe': '', 'jours': 3,
    };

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

  test('lecture de 3 000 congés et absences', () {
    final donnees = [for (var i = 0; i < 3000; i++) Map<String, dynamic>.from(ligne(i, statut: i.isEven ? 'DEMANDE' : 'VALIDE'))];
    final sw = Stopwatch()..start();
    final c = CongesAbsences.de([for (final d in donnees) AbsenceRh.fromJson(d)]);
    sw.stop();
    expect(c.enAttente, hasLength(1500));
    mesurer('Congés et absences — lecture et tri de 3 000 lignes', sw.elapsedMicroseconds / 1000, seuil: 500, unite: 'ms');
  });

  testWidgets('ouverture de Congés et absences : 3 requêtes', (tester) async {
    tester.view.devicePixelRatio = 2.625;
    tester.view.physicalSize = const Size(411 * 2.625, 891 * 2.625);
    addTearDown(tester.view.reset);
    late double ms;
    final rs = await compter(serveur, () async {
      ms = await ouvrirEcran(tester, serveur, const RessourcesHumainesScreen(initial: 1), pret: find.byKey(const Key('rh_mois')));
    });
    final rh = [for (final r in rs) if (r.chemin.startsWith('/rh/')) r];
    mesurer('Requêtes — ouverture de Congés et absences', rh.length, seuil: 3, unite: 'requêtes', detail: detailRequetes(rh));
    expect(rh, hasLength(3));
    mesurer('Ouverture de Congés et absences', ms, seuil: Seuils.ouvertureListeMs, unite: 'ms');
    await fermerApplication(tester);
  });

  testWidgets('Présence du jour : 1 requête ; aller-retour entre onglets : aucune relecture', (tester) async {
    tester.view.devicePixelRatio = 2.625;
    tester.view.physicalSize = const Size(411 * 2.625, 891 * 2.625);
    addTearDown(tester.view.reset);
    final rs = await compter(serveur, () async {
      await ouvrirEcran(tester, serveur, const RessourcesHumainesScreen(), pret: find.byKey(const Key('presences_jour_liste')));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    });
    expect([for (final r in rs) if (r.chemin == '/rh/presence') r], hasLength(1));
    await tester.tap(find.byKey(const Key('onglet_menu_1')));
    await tester.pump(const Duration(seconds: 1));
    final retour = await compter(serveur, () async {
      await tester.tap(find.byKey(const Key('onglet_menu_0')));
      await tester.pump(const Duration(seconds: 1));
    });
    mesurer('Requêtes — retour sur Présence du jour', retour.length, seuil: 0, unite: 'requêtes', detail: detailRequetes(retour));
    await fermerApplication(tester);
  });

  testWidgets('300 demandes en attente : défilement jusqu\'en bas sans exception', (tester) async {
    tester.view.devicePixelRatio = 2.625;
    tester.view.physicalSize = const Size(411 * 2.625, 891 * 2.625);
    addTearDown(tester.view.reset);
    serveur.quand('/rh/absences', ReponseFausse.json({'success': true, 'data': [for (var i = 0; i < 300; i++) ligne(i)]}), methode: 'GET');
    await ouvrirEcran(tester, serveur, const RessourcesHumainesScreen(initial: 1), pret: find.byKey(const Key('rh_attente_ABS-PERF-0')));
    final sw = Stopwatch()..start();
    for (var i = 0; i < 40; i++) {
      await tester.drag(find.byKey(const Key('rh_conges_liste')), const Offset(0, -1500));
      await tester.pump(const Duration(milliseconds: 50));
    }
    sw.stop();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('rh_mois')), findsOneWidget, reason: 'bas de liste atteint');
    mesurer('Congés et absences — défilement de 300 demandes (40 gestes)', sw.elapsedMicroseconds / 1000, seuil: 15000, unite: 'ms');
    await fermerApplication(tester);
  });
}
