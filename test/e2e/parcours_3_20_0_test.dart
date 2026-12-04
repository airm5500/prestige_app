// 3.20.0 — menu « Ressources humaines », application ENTIÈRE (données fictives) :
//  - contre le faux serveur en HTTP réel : connexion → tableau de bord → « Tous les menus » → « Ressources humaines » :
//    « Présence du jour » (GET /rh/presence du jour), onglet « Congés et absences » (droits, demandes en attente,
//    traitées du mois), Valider avec confirmation DANS le bouton → UN POST, message ; onglet Équipe de l'accueil :
//    « Congés et absences » ouvre directement l'onglet ;
//  - droit RH refusé par le serveur : « Droit manquant », le menu n'est plus proposé ;
//  - en DÉMONSTRATION (aucune requête réseau) : onglet Équipe → Congés et absences → données fictives ; Valider →
//    « Indisponible en démonstration », rien n'est envoyé.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_app/demo/mode_demo.dart';
import 'package:prestige_app/interface_version.dart';
import 'package:prestige_app/nouvelle_interface/accueil_nouveau.dart';
import 'package:prestige_app/nouvelle_interface/menus.dart';
import 'package:prestige_app/nouvelle_interface/presentation.dart';
import 'package:prestige_app/nouvelle_interface/vague1/profil_acces.dart';
import 'package:prestige_app/nouvelle_interface/vague4/ressources_humaines_vague4.dart';
import 'package:prestige_app/presences/droits_rh.dart';

import '../support/application.dart';
import '../support/demo.dart' as demo;
import '../support/donnees_3_20_0.dart';
import '../support/donnees_fictives.dart';
import '../support/donnees_vague1.dart';
import '../support/faux_serveur_prestige.dart';
import '../support/nouvelle_interface.dart';
import '../support/polices.dart';
import 'parcours_3_11_0_test.dart' show retourSysteme, telephone, toucher;
import 'parcours_3_19_0_test.dart' show ouvrirParTousLesMenus;

final serveur = FauxServeurPrestige();

void main() {
  setUpAll(chargerPolicesReelles);

  group('Contre le faux serveur (HTTP réel)', () {
    setUp(() async {
      await serveur.demarrer();
      serveur.oublierRequetes();
      utiliserReseauReel();
      donneesAccueil(serveur);
      listesCommunesVague1(serveur);
    });
    tearDown(() async {
      restaurerClient();
      await serveur.arreter();
      serveur
        ..installerRoutesParDefaut()
        ..controlerSession = true
        ..parDefaut = ((_) => ReponseFausse.json(DonneesFictives.listeVide()));
      ProfilAcces.utilisateur.value = null;
    });

    testWidgets('Tous les menus → Ressources humaines : présence du jour, congés, Valider (confirmation dans le bouton)', (tester) async {
      telephone(tester);
      preparerNouvelle(serveur, p: Presentation.automatique, prefs: {PresentationPrefs.cleMigration: false});
      await tester.runAsync(InterfaceVersion.load);
      await jusquAccueilNouveau(tester);
      final presenceAvant = serveur.recues('/rh/presence').length;

      await ouvrirParTousLesMenus(tester, TextesRh.titreMenu);
      await attendreWidget(tester, find.byKey(const Key('presences_jour_liste')));
      expect(find.text(TextesRh.ongletPresence), findsWidgets);
      expect(serveur.recues('/rh/presence').length, presenceAvant + 1);
      expect(serveur.recues('/rh/presence').last.sessionEnvoyee, isNotNull, reason: 'session envoyée');
      await attendreWidget(tester, find.text(DonneesFictives.employe));

      await toucher(tester, find.byKey(const Key('onglet_menu_1')));
      final id = Donnees3200.enAttente.first;
      await attendreWidget(tester, find.byKey(Key('rh_valider_$id')));
      expect(serveur.recues('/rh/droits'), hasLength(1));
      expect(serveur.recues('/rh/absences'), hasLength(2));
      await tester.ensureVisible(find.byKey(Key('rh_valider_$id')));
      await toucher(tester, find.byKey(Key('rh_valider_$id')));
      expect(find.text('Confirmer la validation'), findsOneWidget);
      expect(serveur.recues('/rh/absences/$id/decision'), isEmpty);
      await toucher(tester, find.byKey(Key('rh_valider_$id')));
      await attendreWidget(tester, find.textContaining('Absence validée.'));
      expect(serveur.recues('/rh/absences/$id/decision').single.parametres, {'statut': 'VALIDE'});
      await retourSysteme(tester);
      await retourSysteme(tester);
      expect(find.byType(RessourcesHumainesScreen), findsNothing);

      // Onglet Équipe : « Congés et absences » ouvre directement le second onglet.
      await ouvrirOnglet(tester, 'Équipe');
      await stabiliser(tester, tours: 4);
      await toucher(tester, find.byKey(const Key('equipe_conges_absences')));
      await attendreWidget(tester, find.byKey(const Key('rh_conges_liste')));
      expect(find.byType(RessourcesHumainesScreen), findsOneWidget);
      await terminer(tester);
    });

    testWidgets('droit RH refusé : « Droit manquant », puis le menu n\'est plus proposé', (tester) async {
      const refus = {'success': false, 'msg': 'Vous n\'avez pas accès aux ressources humaines.'};
      serveur
        ..quand('/rh/presence', ReponseFausse.json(refus), methode: 'GET')
        ..quand('/rh/droits', ReponseFausse.json(refus), methode: 'GET')
        ..quand('/rh/absences', ReponseFausse.json(refus), methode: 'GET');
      telephone(tester);
      preparerNouvelle(serveur, p: Presentation.automatique, prefs: {PresentationPrefs.cleMigration: false});
      await tester.runAsync(InterfaceVersion.load);
      await jusquAccueilNouveau(tester);
      await ouvrirParTousLesMenus(tester, TextesRh.titreMenu);
      await attendreWidget(tester, find.textContaining('P_SM_RH'));
      expect(DroitsRh.gerer.value, isFalse);
      expect(menusAutorises().map((m) => m.titre), isNot(contains(TextesRh.titreMenu)));
      await terminer(tester);
    });
  });

  group('Démonstration', () {
    late HttpOverrides? precedent;
    late demo.ReseauInterdit reseau;
    setUp(() {
      precedent = HttpOverrides.current;
      reseau = demo.ReseauInterdit();
      HttpOverrides.global = reseau;
    });
    tearDown(() async {
      HttpOverrides.global = precedent;
      if (ModeDemo.estActif) await ModeDemo.quitter();
      ModeDemo.horloge = DateTime.now;
    });

    testWidgets('Équipe → Congés et absences : données fictives ; Valider refusé, rien envoyé', (tester) async {
      telephone(tester);
      final client = await demo.preparerInstallation();
      await lancerApplication(tester);
      await demo.pomper(tester, fois: 10);
      await demo.toucherDemo(tester);
      expect(find.byType(AccueilNouveau), findsOneWidget);
      await ouvrirOnglet(tester, 'Équipe');
      await demo.pomper(tester, fois: 10);
      await tester.tap(find.byKey(const Key('equipe_conges_absences')));
      await demo.pomper(tester, fois: 30);
      final id = Donnees3200.enAttente.first;
      expect(find.byKey(Key('rh_attente_$id')), findsOneWidget);
      expect(find.byKey(const Key('etat_erreur')), findsNothing);
      await tester.tap(find.byKey(Key('rh_valider_$id')));
      await demo.pomper(tester, fois: 3);
      await tester.tap(find.byKey(Key('rh_valider_$id')));
      await demo.pomper(tester, fois: 10);
      expect(find.text('Non enregistré : ${ModeDemo.messageIndisponible}'), findsOneWidget);
      expect(client.appels, isEmpty, reason: 'aucune requête par le client réel');
      expect(reseau.tentatives, isEmpty, reason: 'aucun client dart:io créé');
      await demo.finDemo(tester);
    });
  });
}
