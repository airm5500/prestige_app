// 3.19.0 — « Évolution du CA par mois » : performance (données fictives, téléphone 411 dp) :
//  - décodage ET lecture d'une réponse de /tableau-bord/evolution (24 nombres) puis assemblage 3 ans, répétés 2 000 fois :
//    temps moyen par réponse (sur le fil de l'interface : bien en dessous du seuil de décodage isolé de getLourd) ;
//  - ouverture jusqu'au graphique affiché et immobile (N-1, puis 3 dernières années) : temps, requêtes (1, puis 1 de
//    plus : N vient du cache), retour à N-1 : aucune requête ; pire image du changement de comparaison ;
//  - défilement jusqu'au bas (12 cartes de mois, 4 années) : pire image et image courante.
import 'dart:convert';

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

final serveur = FauxServeurPrestige();

void main() {
  setUpAll(() async {
    await chargerPolicesReelles();
    await serveur.demarrer();
  });
  tearDownAll(serveur.arreter);
  setUp(() {
    brancherEnMemoire(serveur);
    ApiCaMensuel.cache.vider();
  });

  test('décodage + lecture + assemblage 3 ans : < 0,5 ms par réponse ; réponse bien sous le seuil du décodage isolé', () {
    final now = DateTime(2026, 11, 15);
    final octetsN = utf8.encode(jsonEncode(Donnees3190.evolution('2026', maintenant: now)));
    final octetsN2 = utf8.encode(jsonEncode(Donnees3190.evolution('2024', maintenant: now)));
    expect(octetsN.length, lessThan(ApiService.seuilDecodageIsole ~/ 100), reason: '${octetsN.length} octets');
    const n = 2000;
    CaMensuel? d;
    final sw = Stopwatch()..start();
    for (var i = 0; i < n; i++) {
      final a = EvolutionCaServeur.depuis(Map<String, dynamic>.from(jsonDecode(utf8.decode(octetsN)) as Map), 2026);
      final b = EvolutionCaServeur.depuis(Map<String, dynamic>.from(jsonDecode(utf8.decode(octetsN2)) as Map), 2024);
      d = CaMensuel.assembler([a, b], maintenant: now, comparaison: ComparaisonCa.troisAns);
    }
    sw.stop();
    expect(d!.annees, hasLength(4));
    mesurer('CA mensuel — décodage, lecture et assemblage d\'une réponse', sw.elapsedMicroseconds / 1000 / (2 * n), seuil: 0.5, unite: 'ms',
        detail: '${octetsN.length} octets par réponse');
  });

  testWidgets('ouverture N-1 puis 3 ans : temps, requêtes, pire image de la bascule ; défilement', (tester) async {
    tester.view.devicePixelRatio = 2.625;
    tester.view.physicalSize = const Size(1078.875, 2338.875);
    addTearDown(tester.view.reset);
    preparerNouvelle(serveur);
    final ms = await ouvrirEcran(tester, serveur, const CaMensuelScreen(), pret: find.byKey(const Key('ca_mensuel_courbes')));
    final ouverture = [for (final r in serveur.requetes) if (r.chemin == ApiCaMensuel.route) r];
    mesurer('CA mensuel (N-1) — ouverture jusqu\'au graphique', ms, seuil: Seuils.ouvertureGraphiqueMs, unite: 'ms');
    mesurer('CA mensuel (N-1) — requêtes à l\'ouverture', ouverture.length, seuil: 1, unite: 'requêtes', detail: detailRequetes(ouverture));

    final chrono = ChronoImages();
    final bascule = await compter(serveur, () async {
      await tester.tap(find.byKey(const Key('ca_mensuel_troisAns')));
      for (var i = 0; i < 20; i++) {
        await chrono.pump(tester, const Duration(milliseconds: 50));
      }
    });
    expect(find.textContaining('2023, même période'), findsOneWidget);
    mesurer('CA mensuel — passage à 3 ans : requêtes', bascule.length, seuil: 1, unite: 'requêtes', detail: detailRequetes(bascule));
    mesurer('CA mensuel — passage à 3 ans : pire image', chrono.max, seuil: Seuils.imageGraphiqueMs, unite: 'ms', detail: chrono.resume);
    final retour = await compter(serveur, () async {
      await tester.tap(find.byKey(const Key('ca_mensuel_anneePrecedente')));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const Key('ca_mensuel_troisAns')));
      await tester.pump(const Duration(milliseconds: 300));
    });
    mesurer('CA mensuel — retour à N-1 puis 3 ans : requêtes', retour.length, seuil: 0, unite: 'requêtes', detail: detailRequetes(retour));

    final liste = find.descendant(of: find.byKey(const Key('defilement_module')), matching: find.byType(Scrollable)).first;
    final froid = ChronoImages(), chaud = ChronoImages();
    await defilerJusquEnBas(tester, liste, froid);
    await remonter(tester, liste);
    await defilerJusquEnBas(tester, liste, chaud);
    mesurer('CA mensuel (3 ans) — pire image, défilement', chaud.max, seuil: Seuils.imageDefilementMs, unite: 'ms', detail: chaud.resume);
    mesurer('CA mensuel (3 ans) — image courante (p90), défilement', chaud.p90, seuil: Seuils.imageCouranteMs, unite: 'ms');
    await fermerApplication(tester);
  });
}
