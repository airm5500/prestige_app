// 3.22.0 — réglages du point de caisse : affichage à 360 × 640, 390 × 844, 768 × 1024 dp, portrait et paysage, texte
// × 1,0 et × 1,3, dans les DEUX interfaces :
//  - Android désactivé (défaut) ; Android activé avec 12 heures (maximum), heure approximative (« Alarmes et rappels »
//    refusé : explication et bouton du réglage) et notifications bloquées ; iPhone activé ;
//  - aucun débordement ni exception ; cibles tactiles ≥ 48 dp, toutes libellées ; contraste du texte ;
//  - entrée « Point de caisse » des Réglages (nouvelle interface) et de la Configuration (ancienne).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_app/nouvelle_interface/reglages_nouveaux.dart';
import 'package:prestige_app/plateforme/capacites.dart';
import 'package:prestige_app/point_caisse/reglages_point_caisse.dart';
import 'package:prestige_app/point_caisse/reglages_point_caisse_screen.dart';
import 'package:prestige_app/screens/settings_screen.dart';
import 'package:prestige_app/services/api_service.dart';

import '../support/application.dart';
import '../support/cas_affichage.dart';
import '../support/ergonomie.dart';
import '../support/faux_serveur_prestige.dart';
import '../support/messagerie_tests.dart' show ecran;
import '../support/point_caisse_tests.dart';
import '../support/polices.dart';

final serveur = FauxServeurPrestige();

const tailles = <(String, double, double)>[
  ('360×640', 360, 640),
  ('390×844', 390, 844),
  ('768×1024', 768, 1024),
];

final douzeHeures = ReglagesPointCaisse(actif: true, heures: [for (var h = 8; h < 20; h++) HeurePoint(h, h.isEven ? 0 : 30)]);

void main() {
  setUpAll(() async {
    await chargerPolicesReelles();
    await serveur.demarrer();
  });
  tearDownAll(serveur.arreter);
  tearDown(oublierSimulation);

  final etats = <(String, SystemeAppareil, ReglagesPointCaisse, void Function())>[
    ('Android désactivé (défaut)', SystemeAppareil.android, const ReglagesPointCaisse(), () {}),
    ('Android activé · 12 heures · heure approximative · notifications bloquées', SystemeAppareil.android, douzeHeures, () {
      plateforme
        ..exactes = false
        ..autorise = false;
    }),
    ('iPhone activé', SystemeAppareil.ios, const ReglagesPointCaisse(actif: true), () {}),
  ];

  for (final nouvelle in [true, false]) {
    for (final (nomTaille, l, h) in tailles) {
      for (final paysage in [false, true]) {
        for (final echelle in echellesTexte) {
          for (final (nomEtat, systeme, reglages, preparer) in etats) {
            final titre = 'Point de caisse · ${nouvelle ? 'nouvelle' : 'ancienne'} interface · $nomEtat · $nomTaille '
                '${paysage ? 'paysage' : 'portrait'} · texte ×$echelle';
            testWidgets(titre, (tester) async {
              ecran(tester, largeur: paysage ? h : l, hauteur: paysage ? l : h, echelle: echelle);
              simulerTelephone(systeme: systeme);
              preparer();
              preparerTelephone(serveur, nouvelle: nouvelle, autres: {ReglagesPointCaisse.cle: _json(reglages)});
              ApiService.client = serveur.clientMemoire();
              final erreurs = await releverErreurs(() async {
                await ecranConnecte(() => const ReglagesPointCaisseScreen())(tester, serveur);
                await tester.pump(const Duration(milliseconds: 300));
              });
              expect(erreurs, isEmpty, reason: erreurs.join('\n'));
              expect(tester.takeException(), isNull);
              expect(find.byKey(const Key('point_caisse_actif')), findsOneWidget);
              if (reglages == douzeHeures) {
                expect(find.byKey(const Key('point_caisse_inexacte')), findsOneWidget);
                expect(find.byKey(const Key('point_caisse_bloquees')), findsOneWidget);
                expect(find.text(TextesReglagesPointCaisse.maxAtteint), findsOneWidget);
              }
              final ecarts = await evaluerAccessibilite(tester);
              expect(ecarts, isEmpty, reason: ecarts.join('\n'));
              await tester.pumpWidget(const SizedBox());
              await tester.pump(const Duration(minutes: 1));
            });
          }
        }
      }
    }
  }

  for (final (nom, nouvelle, ecranReglages) in <(String, bool, Widget Function())>[
    ('Réglages (nouvelle interface)', true, () => const ReglagesScreen()),
    ('Configuration (ancienne interface)', false, () => const _Hote(child: SettingsScreen())),
  ]) {
    for (final echelle in echellesTexte) {
      testWidgets('entrée « Point de caisse » · $nom · 360×640 · texte ×$echelle', (tester) async {
        ecran(tester, largeur: 360, hauteur: 640, echelle: echelle);
        simulerTelephone();
        preparerTelephone(serveur, nouvelle: nouvelle);
        ApiService.client = serveur.clientMemoire();
        final erreurs = await releverErreurs(() async {
          await ecranConnecte(ecranReglages)(tester, serveur);
          await tester.scrollUntilVisible(find.byKey(const Key('reglages_point_caisse')), 200, scrollable: find.byType(Scrollable).first);
          await tester.pump(const Duration(milliseconds: 300));
        });
        expect(erreurs, isEmpty, reason: erreurs.join('\n'));
        expect(tester.getSize(find.byKey(const Key('reglages_point_caisse'))).height, greaterThanOrEqualTo(48));
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(minutes: 1));
      });
    }
  }
}

String _json(ReglagesPointCaisse r) =>
    '{"actif":${r.actif},"heures":[${r.heures.map((h) => '"${h.code}"').join(',')}],"montantVerrouille":${r.montantVerrouille}}';

/// La Configuration ouverte PAR-DESSUS un écran (comme depuis l'accueil) : l'entrée n'apparaît pas au premier lancement.
class _Hote extends StatefulWidget {
  final Widget child;
  const _Hote({required this.child});

  @override
  State<_Hote> createState() => _HoteState();
}

class _HoteState extends State<_Hote> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => widget.child)));
  }

  @override
  Widget build(BuildContext context) => const Scaffold(body: SizedBox());
}
