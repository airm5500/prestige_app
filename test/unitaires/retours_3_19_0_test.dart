// 3.19.0 — « Évolution du CA par mois » (demande du pharmacien), logique seule (données fictives) :
//  - lecture tolérante de GET /tableau-bord/evolution ({ annee, mois[12], precedente[12] }, route du tableau de bord web) ;
//  - assemblage N / N-1 (par défaut) et N / N-1 / N-2 / N-3 (« 3 dernières années », deux réponses) ;
//  - mois clos, mois en cours, mois à venir (non affichés pour N), comme le web ; écarts mensuels et cumul ;
//  - années demandées au serveur (N, et N-2 pour 3 ans) ; janvier (aucun mois clos) ; année du serveur ≠ téléphone ;
//  - données fictives de la démonstration : déterministes, même contrôle de l'année que le serveur ;
//  - absence de route retenue par serveur (RoutesServeur), sans rien perdre de l'état 3.17.x ;
//  - menu « Évolution du CA » : réservé aux responsables, onglet Analyses.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_app/demo/donnees/donnees_3_19_0.dart';
import 'package:prestige_app/donnees/routes_serveur.dart';
import 'package:prestige_app/nouvelle_interface/menus.dart';
import 'package:prestige_app/nouvelle_interface/vague4/ca_mensuel_vague4.dart';
import 'package:prestige_app/nouvelle_interface/vague4/donnees_ca_mensuel.dart';

List<int> douze(int base) => [for (var i = 0; i < 12; i++) base + i * 1000];

EvolutionCaServeur reponse(int annee, int base, int basePrec) => EvolutionCaServeur(annee, douze(base), douze(basePrec));

void main() {
  group('Lecture de /tableau-bord/evolution', () {
    test('format du serveur : annee, 12 mois, 12 mois de l\'année précédente', () {
      final r = EvolutionCaServeur.depuis({'success': true, 'annee': 2026, 'mois': douze(100), 'precedente': douze(50)}, 2026);
      expect(r.annee, 2026);
      expect(r.mois, douze(100));
      expect(r.precedente, douze(50));
    });

    test('tolérante : nombres en texte, liste courte complétée de 0, precedente absente, annee absente', () {
      final r = EvolutionCaServeur.depuis(const {'mois': ['1 000', '2000', 3000.4]}, 2025);
      expect(r.annee, 2025);
      expect(r.mois, [1000, 2000, 3000, 0, 0, 0, 0, 0, 0, 0, 0, 0]);
      expect(r.precedente, List.filled(12, 0));
    });

    test('liste trop longue : 12 premiers mois ; « mois » absent ou non liste : FormatException', () {
      final long = <String, dynamic>{'annee': 2026, 'mois': List.filled(14, 5)};
      expect(EvolutionCaServeur.depuis(long, 2026).mois, hasLength(12));
      expect(() => EvolutionCaServeur.depuis(const {'annee': 2026}, 2026), throwsFormatException);
      expect(() => EvolutionCaServeur.depuis(const {'annee': 2026, 'mois': 'x'}, 2026), throwsFormatException);
    });
  });

  group('Écarts', () {
    test('(N / référence - 1) × 100 ; sans référence positive : null', () {
      expect(ecartPourcent(110, 100), closeTo(10, 1e-9));
      expect(ecartPourcent(90, 100), closeTo(-10, 1e-9));
      expect(ecartPourcent(100, 100), 0);
      expect(ecartPourcent(100, 0), isNull);
      expect(ecartPourcent(100, -5), isNull);
      expect(ecartPourcent(null, 100), isNull);
      expect(ecartPourcent(100, null), isNull);
    });
  });

  group('Assemblage (par défaut : N-1)', () {
    final now = DateTime(2026, 11, 15);
    final d = CaMensuel.assembler([reponse(2026, 100000, 90000)], maintenant: now, comparaison: ComparaisonCa.anneePrecedente);

    test('années : N puis N-1 seulement', () {
      expect(d.annees.map((a) => a.annee), [2026, 2025]);
      expect(d.comparaison.libelle, 'N-1');
    });

    test('mois clos (janvier → octobre), novembre en cours, décembre à venir (non affiché pour N)', () {
      expect(d.moisCourant, 11);
      expect(d.moisClos, 10);
      expect([for (var i = 0; i < 12; i++) d.clos(i)], [...List.filled(10, true), false, false]);
      expect(d.enCours(10), isTrue);
      expect(d.aVenir(11), isTrue);
      expect(d.aVenir(10), isFalse);
      expect(d.courante.mois[11], isNull, reason: 'mois à venir : aucune valeur');
      expect(d.courante.mois[10], 110000, reason: 'mois en cours : valeur gardée (affichée « en cours »)');
      expect(d.comparees.single.mois.every((v) => v != null), isTrue, reason: 'année passée : 12 mois');
    });

    test('écart mensuel : mois clos seulement', () {
      final ref = d.comparees.single;
      expect(d.ecartMois(0, ref), closeTo((100000 / 90000 - 1) * 100, 1e-9));
      expect(d.ecartMois(9, ref), closeTo((109000 / 99000 - 1) * 100, 1e-9));
      expect(d.ecartMois(10, ref), isNull, reason: 'mois en cours : non comparé');
      expect(d.ecartMois(11, ref), isNull);
    });

    test('cumul des mois clos, même période pour N-1 ; total de l\'année N-1 entière', () {
      final ref = d.comparees.single;
      final cumulN = [for (var i = 0; i < 10; i++) 100000 + i * 1000].reduce((a, b) => a + b);
      final cumulRef = [for (var i = 0; i < 10; i++) 90000 + i * 1000].reduce((a, b) => a + b);
      expect(d.cumul(d.courante), cumulN);
      expect(d.cumul(ref), cumulRef);
      expect(d.ecartCumul(ref), closeTo((cumulN / cumulRef - 1) * 100, 1e-9));
      expect(ref.total, douze(90000).reduce((a, b) => a + b));
      expect(d.vide, isFalse);
    });
  });

  group('3 dernières années', () {
    final now = DateTime(2026, 11, 15);
    final d = CaMensuel.assembler([reponse(2026, 100000, 90000), reponse(2024, 80000, 70000)],
        maintenant: now, comparaison: ComparaisonCa.troisAns);

    test('N, N-1, N-2, N-3 superposées, la plus récente d\'abord', () {
      expect(d.annees.map((a) => a.annee), [2026, 2025, 2024, 2023]);
      expect(d.annees[2].mois.first, 80000);
      expect(d.annees[3].mois.first, 70000);
      expect(d.comparaison.libelle, '3 dernières années');
    });

    test('écarts de N par rapport à chaque année comparée', () {
      for (final ref in d.comparees) {
        expect(d.ecartMois(0, ref), closeTo((100000 / ref.mois[0]! - 1) * 100, 1e-9), reason: '${ref.annee}');
        expect(d.ecartCumul(ref), isNotNull);
      }
    });

    test('années demandées au serveur : N (N et N-1) et N-2 (N-2 et N-3), jamais au-delà de N-2 (borne du serveur)', () {
      expect(ApiCaMensuel.anneesDemandees(ComparaisonCa.anneePrecedente, now), [2026]);
      expect(ApiCaMensuel.anneesDemandees(ComparaisonCa.troisAns, now), [2026, 2024]);
    });

    test('réponse de N-2 manquante : N et N-1 seulement (aucune année inventée)', () {
      final p = CaMensuel.assembler([reponse(2026, 100000, 90000)], maintenant: now, comparaison: ComparaisonCa.troisAns);
      expect(p.annees.map((a) => a.annee), [2026, 2025]);
    });
  });

  group('Cas limites du calendrier', () {
    test('janvier : aucun mois clos, rien de comparé, janvier en cours', () {
      final d = CaMensuel.assembler([reponse(2027, 100, 90)], maintenant: DateTime(2027, 1, 3), comparaison: ComparaisonCa.anneePrecedente);
      expect(d.moisClos, 0);
      expect(d.enCours(0), isTrue);
      expect(d.ecartCumul(d.comparees.single), isNull);
      expect(d.ecartMois(0, d.comparees.single), isNull);
      expect(d.courante.mois.skip(1).every((v) => v == null), isTrue);
    });

    test('décembre : onze mois clos', () {
      final d = CaMensuel.assembler([reponse(2026, 100, 90)], maintenant: DateTime(2026, 12, 31), comparaison: ComparaisonCa.anneePrecedente);
      expect(d.moisClos, 11);
      expect(d.enCours(11), isTrue);
    });

    test('année du serveur en retard sur le téléphone (1er janvier) : année du serveur terminée, 12 mois clos', () {
      final d = CaMensuel.assembler([reponse(2026, 100, 90)], maintenant: DateTime(2027, 1, 1), comparaison: ComparaisonCa.anneePrecedente);
      expect(d.courante.annee, 2026);
      expect(d.moisCourant, 0);
      expect(d.moisClos, 12);
      expect(d.courante.mois.every((v) => v != null), isTrue);
    });

    test('aucune vente : vide', () {
      final d = CaMensuel.assembler([EvolutionCaServeur(2026, List.filled(12, 0), List.filled(12, 0))],
          maintenant: DateTime(2026, 6, 1), comparaison: ComparaisonCa.anneePrecedente);
      expect(d.vide, isTrue);
    });
  });

  group('Données fictives (démonstration, faux serveur)', () {
    final now = DateTime(2026, 11, 15);
    test('déterministes : deux lectures identiques', () {
      expect(Donnees3190.evolution('2026', maintenant: now), Donnees3190.evolution('2026', maintenant: now));
    });

    test('année en cours : mois à venir à 0, mois en cours partiel, mois clos complets ; N-1 complète', () {
      final r = Donnees3190.evolution('2026', maintenant: now);
      final mois = r['mois']! as List<int>;
      expect(mois[11], 0);
      expect(mois[10], lessThan(Donnees3190.caMois(2026, 10)));
      expect(mois[10], greaterThan(0));
      expect(mois[0], Donnees3190.caMois(2026, 0));
      expect((r['precedente']! as List<int>).every((v) => v > 0), isTrue);
    });

    test('même contrôle de l\'année que le serveur : hors [N-2, N] ou illisible → N', () {
      for (final a in ['2027', '2023', 'x', null]) {
        expect(Donnees3190.evolution(a, maintenant: now)['annee'], 2026, reason: '$a');
      }
      expect(Donnees3190.evolution('2024', maintenant: now)['annee'], 2024);
    });

    test('lisibles par l\'application, montants plausibles (millions de F), aucune année vide', () {
      final d = CaMensuel.assembler([
        EvolutionCaServeur.depuis(Donnees3190.evolution('2026', maintenant: now), 2026),
        EvolutionCaServeur.depuis(Donnees3190.evolution('2024', maintenant: now), 2024),
      ], maintenant: now, comparaison: ComparaisonCa.troisAns);
      expect(d.annees.map((a) => a.annee), [2026, 2025, 2024, 2023]);
      for (final a in d.comparees) {
        expect(a.total, greaterThan(100000000));
      }
      expect(d.ecartCumul(d.comparees.first), greaterThan(0), reason: 'croissance fictive de 6 % par an');
    });
  });

  group('Absence de route retenue (RoutesServeur)', () {
    test('absence par nom : récente pendant 24 h, puis non ; oubliée ; l\'état 3.17.x (tva, routes) conservé', () {
      final le = DateTime(2026, 11, 29, 10);
      final e = EtatRoutes(annoncees: const {'tva'}, tvaAbsenteLe: le, absentes: {'evolution': le});
      final j = EtatRoutes.deJson(e.versJson());
      expect(j.annoncees, {'tva'});
      expect(j.tvaAbsenteLe, le);
      expect(j.absenteLe('evolution'), le);
      expect(j.absenteRecente('evolution', le.add(const Duration(hours: 23))), isTrue);
      expect(j.absenteRecente('evolution', le.add(const Duration(hours: 25))), isFalse);
      expect(j.absenteRecente('autre', le), isFalse);
      expect(EtatRoutes.deJson({'routes': ['tva']}).absentes, isEmpty, reason: 'état 3.17.x relu sans absences');
      expect(EtatRoutes.deJson({'absentes': 'x'}).absentes, isEmpty);
    });
  });

  group('Menu', () {
    test('« Évolution du CA » : réservé aux responsables, famille Analyses (onglet Analyses, Tous les menus)', () {
      final m = menusModules.singleWhere((x) => x.titre == 'Évolution du CA');
      expect(m.responsables, isTrue);
      expect(m.famille, Famille.analyses);
      expect(famillesAnalyses, contains(m.famille));
      expect(m.ecran(), isA<CaMensuelScreen>());
      expect((m.ecran() as CaMensuelScreen).comparaisonInitiale, ComparaisonCa.anneePrecedente, reason: 'par défaut : N-1, comme le web');
    });

    test('couleurs des années distinctes, N en trait plein, les autres en pointillés', () {
      expect(couleursAnneesCa.toSet(), hasLength(4));
      expect(serieAnneeCa(0, 2026).pointilles, isFalse);
      for (var k = 1; k < 4; k++) {
        expect(serieAnneeCa(k, 2026 - k).pointilles, isTrue);
      }
    });
  });
}
