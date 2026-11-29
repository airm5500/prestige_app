// ERGONOMIE — « Évolution du CA par mois » (3.19.0), polices réelles, données fictives : petit téléphone 320 dp, les
// appareils de l'officine (téléphones 360 et 411 dp, Sunmi 720 × 1440 et 1080 × 1920 px, tablette 1280 × 800 dp),
// texte ×1 et ×1,3, en N-1 (défaut) et en « 3 dernières années » :
//  - puces de comparaison, cumul, légende et cartes des mois entièrement dans l'écran (aucun débordement, aucune
//    exception, jusqu'en bas de la liste) ; cibles tactiles et contraste (guides d'accessibilité) ;
//  - couleurs des années distinctes et lisibles sur fond blanc (contraste ≥ 3:1, éléments graphiques) ;
//  - serveur sans la route : message lisible, bouton Réessayer ≥ 48 dp.
// Le rendu générique (toutes tailles, contraste, cibles) est aussi vérifié par affichage_nouvelle_interface_test.dart
// (cas « 3.19.0 », support/cas_retours_3_19_0.dart).
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_app/nouvelle_interface/vague4/ca_mensuel_vague4.dart';
import 'package:prestige_app/nouvelle_interface/vague4/donnees_ca_mensuel.dart';

import '../support/ergonomie.dart';
import '../support/faux_serveur_prestige.dart';
import '../support/nouvelle_interface.dart';
import '../support/performance.dart';
import '../support/polices.dart';

final serveur = FauxServeurPrestige();

Finder cle(String k) => find.byKey(Key(k));

const appareils = <ProfilAppareil>[
  ProfilAppareil('Petit téléphone 320×640 dp', Size(640, 1280), 2.0),
  ...profilsAppareils,
];

void dansLEcran(WidgetTester tester, Finder f, String quoi) {
  final largeur = tester.view.physicalSize.width / tester.view.devicePixelRatio;
  for (final e in f.evaluate()) {
    final r = tester.getRect(find.byElementPredicate((x) => identical(x, e)));
    expect(r.left, greaterThanOrEqualTo(-0.5), reason: quoi);
    expect(r.right, lessThanOrEqualTo(largeur + 0.5), reason: quoi);
  }
}

double luminance(Color c) {
  double canal(double v) => v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * canal(c.r) + 0.7152 * canal(c.g) + 0.0722 * canal(c.b);
}

double contrasteSurBlanc(Color c) => (1.0 + 0.05) / (luminance(c) + 0.05);

Future<void> jusquEnBas(WidgetTester tester) async {
  for (var i = 0; i < 14; i++) {
    await tester.drag(cle('defilement_module'), const Offset(0, -900));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
  }
  await tester.pump(const Duration(milliseconds: 300));
}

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

  test('couleurs des années : 4 couleurs distinctes, contraste ≥ 3:1 sur blanc', () {
    expect(couleursAnneesCa.toSet(), hasLength(4));
    for (final c in couleursAnneesCa) {
      expect(contrasteSurBlanc(c), greaterThanOrEqualTo(3.0), reason: '$c');
    }
  });

  for (final profil in appareils) {
    for (final echelle in echellesTexte) {
      for (final c in ComparaisonCa.values) {
        testWidgets('$profil · texte ×$echelle · ${c.libelle} : rien ne déborde, cibles et contraste', (tester) async {
          simulerAppareil(tester, profil, echelle);
          preparerNouvelle(serveur);
          await ouvrirEcran(tester, serveur, CaMensuelScreen(comparaisonInitiale: c), pret: cle('ca_mensuel_cumul'));
          expect(tester.takeException(), isNull);
          dansLEcran(tester, cle('ca_mensuel_anneePrecedente'), 'puce N-1');
          dansLEcran(tester, cle('ca_mensuel_troisAns'), 'puce 3 ans');
          dansLEcran(tester, cle('ca_mensuel_cumul'), 'cumul');
          dansLEcran(tester, cle('ca_mensuel_reference'), 'années comparées');
          for (final k in ['ca_mensuel_anneePrecedente', 'ca_mensuel_troisAns']) {
            final t = tester.getSize(cle(k));
            expect(t.height, greaterThanOrEqualTo(40 * facteurEcran(tester)), reason: '$k : hauteur ${t.height}');
          }
          final ecarts = await evaluerAccessibilite(tester);
          expect(ecarts, isEmpty, reason: ecarts.join('\n'));
          await tester.ensureVisible(cle('ca_mensuel_legende'));
          await tester.pump();
          dansLEcran(tester, cle('ca_mensuel_legende'), 'légende');
          await jusquEnBas(tester);
          dansLEcran(tester, find.byKey(const Key('ca_mensuel_mois_11')), 'décembre');
          dansLEcran(tester, cle('ca_mensuel_note'), 'note');
          final ecartsBas = await evaluerAccessibilite(tester);
          expect(ecartsBas, isEmpty, reason: ecartsBas.join('\n'));
          await fermerApplication(tester);
        });
      }
    }
  }

  for (final profil in [appareils.first, profilsAppareils[2], profilsAppareils.last]) {
    testWidgets('$profil · texte ×1,3 · serveur sans la route : message lisible, Réessayer ≥ 48 dp', (tester) async {
      simulerAppareil(tester, profil, 1.3);
      preparerNouvelle(serveur);
      serveur.quand(ApiCaMensuel.route, ReponseFausse.introuvable(), methode: 'GET');
      await ouvrirEcran(tester, serveur, const CaMensuelScreen(), pret: find.text(RouteCaMensuelAbsente.message));
      dansLEcran(tester, find.text(RouteCaMensuelAbsente.message), 'message');
      expect(tester.getSize(cle('bouton_reessayer')).height, greaterThanOrEqualTo(48 * facteurEcran(tester) - 0.5));
      expect(tester.takeException(), isNull);
      await fermerApplication(tester);
    });
  }
}
