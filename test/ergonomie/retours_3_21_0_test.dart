// 3.21.0 — messagerie : affichage aux tailles du cahier (360 × 640, 390 × 844, 768 × 1024 dp, en portrait et en
// paysage), texte × 1,0 et × 1,3 :
//  - E1 Conversations, E2 Fil (500 messages, dont un de 1000 caractères, un mot très long sans espace et des
//    emojis ; un message « Non envoyé » avec ses trois boutons), E2 en lecture seule (« Échanges de… »), E3 Nouveau
//    message, E5 choix du collègue ;
//  - aucun débordement ni exception ; cibles tactiles ≥ 48 dp (de l'interface), toutes libellées ; contraste du texte ;
//  - la zone de saisie reste à l'écran, le dernier message visible au-dessus ; chaque bulle annonce l'auteur, l'heure
//    et l'état au lecteur d'écran.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_app/messagerie/conversations_screen.dart';
import 'package:prestige_app/messagerie/echanges_de_screen.dart';
import 'package:prestige_app/messagerie/fil_screen.dart';
import 'package:prestige_app/messagerie/messagerie_stockage.dart';
import 'package:prestige_app/messagerie/nouveau_message_screen.dart';

import '../support/application.dart';
import '../support/ergonomie.dart';
import '../support/faux_messagerie.dart';
import '../support/faux_serveur_prestige.dart';
import '../support/messagerie_tests.dart';
import '../support/polices.dart';

final serveur = FauxServeurPrestige();
late FauxMessagerie fm;

/// Tailles du cahier (§ 10.4), en dp.
const tailles = <(String, double, double)>[
  ('360×640', 360, 640),
  ('390×844', 390, 844),
  ('768×1024', 768, 1024),
];

final motLong = 'Anticonstitutionnellement${'x' * 260}';
final texteMax = ('Texte fictif de mille caractères. ' * 40).substring(0, 1000);

void donneesRiches() {
  remplirFil(fm, 'U-AWA', 496);
  fm.recevoir('U-AWA', texteMax);
  fm.recevoir('U-AWA', motLong);
  fm.recevoir('U-AWA', '😀🎉👍🏽 Emojis fictifs 💊🧾 ${'🙂' * 60}', groupe: 'G-CAISSE');
  fm.envoyerComme(fm.moi, 'u:U-AWA', 'Réponse fictive');
}

void main() {
  setUpAll(() async {
    await chargerPolicesReelles();
    await serveur.demarrer();
  });
  tearDownAll(serveur.arreter);
  setUp(() {
    serveur
      ..installerRoutesParDefaut()
      ..coupe = false;
    fm = FauxMessagerie(serveur)..horloge = () => DateTime(2026, 12, 21, 9);
    horlogeMessagerie = () => DateTime(2026, 12, 21, 18);
  });
  tearDown(() => horlogeMessagerie = DateTime.now);

  final ecrans = <(String, WidgetBuilder, void Function()?)>[
    ('E1 Conversations', (_) => const ConversationsScreen(), () {
      donneesRiches();
      fm.recevoir('U-KOFFI', 'Texte fictif');
      fm.utilisateurs['U-LONG'] = FauxUtilisateur('U-LONG', 'Collègue au nom fictif vraiment très très long pour l\'écran');
      fm.recevoir('U-LONG', 'Texte fictif');
    }),
    ('E2 Fil (500 messages, 1000 caractères, mot très long, emojis)', (_) => FilScreen.collegue(avec: 'U-AWA', nom: 'Awa Fictive'), donneesRiches),
    ('E2 Fil en lecture seule (Échanges de…)', (_) => FilScreen.lecture(avec: 'U-KOFFI', nom: 'Koffi Fictif', de: 'U-AWA', nomDe: 'Awa Fictive'), () {
      fm.envoyerComme('U-AWA', 'u:U-KOFFI', texteMax);
      fm.envoyerComme('U-KOFFI', 'u:U-AWA', motLong);
    }),
    ('E3 Nouveau message', (_) => const NouveauMessageScreen(), null),
    ('E5 Échanges de…', (_) => const EchangesDeScreen(), null),
  ];

  for (final (nomTaille, l, h) in tailles) {
    for (final paysage in [false, true]) {
      for (final echelle in echellesTexte) {
        for (final (nomEcran, builder, donnees) in ecrans) {
          final titre = '$nomEcran · $nomTaille ${paysage ? 'paysage' : 'portrait'} · texte ×$echelle';
          testWidgets(titre, (tester) async {
            ecran(tester, largeur: paysage ? h : l, hauteur: paysage ? l : h, echelle: echelle);
            donnees?.call();
            final erreurs = await releverErreurs(() async {
              await monterMessagerie(tester, serveur);
              if (nomEcran.startsWith('E2 Fil (')) {
                // Un message parti sans réseau : « Non envoyé » et ses trois boutons.
                await StockageMessagerie.instance.ajouter(EnvoiLocal(
                    ref: 'R-ERGO', cle: 'u:U-AWA', texte: 'Texte fictif non envoyé', saisiLe: DateTime(2026, 12, 21, 9), etat: EtatEnvoi.nonEnvoye,
                    motif: 'Pas de réseau : message non envoyé.'));
              }
              ouvrir(tester, builder);
              await pomper(tester, 12);
            });
            expect(erreurs, isEmpty, reason: erreurs.join('\n'));
            expect(tester.takeException(), isNull);
            if (nomEcran.startsWith('E2 Fil (')) {
              final saisie = tester.getRect(cle('fil_saisie'));
              final vue = tester.view.physicalSize / tester.view.devicePixelRatio;
              expect(saisie.bottom, lessThanOrEqualTo(vue.height), reason: 'zone de saisie à l\'écran');
              expect(find.text('Réponse fictive'), findsOneWidget, reason: 'dernier message visible à l\'ouverture');
              expect(tester.getRect(find.text('Réponse fictive')).bottom, lessThanOrEqualTo(saisie.top));
              expect(find.text('Non envoyé'), findsOneWidget);
              for (final b in ['fil_renvoyer_R-ERGO', 'fil_modifier_R-ERGO', 'fil_supprimer_R-ERGO']) {
                final r = tester.getRect(cle(b));
                expect(r.height, greaterThanOrEqualTo(48 * facteurEcran(tester) - 0.01), reason: b);
              }
              final libelle = tester.getSemantics(find.ancestor(of: find.text('Réponse fictive'), matching: find.byType(Semantics)).first).label;
              expect(libelle, contains('Vous'));
              expect(libelle, contains('09:'));
              expect(libelle, contains('Envoyé'));
            }
            final ecarts = await evaluerAccessibilite(tester);
            expect(ecarts, isEmpty, reason: ecarts.join('\n'));
            await demonter(tester);
          });
        }
      }
    }
  }
}
