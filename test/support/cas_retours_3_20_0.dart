// Écrans de la 3.20.0 rendus par les tests d'ergonomie (test/ergonomie/affichage_nouvelle_interface_test.dart, toutes
// tailles d'écran et échelles de texte) contre le faux serveur (support/donnees_3_20_0.dart) : menu « Ressources
// humaines », onglet « Présence du jour », onglet « Congés et absences » (avec Valider / Refuser, confirmation dans le
// bouton, lecture seule), serveur sans la route, et l'onglet Équipe de l'accueil.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_app/nouvelle_interface/accueil_nouveau.dart';
import 'package:prestige_app/nouvelle_interface/vague4/ressources_humaines_vague4.dart';

import 'cas_affichage.dart';
import 'cas_affichage_nouvelle.dart';
import 'donnees_3_20_0.dart';
import 'donnees_fictives.dart';
import 'faux_serveur_prestige.dart';

Future<void> _pomper(WidgetTester tester, [int fois = 6]) async {
  for (var i = 0; i < fois; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

void _equipe(FauxServeurPrestige s) =>
    s.route('/rh/presence', (r) => ReponseFausse.json(DonneesFictives.presenceEquipe(r.parametres['jour'] ?? '2026-12-04')), methode: 'GET');

final casRetours3200 = <CasAffichage>[
  CasAffichage('3.20.0 · Ressources humaines (Présence du jour)',
      enNouvelle(ecranConnecte(() => const RessourcesHumainesScreen()), donnees: _equipe, ensuite: _pomper)),
  CasAffichage('3.20.0 · Ressources humaines (Congés et absences)',
      enNouvelle(ecranConnecte(() => const RessourcesHumainesScreen(initial: 1)), ensuite: _pomper)),
  CasAffichage('3.20.0 · Congés et absences (confirmation dans le bouton)',
      enNouvelle(ecranConnecte(() => const RessourcesHumainesScreen(initial: 1)), ensuite: (tester) async {
        await _pomper(tester);
        final b = find.byKey(Key('rh_valider_${Donnees3200.enAttente.first}'));
        await tester.ensureVisible(b);
        await tester.pump();
        await tester.tap(b);
        await _pomper(tester, 2);
      })),
  CasAffichage('3.20.0 · Congés et absences (lecture seule)',
      enNouvelle(ecranConnecte(() => const RessourcesHumainesScreen(initial: 1)),
          donnees: (s) => s.quand('/rh/droits', ReponseFausse.json({'success': true, 'gerer': true, 'valider': false}), methode: 'GET'),
          ensuite: _pomper)),
  CasAffichage('3.20.0 · Congés et absences (serveur sans la route)',
      enNouvelle(ecranConnecte(() => const RessourcesHumainesScreen(initial: 1)),
          donnees: (s) => s.quand('/rh/absences', ReponseFausse.introuvable(), methode: 'GET'), ensuite: _pomper)),
  CasAffichage('3.20.0 · Onglet Équipe (Ressources humaines)', enNouvelle(ecranConnecte(() => const Scaffold(body: OngletEquipe())))),
];
