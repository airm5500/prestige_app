// 3.20.0 — menu « Ressources humaines » contre le faux serveur (client HTTP en mémoire, horloge simulée, données
// fictives support/donnees_3_20_0.dart, format des routes RH du serveur : RhRessource.droits, .absences, .decider,
// .presence, branche PRES-/plan0312-lot-f-facture-ca-500136) :
//  - « Congés et absences » : à l'ouverture, UNE lecture de /rh/droits, UNE de /rh/absences?statut=DEMANDE (un an
//    en arrière, un an en avant) et UNE du mois (du / au, sans statut) ; compteurs ; demandes en attente (les plus
//    anciennes d'abord) ; traitées du mois avec qui a décidé ;
//  - Valider / Refuser : premier toucher → « Confirmer … » sans AUCUNE requête ; second toucher → UN POST
//    decision?statut=VALIDE|REFUSE, message du serveur, listes relues ; confirmation abandonnée après 6 s ;
//    refus du serveur (« pas le droit de valider ») → message sous la demande, boutons retirés ;
//  - `valider` faux, ou serveur ancien sans `gerer` : lecture seule, aucun bouton ;
//  - mois précédent / suivant : du / au du mois ;
//  - 404 → « Disponible avec une version plus récente du serveur. », Réessayer relit ; droit RH refusé → « Droit
//    manquant », le menu disparaît ; 500 → « Erreur du serveur » ;
//  - « Présence du jour » : vue Jour des Présences (GET /rh/presence?jour=), 404 → même message ;
//  - visibilité du menu selon le profil et les droits appris (aucune requête de plus à l'accueil).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_app/models/user_model.dart';
import 'package:prestige_app/nouvelle_interface/menus.dart';
import 'package:prestige_app/nouvelle_interface/vague1/profil_acces.dart';
import 'package:prestige_app/nouvelle_interface/vague4/ressources_humaines_vague4.dart';
import 'package:prestige_app/presences/droits_rh.dart';
import 'package:prestige_app/presences/presences_modeles.dart';

import '../support/donnees_3_20_0.dart';
import '../support/donnees_fictives.dart';
import '../support/faux_serveur_prestige.dart';
import '../support/polices.dart';
import 'retours_3_10_0_test.dart' show demonter, pomper, serveur;
import 'retours_3_16_0_test.dart' show cle, monterEcran;

/// Mardi 15/12/2026, 10 h : toutes les absences fictives tombent en décembre.
final maintenant = DateTime(2026, 12, 15, 10);

List<Map<String, String>> absences() => [for (final r in serveur.recues('/rh/absences')) r.parametres];
List<Map<String, String>> decisions(String id) => [for (final r in serveur.recues('/rh/absences/$id/decision')) r.parametres];

Future<void> ouvrirConges(WidgetTester tester) async {
  await monterEcran(tester, () => const RessourcesHumainesScreen(initial: 1), hauteur: 3000);
  await pomper(tester, 10);
}

Future<void> toucher(WidgetTester tester, String k, [int fois = 6]) async {
  await tester.ensureVisible(cle(k));
  await tester.pump();
  await tester.tap(cle(k));
  await pomper(tester, fois);
}

String mois(WidgetTester tester) => tester.widget<Text>(cle('rh_mois')).data!;

String libelle(WidgetTester tester, String k) {
  final b = find.descendant(of: cle(k), matching: find.byType(Text));
  return tester.widget<Text>(b.first).data!;
}

void main() {
  setUpAll(() async {
    await chargerPolicesReelles();
    await serveur.demarrer();
  });
  tearDownAll(serveur.arreter);
  setUp(() {
    Donnees3200.horloge = () => maintenant;
    HorlogePresences.maintenant = () => maintenant;
    serveur.installerRoutesParDefaut();
  });
  tearDown(() {
    Donnees3200.horloge = DateTime.now;
    HorlogePresences.maintenant = DateTime.now;
  });

  group('Congés et absences : lecture', () {
    testWidgets('ouverture : /rh/droits, en attente (±12 mois, statut=DEMANDE), mois en cours ; compteurs et cartes', (tester) async {
      await ouvrirConges(tester);
      expect(serveur.recues('/rh/droits'), hasLength(1));
      expect(absences(), hasLength(2));
      expect(absences(), containsAll([
        {'du': '2025-12-15', 'au': '2027-12-15', 'statut': 'DEMANDE'},
        {'du': '2026-12-01', 'au': '2026-12-31'},
      ]));
      expect(find.text('Demandes en attente (2)'.toUpperCase()), findsOneWidget);
      // Les plus anciennes demandées d'abord : ABS-1 (demandée le 13) avant ABS-2 (le 14).
      final y1 = tester.getTopLeft(cle('rh_attente_ABS-TEST-0001')).dy, y2 = tester.getTopLeft(cle('rh_attente_ABS-TEST-0002')).dy;
      expect(y1, lessThan(y2));
      expect(find.text('du 25/12/2026 au 29/12/2026 · 5 jours'), findsOneWidget);
      expect(find.text('le 18/12/2026 (après-midi) · ½ journée'), findsOneWidget);
      expect(find.text('Motif : Congé annuel'), findsOneWidget);
      expect(find.text('Demandée le 13/12/2026 à 09:14 par RESPONSABLE Fictif'), findsOneWidget);
      // Traitées du mois : 2 validées, 1 refusée, avec la décision.
      expect(cle('rh_traitee_ABS-TEST-0003'), findsOneWidget);
      expect(cle('rh_traitee_ABS-TEST-0004'), findsOneWidget);
      expect(cle('rh_traitee_ABS-TEST-0005'), findsOneWidget);
      expect(find.text('Validée'), findsNWidgets(2));
      expect(find.text('Refusée'), findsOneWidget);
      expect(find.text('le 14/12/2026 à 17:40 par PHARMACIEN Fictif'), findsOneWidget);
      expect(mois(tester), 'Décembre 2026');
      // Boutons : le compte peut valider (valider: true).
      expect(cle('rh_valider_ABS-TEST-0001'), findsOneWidget);
      expect(cle('rh_refuser_ABS-TEST-0001'), findsOneWidget);
      expect(cle('rh_conges_lecture_seule'), findsNothing);
      expect(DroitsRh.gerer.value, isTrue);
      expect(DroitsRh.valider, isTrue);
      expect(tester.takeException(), isNull);
      await demonter(tester);
    });

    testWidgets('mois précédent puis suivant : du / au du mois, en attente relues', (tester) async {
      await ouvrirConges(tester);
      serveur.oublierRequetes();
      await toucher(tester, 'rh_mois_precedent');
      expect(mois(tester), 'Novembre 2026');
      expect(absences(), anyElement(equals({'du': '2026-11-01', 'au': '2026-11-30'})));
      expect(find.byKey(const Key('rh_traitees_vide')), findsOneWidget);
      expect(find.text('Aucune absence en novembre 2026'), findsOneWidget);
      serveur.oublierRequetes();
      await toucher(tester, 'rh_mois_suivant');
      await toucher(tester, 'rh_mois_suivant');
      expect(mois(tester), 'Janvier 2027');
      expect(absences(), anyElement(equals({'du': '2027-01-01', 'au': '2027-01-31'})));
      await demonter(tester);
    });

    testWidgets('aucune demande en attente : état vide, aucun bouton', (tester) async {
      serveur.route('/rh/absences', (r) => ReponseFausse.json(r.parametres['statut'] == 'DEMANDE'
          ? {'success': true, 'data': <Object>[], 'total': 0}
          : Donnees3200.absences(r.parametres['du'], r.parametres['au'], r.parametres['statut'], maintenant: maintenant)), methode: 'GET');
      await ouvrirConges(tester);
      expect(cle('rh_attente_vide'), findsOneWidget);
      expect(find.text('Aucune demande en attente'), findsOneWidget);
      expect(find.byType(OutlinedButton), findsNWidgets(0), reason: 'ni Valider ni Refuser');
      await demonter(tester);
    });
  });

  group('Valider / Refuser (confirmation dans le bouton)', () {
    testWidgets('Valider : 1er toucher sans requête, 2e → UN POST statut=VALIDE, message, listes relues', (tester) async {
      await ouvrirConges(tester);
      expect(libelle(tester, 'rh_valider_ABS-TEST-0001'), 'Valider');
      await toucher(tester, 'rh_valider_ABS-TEST-0001', 2);
      expect(libelle(tester, 'rh_valider_ABS-TEST-0001'), 'Confirmer la validation');
      expect(libelle(tester, 'rh_refuser_ABS-TEST-0001'), 'Refuser');
      expect(decisions('ABS-TEST-0001'), isEmpty, reason: 'rien n\'est envoyé au premier toucher');
      expect(find.byType(AlertDialog), findsNothing, reason: 'aucune fenêtre');
      serveur.oublierRequetes();
      await toucher(tester, 'rh_valider_ABS-TEST-0001', 10);
      expect(decisions('ABS-TEST-0001'), [
        {'statut': 'VALIDE'}
      ]);
      expect(serveur.recues('/rh/absences/ABS-TEST-0001/decision').single.methode, 'POST');
      expect(find.text('EMPLOYEE Fictive Deux : Absence validée.'), findsOneWidget);
      expect(absences(), hasLength(2), reason: 'listes relues après la décision');
      await demonter(tester);
    });

    testWidgets('Refuser : confirmation, POST statut=REFUSE ; une autre demande annule la confirmation', (tester) async {
      await ouvrirConges(tester);
      await toucher(tester, 'rh_refuser_ABS-TEST-0002', 2);
      expect(libelle(tester, 'rh_refuser_ABS-TEST-0002'), 'Confirmer le refus');
      await toucher(tester, 'rh_refuser_ABS-TEST-0001', 2);
      expect(libelle(tester, 'rh_refuser_ABS-TEST-0002'), 'Refuser', reason: 'une seule confirmation à la fois');
      expect(libelle(tester, 'rh_refuser_ABS-TEST-0001'), 'Confirmer le refus');
      await toucher(tester, 'rh_refuser_ABS-TEST-0001', 10);
      expect(decisions('ABS-TEST-0001'), [
        {'statut': 'REFUSE'}
      ]);
      expect(decisions('ABS-TEST-0002'), isEmpty);
      expect(find.text('EMPLOYEE Fictive Deux : Absence refusée.'), findsOneWidget);
      await demonter(tester);
    });

    testWidgets('confirmation abandonnée après 6 s : le bouton redevient « Valider », aucune requête', (tester) async {
      await ouvrirConges(tester);
      await toucher(tester, 'rh_valider_ABS-TEST-0002', 2);
      expect(libelle(tester, 'rh_valider_ABS-TEST-0002'), 'Confirmer la validation');
      await tester.pump(const Duration(seconds: 7));
      expect(libelle(tester, 'rh_valider_ABS-TEST-0002'), 'Valider');
      await toucher(tester, 'rh_valider_ABS-TEST-0002', 2);
      expect(decisions('ABS-TEST-0002'), isEmpty);
      await demonter(tester);
    });

    testWidgets('refus du serveur (droit de valider retiré) : message sous la demande, boutons retirés', (tester) async {
      serveur.quand('/rh/absences/ABS-TEST-0001/decision',
          ReponseFausse.json({'success': false, 'msg': 'Vous n\'avez pas le droit de valider les congés et absences.'}),
          methode: 'POST');
      await ouvrirConges(tester);
      await toucher(tester, 'rh_valider_ABS-TEST-0001', 2);
      await toucher(tester, 'rh_valider_ABS-TEST-0001', 10);
      expect(decisions('ABS-TEST-0001'), hasLength(1));
      expect(find.text('Non enregistré : Vous n\'avez pas le droit de valider les congés et absences.'), findsOneWidget);
      expect(cle('rh_valider_ABS-TEST-0001'), findsNothing);
      expect(cle('rh_valider_ABS-TEST-0002'), findsNothing);
      expect(cle('rh_conges_lecture_seule'), findsOneWidget);
      expect(DroitsRh.valider, isFalse);
      await demonter(tester);
    });

    testWidgets('serveur en panne pendant la décision : message, la demande reste en attente', (tester) async {
      serveur.quand('/rh/absences/ABS-TEST-0002/decision', ReponseFausse.erreurServeur(), methode: 'POST');
      await ouvrirConges(tester);
      await toucher(tester, 'rh_refuser_ABS-TEST-0002', 2);
      await toucher(tester, 'rh_refuser_ABS-TEST-0002', 10);
      expect(cle('rh_refus_ABS-TEST-0002'), findsOneWidget);
      expect(cle('rh_attente_ABS-TEST-0002'), findsOneWidget);
      expect(cle('rh_refuser_ABS-TEST-0002'), findsOneWidget, reason: 'droit inchangé : on peut réessayer');
      await demonter(tester);
    });
  });

  group('Droits', () {
    testWidgets('valider: false → lecture seule, aucun bouton', (tester) async {
      serveur.quand('/rh/droits', ReponseFausse.json({'success': true, 'pointer': true, 'gerer': true, 'valider': false}), methode: 'GET');
      await ouvrirConges(tester);
      expect(cle('rh_attente_ABS-TEST-0001'), findsOneWidget);
      expect(cle('rh_valider_ABS-TEST-0001'), findsNothing);
      expect(cle('rh_refuser_ABS-TEST-0001'), findsNothing);
      expect(cle('rh_conges_lecture_seule'), findsOneWidget);
      await demonter(tester);
    });

    testWidgets('serveur plus ancien (/rh/droits sans « gerer ») : droit RH accordé, validation selon « valider »', (tester) async {
      serveur.quand('/rh/droits', ReponseFausse.json({'success': true, 'valider': true}), methode: 'GET');
      await ouvrirConges(tester);
      expect(DroitsRh.gerer.value, isTrue);
      expect(cle('rh_valider_ABS-TEST-0001'), findsOneWidget);
      await demonter(tester);
    });

    testWidgets('/rh/droits en échec : listes affichées, boutons cachés', (tester) async {
      serveur.quand('/rh/droits', ReponseFausse.erreurServeur(), methode: 'GET');
      await ouvrirConges(tester);
      expect(cle('rh_attente_ABS-TEST-0001'), findsOneWidget);
      expect(cle('rh_valider_ABS-TEST-0001'), findsNothing);
      await demonter(tester);
    });

    testWidgets('droit RH refusé : « Droit manquant », pas de Réessayer, menu retiré', (tester) async {
      const refus = {'success': false, 'msg': 'Vous n\'avez pas accès aux ressources humaines.'};
      serveur
        ..quand('/rh/droits', ReponseFausse.json(refus), methode: 'GET')
        ..quand('/rh/absences', ReponseFausse.json(refus), methode: 'GET');
      await ouvrirConges(tester);
      expect(cle('erreur_droit'), findsOneWidget);
      expect(find.textContaining('P_SM_RH'), findsOneWidget);
      expect(cle('bouton_reessayer'), findsNothing);
      expect(DroitsRh.gerer.value, isFalse);
      expect(menusAutorises().map((m) => m.titre), isNot(contains(TextesRh.titreMenu)));
      await demonter(tester);
    });
  });

  group('Serveur sans les routes, pannes', () {
    testWidgets('404 de /rh/absences : « Disponible avec une version plus récente du serveur. », Réessayer relit', (tester) async {
      serveur.quand('/rh/absences', ReponseFausse.introuvable(), methode: 'GET');
      await ouvrirConges(tester);
      expect(cle('rh_route_absente'), findsOneWidget);
      expect(find.text(TextesRh.routeAbsente), findsOneWidget);
      serveur.installerRoutesParDefaut();
      serveur.oublierRequetes();
      await toucher(tester, 'bouton_reessayer', 10);
      expect(absences(), hasLength(2));
      expect(cle('rh_attente_ABS-TEST-0001'), findsOneWidget);
      await demonter(tester);
    });

    testWidgets('500 : « Erreur du serveur » et Réessayer', (tester) async {
      serveur.quand('/rh/absences', ReponseFausse.erreurServeur(), methode: 'GET');
      await ouvrirConges(tester);
      expect(cle('erreur_serveur'), findsOneWidget);
      expect(cle('bouton_reessayer'), findsOneWidget);
      await demonter(tester);
    });

    testWidgets('réponse illisible : message, jamais « aucune demande »', (tester) async {
      serveur.quand('/rh/absences', ReponseFausse.json({'success': true, 'data': 'pas une liste'}), methode: 'GET');
      await ouvrirConges(tester);
      expect(cle('etat_erreur'), findsOneWidget);
      expect(cle('rh_attente_vide'), findsNothing);
      await demonter(tester);
    });

    testWidgets('lignes incomplètes : affichées sans planter, jamais proposées à la décision sans identifiant', (tester) async {
      serveur.quand(
          '/rh/absences',
          ReponseFausse.json({
            'success': true,
            'data': [
              {'statut': 'DEMANDE', 'type': 'INCONNU_X'},
              {'id': 'ABS-TEST-9', 'statut': 'DEMANDE', 'employe': 'EMPLOYE Fictif Neuf', 'debut': 'n/a', 'jours': '2'},
            ]
          }),
          methode: 'GET');
      await ouvrirConges(tester);
      expect(find.text('Employé sans nom'), findsWidgets);
      expect(find.text('Inconnu x'), findsWidgets);
      expect(cle('rh_valider_ABS-TEST-9'), findsWidgets);
      expect(find.byKey(const Key('rh_valider_')), findsNothing);
      expect(tester.takeException(), isNull);
      await demonter(tester);
    });
  });

  group('Présence du jour (vue Jour des Présences)', () {
    testWidgets('onglet ouvert par défaut : GET /rh/presence?jour= du jour, liste et compteurs', (tester) async {
      await monterEcran(tester, () => const RessourcesHumainesScreen(), hauteur: 2000);
      await pomper(tester, 10);
      expect(serveur.recues('/rh/presence').single.parametres, {'jour': '2026-12-15'});
      expect(find.text(DonneesFictives.employe), findsOneWidget);
      expect(find.text('Présents'), findsOneWidget);
      expect(serveur.recues('/rh/absences'), isEmpty, reason: 'onglet Congés construit au premier passage seulement');
      await tester.tap(cle('onglet_menu_1'));
      await pomper(tester, 10);
      expect(serveur.recues('/rh/absences'), hasLength(2));
      await tester.tap(cle('onglet_menu_0'));
      await pomper(tester, 4);
      expect(serveur.recues('/rh/presence'), hasLength(1), reason: 'état gardé : aucune relecture');
      await tester.tap(cle('rh_presence_actualiser'));
      await pomper(tester, 6);
      expect(serveur.recues('/rh/presence'), hasLength(2));
      await demonter(tester);
    });

    testWidgets('404 de /rh/presence : « Disponible avec une version plus récente du serveur. »', (tester) async {
      serveur.quand('/rh/presence', ReponseFausse.introuvable(), methode: 'GET');
      await monterEcran(tester, () => const RessourcesHumainesScreen(), hauteur: 2000);
      await pomper(tester, 10);
      expect(find.text(TextesRh.routeAbsente), findsOneWidget);
      await demonter(tester);
    });
  });

  group('Visibilité du menu (aucune requête de plus)', () {
    AppUser compte({required bool responsable}) => AppUser.fromJson({
          ...DonneesFictives.utilisateur(),
          'xtypeuser': responsable ? 'dashboard' : 'mainmenumanager',
        });
    bool visible() => menusAutorises().any((m) => m.titre == TextesRh.titreMenu);

    tearDown(() => ProfilAcces.utilisateur.value = null);

    test('administrateur / pharmacien : visible tant que le serveur n\'a rien dit, caché dès un refus', () {
      ProfilAcces.utilisateur.value = compte(responsable: true);
      expect(DroitsRh.gerer.value, isNull);
      expect(visible(), isTrue);
      DroitsRh.noterAcces(false);
      expect(visible(), isFalse);
      DroitsRh.noterAcces(true);
      expect(visible(), isTrue);
    });

    test('autre profil : caché, sauf si le serveur a accepté une route RH pendant la session', () {
      ProfilAcces.utilisateur.value = compte(responsable: false);
      expect(visible(), isFalse);
      DroitsRh.noterAcces(true);
      expect(visible(), isTrue);
    });

    test('nouvelle connexion : les droits appris sont oubliés', () {
      ProfilAcces.utilisateur.value = compte(responsable: true);
      DroitsRh.noterAcces(false);
      DroitsRh.valider = false;
      ProfilAcces.utilisateur.value = compte(responsable: true);
      expect(DroitsRh.gerer.value, isNull);
      expect(DroitsRh.valider, isNull);
      expect(visible(), isTrue);
      ProfilAcces.utilisateur.value = null;
      expect(DroitsRh.gerer.value, isNull);
    });

    test('le menu est dans la famille Équipe, avec l\'icône illustrée « equipe »', () {
      final m = menusModules.singleWhere((m) => m.titre == TextesRh.titreMenu);
      expect(m.famille, Famille.equipe);
      expect(m.question, Question.equipe);
      expect(m.droitRh, isTrue);
    });
  });
}
