// 3.22.0 — point de caisse, application ENTIÈRE contre le faux serveur en HTTP RÉEL (données FICTIVES ; notifications
// et réveils du téléphone simulés, support/point_caisse_tests.dart) :
//  - nouvelle interface : connexion → Réglages → « Point de caisse » : désactivé par défaut ; activé → autorisation
//    demandée, un réveil par heure ; heure retirée → réveil annulé ; « montant sur l'écran verrouillé » ;
//  - réveil (comme l'isolat d'arrière-plan) avec la session de la connexion : « Point de caisse 12 h » /
//    « 1 234 500 F, 87 ventes », écran verrouillé masqué ; toucher la notification → récap de caisse ;
//  - application lancée PAR la notification : écran de connexion d'abord, récap de caisse juste après la connexion ;
//  - ancienne interface : entrée dans la Configuration, toucher → récap de caisse d'origine ;
//  - après une déconnexion (cookie effacé) : annonce SANS montant, aucune requête ;
//  - iPhone : notifications quotidiennes au texte fixe, aucun réglage d'écran verrouillé.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_app/interface_version.dart';
import 'package:prestige_app/nouvelle_interface/modules/recap_caisse_nouveau.dart';
import 'package:prestige_app/nouvelle_interface/presentation.dart';
import 'package:prestige_app/nouvelle_interface/reglages_nouveaux.dart';
import 'package:prestige_app/nouvelle_interface/vague1/profil_acces.dart';
import 'package:prestige_app/plateforme/capacites.dart';
import 'package:prestige_app/point_caisse/point_caisse.dart';
import 'package:prestige_app/point_caisse/reglages_point_caisse.dart';
import 'package:prestige_app/point_caisse/reglages_point_caisse_screen.dart';
import 'package:prestige_app/screens/login_screen.dart';
import 'package:prestige_app/screens/recap_caisse_screen.dart';
import 'package:prestige_app/screens/settings_screen.dart';

import '../support/application.dart';
import '../support/donnees_fictives.dart';
import '../support/faux_serveur_prestige.dart';
import '../support/nouvelle_interface.dart';
import '../support/point_caisse_tests.dart';
import '../support/polices.dart';
import 'parcours_3_11_0_test.dart' show telephone, toucher;
import 'parcours_application_test.dart' show jusquAccueil;

final serveur = FauxServeurPrestige();

/// Fait défiler les Réglages jusqu'à [cle] (liste construite à la demande), puis la touche.
Future<void> toucherDansReglages(WidgetTester tester, String cle) async {
  await tester.scrollUntilVisible(find.byKey(Key(cle)), 300,
      scrollable: find.descendant(of: find.byType(ReglagesScreen), matching: find.byType(Scrollable)).first);
  await toucher(tester, find.byKey(Key(cle)));
}

Future<void> ouvrirPointCaisseNouvelle(WidgetTester tester) async {
  await toucherReglages(tester);
  await toucherDansReglages(tester, 'reglages_point_caisse');
  await attendreWidget(tester, find.byType(ReglagesPointCaisseScreen));
  await stabiliser(tester, tours: 4);
}

/// Le réveil programmé [id], exécuté comme par l'isolat d'arrière-plan.
Future<void> reveiller(WidgetTester tester, int id) async {
  final r = alarmes.programmes[id]!;
  await tester.runAsync(() => r.reveil(id, r.parametres));
  await stabiliser(tester, tours: 2);
}

void main() {
  setUpAll(chargerPolicesReelles);

  setUp(() async {
    await serveur.demarrer();
    serveur.oublierRequetes();
    utiliserReseauReel();
    donneesAccueil(serveur);
    serveur.quand('/caisse/fetch-tickez', ReponseFausse.json(ticketZFictif(ventes: 87)), methode: 'POST');
    simulerTelephone();
  });
  tearDown(() async {
    restaurerClient();
    await serveur.arreter();
    serveur
      ..installerRoutesParDefaut()
      ..controlerSession = true
      ..parDefaut = ((_) => ReponseFausse.json(DonneesFictives.listeVide()));
    ProfilAcces.utilisateur.value = null;
    oublierSimulation();
  });

  testWidgets('nouvelle interface : Réglages → Point de caisse → activé, heures, réveil chiffré, toucher → récap de caisse', (tester) async {
    telephone(tester);
    preparerNouvelle(serveur, p: Presentation.compact);
    await tester.runAsync(InterfaceVersion.load);
    await jusquAccueilNouveau(tester);
    expect(alarmes.appels + plateforme.appels, 0, reason: 'point de caisse jamais réglé : rien au lancement');

    await ouvrirPointCaisseNouvelle(tester);
    expect(tester.widget<SwitchListTile>(find.byKey(const Key('point_caisse_actif'))).value, isFalse, reason: 'désactivé par défaut');
    expect(tester.widget<SwitchListTile>(find.byKey(const Key('point_caisse_verrouille'))).value, isFalse, reason: 'montant masqué par défaut');
    expect(find.text('12 h'), findsOneWidget);
    expect(find.text('19 h'), findsOneWidget);

    await toucher(tester, find.byKey(const Key('point_caisse_actif')));
    await attendreQue(tester, () => alarmes.programmes.length == 2, raison: 'réveils programmés');
    expect(plateforme.demandesAutorisation, 1, reason: 'autorisation des notifications demandée à l\'activation');
    expect(find.byKey(const Key('point_caisse_exacte')), findsOneWidget);
    expect((await tester.runAsync(ReglagesPointCaisse.charger))!.actif, isTrue);

    await toucher(tester, find.byKey(const Key('point_caisse_retirer_19:00')));
    await attendreQue(tester, () => alarmes.programmes.length == 1, raison: 'réveil de 19 h annulé');
    expect(find.text('19 h'), findsNothing);
    expect(alarmes.programmes[PointCaisse.idBase]!.parametres['h'], 12);

    // Réveil de 12 h (session de la connexion) : chiffres du jour, montant masqué sur l'écran verrouillé.
    final midi = DateTime.fromMillisecondsSinceEpoch(alarmes.programmes[PointCaisse.idBase]!.parametres['prevu'] as int);
    PointCaisse.horloge = () => midi.add(const Duration(seconds: 3));
    serveur.oublierRequetes();
    await reveiller(tester, PointCaisse.idBase);
    final n = plateforme.affichees.single;
    expect((n.titre, n.texte), ('Point de caisse 12 h', '1 234 500 F, 87 ventes'));
    expect((n.prive, n.titrePublic, n.textePublic), (true, 'Point de caisse de 12 h', 'Touchez pour voir'));
    final lecture = serveur.recues('/caisse/fetch-tickez', methode: 'POST').single;
    expect(lecture.sessionEnvoyee, serveur.derniereSession, reason: 'session de la connexion');
    expect(serveur.recues('/user/auth'), isEmpty, reason: 'aucune reconnexion');
    expect(alarmes.programmes[PointCaisse.idBase]!.quand, midi.add(const Duration(days: 1)));

    // « Montant sur l'écran verrouillé » : notification publique au réveil suivant.
    await toucher(tester, find.byKey(const Key('point_caisse_verrouille')));
    await attendreQue(tester, () => tester.widget<SwitchListTile>(find.byKey(const Key('point_caisse_verrouille'))).value, raison: 'réglage');
    await reveiller(tester, PointCaisse.idBase);
    expect(plateforme.affichees.last.prive, isFalse);

    // Toucher la notification (application ouverte) → récap de caisse.
    plateforme.toucher!('recap_caisse');
    await attendreWidget(tester, find.byType(RecapCaisseNouveau));
    await terminer(tester);
  });

  testWidgets('application lancée par la notification : connexion d\'abord, puis récap de caisse', (tester) async {
    telephone(tester);
    preparerNouvelle(serveur, p: Presentation.compact);
    plateforme.lancement = 'recap_caisse';
    await tester.runAsync(InterfaceVersion.load);
    await lancerApplication(tester);
    await attendreWidget(tester, find.byType(LoginScreen));
    expect(find.byType(RecapCaisseNouveau), findsNothing, reason: 'pas avant la connexion');
    await seConnecterNouvelle(tester);
    await attendreWidget(tester, find.byType(RecapCaisseNouveau));
    await stabiliser(tester);
    expect(serveur.recues('/caisse/fetch-tickez', methode: 'POST'), isNotEmpty, reason: 'récap de caisse du jour chargé');
    await terminer(tester);
  });

  testWidgets('ancienne interface : Configuration → Point de caisse ; toucher → récap de caisse d\'origine', (tester) async {
    telephone(tester);
    preparerTelephone(serveur);
    await jusquAccueil(tester);
    await toucher(tester, find.byTooltip('Configuration IP'));
    await attendreWidget(tester, find.byType(SettingsScreen));
    await toucher(tester, find.byKey(const Key('reglages_point_caisse')));
    await attendreWidget(tester, find.byType(ReglagesPointCaisseScreen));
    await stabiliser(tester, tours: 4);
    await toucher(tester, find.byKey(const Key('point_caisse_actif')));
    await attendreQue(tester, () => alarmes.programmes.length == 2, raison: 'réveils programmés');
    plateforme.toucher!('recap_caisse');
    await attendreWidget(tester, find.byType(RecapCaisseScreen));
    await terminer(tester);
  });

  testWidgets('après une déconnexion : cookie effacé, réveil → annonce SANS montant, aucune requête', (tester) async {
    telephone(tester);
    preparerNouvelle(serveur, p: Presentation.compact);
    await tester.runAsync(InterfaceVersion.load);
    await jusquAccueilNouveau(tester);
    await ouvrirPointCaisseNouvelle(tester);
    await toucher(tester, find.byKey(const Key('point_caisse_actif')));
    await attendreQue(tester, () => alarmes.programmes.length == 2, raison: 'réveils programmés');
    await tester.binding.handlePopRoute();
    await stabiliser(tester, tours: 4);
    await toucherDansReglages(tester, 'reglages_deconnexion');
    await attendreWidget(tester, find.byType(LoginScreen));
    serveur.oublierRequetes();
    final prevu = DateTime.fromMillisecondsSinceEpoch(alarmes.programmes[PointCaisse.idBase]!.parametres['prevu'] as int);
    PointCaisse.horloge = () => prevu;
    await reveiller(tester, PointCaisse.idBase);
    final n = plateforme.affichees.single;
    expect((n.titre, n.texte, n.prive), ('Point de caisse de 12 h', 'Touchez pour voir', false));
    expect(serveur.recues('/caisse/fetch-tickez'), isEmpty);
    await terminer(tester);
  });

  testWidgets('iPhone : notifications quotidiennes au texte fixe, sans montant ; pas de réglage d\'écran verrouillé', (tester) async {
    simulerTelephone(systeme: SystemeAppareil.ios);
    telephone(tester);
    preparerNouvelle(serveur, p: Presentation.compact);
    await tester.runAsync(InterfaceVersion.load);
    await jusquAccueilNouveau(tester);
    await ouvrirPointCaisseNouvelle(tester);
    expect(find.byKey(const Key('point_caisse_verrouille')), findsNothing);
    expect(find.byKey(const Key('point_caisse_iphone')), findsOneWidget);
    await toucher(tester, find.byKey(const Key('point_caisse_actif')));
    await attendreQue(tester, () => plateforme.planifiees.length == 2, raison: 'notifications planifiées');
    expect(plateforme.planifiees.values.map((p) => '${p['titre']} : ${p['texte']}'),
        ['Point de caisse de 12 h : Touchez pour voir', 'Point de caisse de 19 h : Touchez pour voir']);
    expect(alarmes.appels, 0);
    plateforme.toucher!('recap_caisse');
    await attendreWidget(tester, find.byType(RecapCaisseNouveau));
    await terminer(tester);
  });
}
