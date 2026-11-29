// 3.19.0 — « Évolution du CA par mois » contre le faux serveur (client HTTP en mémoire, horloge simulée, données
// fictives support/donnees_3_19_0.dart, format de GET /tableau-bord/evolution du serveur du 29/11) :
//  - ouverture : UNE requête annee=N&frais=0 ; N comparé à N-1 (défaut, comme le web) ; mois clos chiffrés et
//    comparés, mois en cours « (en cours) », mois à venir « à venir » ; cumul de janvier au dernier mois clos ;
//  - « 3 dernières années » : UNE requête de plus (annee=N-2), N lu dans le cache ; retour à N-1 : aucune requête ;
//    N, N-1, N-2, N-3 affichées, écarts de N par rapport à chacune ;
//  - ⟳ : frais=1 ;
//  - serveur sans la route (404) : « Disponible avec une version plus récente du serveur », retenu (aucune requête à la
//    réouverture), Réessayer relit ; 500, calcul en échec (success:false, erreur:true), réponse illisible, 401 ;
//  - onglet Pilotage : bouton « Évolution du CA par mois » → l'écran.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_app/nouvelle_interface/composants.dart' show formaterMontant;
import 'package:prestige_app/nouvelle_interface/vague2/pilotage_vague2.dart';
import 'package:prestige_app/nouvelle_interface/vague4/ca_mensuel_vague4.dart';
import 'package:prestige_app/nouvelle_interface/vague4/donnees_ca_mensuel.dart';

import '../support/donnees_3_19_0.dart';
import '../support/faux_serveur_prestige.dart';
import '../support/polices.dart';
import 'retours_3_10_0_test.dart' show demonter, pomper, serveur;
import 'retours_3_16_0_test.dart' show cle, monterEcran;

const route = '/tableau-bord/evolution';
final maintenant = DateTime(2026, 11, 15, 10);

List<Map<String, String>> recues() => [for (final r in serveur.recues(route)) r.parametres];

String texte(WidgetTester tester, String k) => tester.widget<Text>(find.byKey(Key(k), skipOffstage: false)).data!;

Future<void> ouvrir(WidgetTester tester, {ComparaisonCa initiale = ComparaisonCa.anneePrecedente}) async {
  await monterEcran(tester, () => CaMensuelScreen(maintenant: () => maintenant, comparaisonInitiale: initiale), hauteur: 4000);
  await pomper(tester, 20);
}

Future<void> toucher(WidgetTester tester, String k) async {
  await tester.ensureVisible(cle(k));
  await tester.pump();
  await tester.tap(cle(k));
  await pomper(tester, 20);
}

void main() {
  setUpAll(() async {
    await chargerPolicesReelles();
    await serveur.demarrer();
  });
  tearDownAll(serveur.arreter);
  setUp(() {
    Donnees3190.horloge = () => maintenant;
    serveur.installerRoutesParDefaut();
    ApiCaMensuel.cache.vider();
  });
  tearDown(() => Donnees3190.horloge = DateTime.now);

  group('Par défaut : année en cours comparée à N-1 (comme le tableau de bord web)', () {
    testWidgets('une requête annee=2026&frais=0 ; mois clos, en cours, à venir ; cumul et écarts', (tester) async {
      await ouvrir(tester);
      expect(recues(), [
        {'annee': '2026', 'frais': '0'}
      ]);
      expect(find.text('2026 comparé à 2025'), findsOneWidget);
      expect(tester.widget<ChoiceChip>(cle('ca_mensuel_anneePrecedente')).selected, isTrue);
      expect(find.text('Cumul de janvier à octobre 2026'), findsOneWidget);
      final cumul = [for (var m = 0; m < 10; m++) Donnees3190.caMois(2026, m)].reduce((a, b) => a + b);
      expect(texte(tester, 'ca_mensuel_cumul_valeur'), formaterMontant(cumul));
      final cumulPrec = [for (var m = 0; m < 10; m++) Donnees3190.caMois(2025, m)].reduce((a, b) => a + b);
      expect(find.text('2025, même période : ${formaterMontant(cumulPrec)}'), findsOneWidget);
      expect(cle('ca_mensuel_ecart_cumul_2025'), findsOneWidget);
      expect(texte(tester, 'ca_mensuel_valeur_0'), '2026 : ${formaterMontant(Donnees3190.caMois(2026, 0))}');
      expect(texte(tester, 'ca_mensuel_valeur_10'), endsWith('(en cours)'));
      expect(texte(tester, 'ca_mensuel_valeur_11'), '2026 : à venir');
      expect(find.text('2025 : ${formaterMontant(Donnees3190.caMois(2025, 11))}', skipOffstage: false), findsOneWidget);
      for (var i = 0; i < 10; i++) {
        expect(find.byKey(Key('ca_mensuel_ecart_${i}_2025'), skipOffstage: false), findsOneWidget, reason: 'mois clos $i');
      }
      expect(find.byKey(const Key('ca_mensuel_ecart_10_2025'), skipOffstage: false), findsNothing, reason: 'mois en cours non comparé');
      expect(find.byKey(const Key('ca_mensuel_ecart_11_2025'), skipOffstage: false), findsNothing);
      expect(find.textContaining('2024 :', skipOffstage: false), findsNothing);
      expect(cle('ca_mensuel_courbes'), findsOneWidget);
      expect(cle('ca_mensuel_mois_en_cours'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await demonter(tester);
    });
  });

  group('Bascule N-1 / 3 dernières années', () {
    testWidgets('3 ans : une seule requête de plus (annee=2024) ; 4 années ; retour à N-1 sans requête', (tester) async {
      await ouvrir(tester);
      await toucher(tester, 'ca_mensuel_troisAns');
      expect(recues(), [
        {'annee': '2026', 'frais': '0'},
        {'annee': '2024', 'frais': '0'},
      ]);
      expect(find.text('2026 comparé à 2025, 2024, 2023'), findsOneWidget);
      for (final a in [2025, 2024, 2023]) {
        expect(find.textContaining('$a, même période'), findsOneWidget, reason: '$a');
        expect(find.byKey(Key('ca_mensuel_ecart_0_$a'), skipOffstage: false), findsOneWidget, reason: '$a');
        expect(find.text('$a : ${formaterMontant(Donnees3190.caMois(a, 0))}', skipOffstage: false), findsOneWidget, reason: '$a');
      }
      expect(find.text('2023', skipOffstage: false), findsWidgets, reason: 'légende');
      await toucher(tester, 'ca_mensuel_anneePrecedente');
      expect(recues(), hasLength(2), reason: 'déjà lu : aucune requête');
      expect(find.textContaining('2024, même période'), findsNothing);
      await toucher(tester, 'ca_mensuel_troisAns');
      expect(recues(), hasLength(2));
      await demonter(tester);
    });

    testWidgets('ouvert directement en 3 ans : deux requêtes en parallèle (2026 et 2024)', (tester) async {
      await ouvrir(tester, initiale: ComparaisonCa.troisAns);
      expect(recues().map((p) => p['annee']).toSet(), {'2026', '2024'});
      expect(recues(), hasLength(2));
      await demonter(tester);
    });

    testWidgets('⟳ : relecture frais=1 des années affichées', (tester) async {
      await ouvrir(tester, initiale: ComparaisonCa.troisAns);
      await toucher(tester, 'ca_mensuel_actualiser');
      expect(recues().skip(2).map((p) => '${p['annee']}|${p['frais']}').toSet(), {'2026|1', '2024|1'});
      await demonter(tester);
    });
  });

  group('Serveur sans la route, erreurs', () {
    testWidgets('404 retenu : une deuxième ouverture n\'envoie rien ; Réessayer (frais) relit, la route revenue s\'affiche', (tester) async {
      serveur.quand(route, ReponseFausse.introuvable(), methode: 'GET');
      await monterEcran(tester, () => _DeuxOuvertures(maintenant), hauteur: 4000);
      await pomper(tester, 20);
      await tester.tap(cle('ouvrir_ca'));
      await pomper(tester, 20);
      expect(find.text(RouteCaMensuelAbsente.titre), findsOneWidget);
      expect(recues(), hasLength(1));
      await tester.binding.handlePopRoute();
      await pomper(tester, 10);
      await tester.tap(cle('ouvrir_ca'));
      await pomper(tester, 20);
      expect(find.text(RouteCaMensuelAbsente.titre), findsOneWidget);
      expect(recues(), hasLength(1), reason: 'absence retenue : aucune requête');
      serveur.installerRoutesParDefaut();
      await toucher(tester, 'bouton_reessayer');
      expect(recues(), hasLength(2));
      expect(recues().last['frais'], '1');
      expect(find.text('Cumul de janvier à octobre 2026'), findsOneWidget);
      await demonter(tester);
    });

    testWidgets('500 : erreur du serveur, Réessayer', (tester) async {
      serveur.quand(route, ReponseFausse.erreurServeur(), methode: 'GET');
      await ouvrir(tester);
      expect(cle('etat_erreur'), findsOneWidget);
      expect(cle('bouton_reessayer'), findsOneWidget);
      expect(find.text(RouteCaMensuelAbsente.titre), findsNothing);
      serveur.installerRoutesParDefaut();
      await toucher(tester, 'bouton_reessayer');
      expect(find.text('Cumul de janvier à octobre 2026'), findsOneWidget);
      await demonter(tester);
    });

    testWidgets('calcul en échec ({success:false, erreur:true}) : message du calcul', (tester) async {
      serveur.quand(route, ReponseFausse.json({'success': false, 'erreur': true, 'annee': 2026}), methode: 'GET');
      await ouvrir(tester);
      expect(find.textContaining('n\'a pas pu calculer le chiffre d\'affaires mensuel'), findsOneWidget);
      await demonter(tester);
    });

    testWidgets('réponse illisible (sans « mois ») : réponse inattendue', (tester) async {
      serveur.quand(route, ReponseFausse.json({'success': true, 'annee': 2026}), methode: 'GET');
      await ouvrir(tester);
      expect(find.textContaining('Réponse inattendue du serveur pour le chiffre d\'affaires mensuel'), findsOneWidget);
      await demonter(tester);
    });

    testWidgets('3 ans, N-2 en échec : erreur affichée, N-1 reste disponible sans requête', (tester) async {
      await ouvrir(tester);
      serveur.route(route, (r) => r.parametres['annee'] == '2024' ? ReponseFausse.erreurServeur() : ReponseFausse.json(Donnees3190.evolution(r.parametres['annee'])),
          methode: 'GET');
      await toucher(tester, 'ca_mensuel_troisAns');
      expect(cle('etat_erreur'), findsOneWidget);
      await toucher(tester, 'ca_mensuel_anneePrecedente');
      expect(find.text('Cumul de janvier à octobre 2026'), findsOneWidget);
      expect(recues(), hasLength(2));
      await demonter(tester);
    });

    testWidgets('aucune vente : « Aucune vente »', (tester) async {
      serveur.quand(route, ReponseFausse.json({'success': true, 'annee': 2026, 'mois': List.filled(12, 0), 'precedente': List.filled(12, 0)}),
          methode: 'GET');
      await ouvrir(tester);
      expect(find.text('Aucune vente'), findsOneWidget);
      await demonter(tester);
    });
  });

  group('Onglet Pilotage', () {
    testWidgets('bouton « Évolution du CA par mois » → écran (N-1 par défaut)', (tester) async {
      await monterEcran(tester, () => Scaffold(body: OngletPilotageAccueil(maintenant: () => maintenant)), hauteur: 4000);
      await pomper(tester, 20);
      await tester.ensureVisible(cle('pilotage_ca_mensuel'));
      await tester.tap(cle('pilotage_ca_mensuel'));
      await pomper(tester, 20);
      expect(find.byType(CaMensuelScreen), findsOneWidget);
      expect(recues().single['annee'], '${DateTime.now().year}');
      await demonter(tester);
    });
  });
}

class _DeuxOuvertures extends StatelessWidget {
  final DateTime m;
  const _DeuxOuvertures(this.m);
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            key: const Key('ouvrir_ca'),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => CaMensuelScreen(maintenant: () => m))),
            child: const Text('Ouvrir'),
          ),
        ),
      );
}
