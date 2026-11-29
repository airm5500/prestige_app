// Écrans de la 3.19.0 rendus par les tests d'ergonomie (test/ergonomie/affichage_nouvelle_interface_test.dart, toutes
// tailles d'écran et échelles de texte) contre le faux serveur (support/donnees_3_19_0.dart) : « Évolution du CA par
// mois » par défaut (N-1), en « 3 dernières années », défilé jusqu'au bas, serveur sans la route (404), et l'onglet
// Pilotage avec son bouton.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_app/nouvelle_interface/vague2/pilotage_vague2.dart';
import 'package:prestige_app/nouvelle_interface/vague4/ca_mensuel_vague4.dart';
import 'package:prestige_app/nouvelle_interface/vague4/donnees_ca_mensuel.dart';

import 'cas_affichage.dart';
import 'cas_affichage_nouvelle.dart';
import 'faux_serveur_prestige.dart';

Future<void> _pomper(WidgetTester tester, [int fois = 6]) async {
  for (var i = 0; i < fois; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

void _frais(FauxServeurPrestige s) => ApiCaMensuel.cache.vider();

Future<void> _basDeListe(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.drag(find.byKey(const Key('defilement_module')), const Offset(0, -1500));
    await tester.pump(const Duration(milliseconds: 100));
  }
  await _pomper(tester);
}

final casRetours3190 = <CasAffichage>[
  CasAffichage('3.19.0 · Évolution du CA par mois (N-1)', enNouvelle(ecranConnecte(() => const CaMensuelScreen()), donnees: _frais)),
  CasAffichage('3.19.0 · Évolution du CA par mois (3 dernières années)',
      enNouvelle(ecranConnecte(() => const CaMensuelScreen(comparaisonInitiale: ComparaisonCa.troisAns)), donnees: _frais)),
  CasAffichage('3.19.0 · Évolution du CA par mois (3 ans, bas de liste)',
      enNouvelle(ecranConnecte(() => const CaMensuelScreen(comparaisonInitiale: ComparaisonCa.troisAns)), donnees: _frais, ensuite: _basDeListe)),
  CasAffichage('3.19.0 · Évolution du CA par mois (serveur sans la route)',
      enNouvelle(ecranConnecte(() => const CaMensuelScreen()), donnees: (s) {
        _frais(s);
        s.quand(ApiCaMensuel.route, ReponseFausse.introuvable(), methode: 'GET');
      })),
  CasAffichage('3.19.0 · Pilotage (bouton Évolution du CA)',
      enNouvelle(ecranConnecte(() => const Scaffold(body: OngletPilotageAccueil())), donnees: _frais, ensuite: (tester) async {
        await tester.scrollUntilVisible(find.byKey(const Key('pilotage_ca_mensuel')), 300,
            scrollable: find.descendant(of: find.byKey(const Key('defilement_pilotage')), matching: find.byType(Scrollable)).first);
        await _pomper(tester);
      })),
];
