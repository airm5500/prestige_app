// 3.21.0 — messagerie entre collègues, application ENTIÈRE contre le faux serveur en HTTP RÉEL (données fictives,
// messagerie fictive fidèle au code du serveur, support/faux_messagerie.dart) :
//  - connexion (nouvelle interface) → onglet Équipe : entrée « Messages » avec la pastille des non-lus → conversations
//    → fil : messages affichés marqués lus sur le serveur, pastille à 0 ; réponse envoyée avec la session ouverte ;
//  - déconnexion : rien de la messagerie ne reste sur le téléphone (stockage sécurisé), pastille oubliée ;
//  - session absente signalée par la messagerie en 200 {deconnecte:true} : retour à l'écran de connexion (traitement
//    habituel de la session), file et brouillons effacés ;
//  - ancienne interface : icône « Messages » avec pastille dans la barre de l'accueil ;
//  - serveur sans messagerie (404 sur profil) : aucune entrée, rien ne plante.
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_app/interface_version.dart';
import 'package:prestige_app/messagerie/conversations_screen.dart';
import 'package:prestige_app/messagerie/fil_screen.dart';
import 'package:prestige_app/messagerie/messagerie.dart';
import 'package:prestige_app/messagerie/messagerie_stockage.dart';
import 'package:prestige_app/nouvelle_interface/accueil_nouveau.dart';
import 'package:prestige_app/nouvelle_interface/menus.dart';
import 'package:prestige_app/nouvelle_interface/presentation.dart';
import 'package:prestige_app/nouvelle_interface/vague1/profil_acces.dart';
import 'package:prestige_app/screens/home_screen.dart';
import 'package:prestige_app/screens/login_screen.dart';

import '../support/application.dart';
import '../support/donnees_fictives.dart';
import '../support/faux_messagerie.dart';
import '../support/faux_serveur_prestige.dart';
import '../support/nouvelle_interface.dart';
import '../support/polices.dart';
import 'parcours_3_11_0_test.dart' show telephone, toucher;
import 'parcours_application_test.dart' show jusquAccueil;

final serveur = FauxServeurPrestige();
late FauxMessagerie fm;

Future<String?> stockeSurLeTelephone(WidgetTester tester) =>
    tester.runAsync(() => const FlutterSecureStorage().read(key: StockageMessagerie.cle)).then((v) => v);

String nombrePastille(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('pastille_messages_nombre')).first).data!;

void main() {
  setUpAll(chargerPolicesReelles);

  setUp(() async {
    await serveur.demarrer();
    serveur.oublierRequetes();
    utiliserReseauReel();
    donneesAccueil(serveur);
    fm = FauxMessagerie(serveur)..horloge = () => DateTime(2026, 12, 21, 9);
  });
  tearDown(() async {
    restaurerClient();
    await serveur.arreter();
    serveur
      ..installerRoutesParDefaut()
      ..controlerSession = true
      ..parDefaut = ((_) => ReponseFausse.json(DonneesFictives.listeVide()));
    ProfilAcces.utilisateur.value = null;
    Messagerie.instance.oublier();
  });

  testWidgets('connexion → Équipe → Messages (pastille) → fil : lu sur le serveur, pastille à 0, réponse ; déconnexion : rien ne reste', (tester) async {
    fm.recevoir('U-AWA', 'Il reste du Doliprane fictif en réserve ?');
    fm.recevoir('U-AWA', 'Merci de vérifier (fictif)');
    telephone(tester);
    preparerNouvelle(serveur, p: Presentation.compact);
    await tester.runAsync(InterfaceVersion.load);
    await jusquAccueilNouveau(tester);
    await attendreQue(tester, () => Messagerie.instance.disponible.value == true, raison: 'profil de la messagerie');
    await attendreQue(tester, () => Messagerie.instance.nonLus.value == 2, raison: 'non-lus');
    expect(fm.recues('profil').single.sessionEnvoyee, serveur.derniereSession, reason: 'session de la connexion');
    expect(menusAutorises().map((m) => m.titre), contains('Messages'));

    await ouvrirOnglet(tester, 'Équipe');
    await stabiliser(tester, tours: 4);
    expect(find.byKey(const Key('equipe_messages')), findsOneWidget);
    expect(nombrePastille(tester), '2');
    await toucher(tester, find.byKey(const Key('equipe_messages')));
    await attendreWidget(tester, find.byKey(const Key('conversation_U-AWA')));
    await toucher(tester, find.byKey(const Key('conversation_U-AWA')));
    await attendreWidget(tester, find.text('Merci de vérifier (fictif)'));
    await attendreQue(tester, () => fm.nonLus(fm.moi) == 0, raison: 'lu sur le serveur');
    await attendreQue(tester, () => Messagerie.instance.nonLus.value == 0, raison: 'pastille à 0');

    await tester.enterText(find.byKey(const Key('fil_saisie')), 'Oui, deux boîtes fictives.');
    await tester.pump();
    await tester.tap(find.byKey(const Key('fil_envoyer')));
    await attendreQue(tester, () => fm.messages.length == 3, raison: 'réponse reçue par le serveur');
    final envoi = fm.recues('envoyer').single;
    expect(envoi.sessionEnvoyee, serveur.derniereSession);
    expect(envoi.json, {'destinataire': 'u:U-AWA', 'texte': 'Oui, deux boîtes fictives.'});
    expect(envoi.entetes['x-client-ref'], isNotNull);
    await attendreWidget(tester, find.text('Oui, deux boîtes fictives.'));

    // Brouillon gardé (chiffré) puis déconnexion : tout est effacé du téléphone.
    await tester.enterText(find.byKey(const Key('fil_saisie')), 'Brouillon fictif à effacer');
    await tester.pump(const Duration(seconds: 1));
    await stabiliser(tester, tours: 4);
    expect(await stockeSurLeTelephone(tester), contains('Brouillon fictif'));
    final ctx = tester.element(find.byType(FilScreen));
    Navigator.of(ctx).popUntil((r) => r.isFirst);
    await stabiliser(tester, tours: 4);
    await ouvrirOnglet(tester, 'Accueil');
    await stabiliser(tester, tours: 4);
    await tester.tap(find.byKey(const Key('bouton_deconnexion')).first);
    await attendreWidget(tester, find.byType(LoginScreen));
    await stabiliser(tester);
    expect(await stockeSurLeTelephone(tester), isNull, reason: 'déconnexion : aucune donnée de messagerie sur l\'appareil');
    expect(Messagerie.instance.disponible.value, isNull);
    expect(Messagerie.instance.nonLus.value, 0);
    await terminer(tester);
  });

  testWidgets('session absente (200 {deconnecte:true}) : retour à l\'écran de connexion, file effacée', (tester) async {
    telephone(tester);
    preparerNouvelle(serveur, p: Presentation.compact);
    await tester.runAsync(InterfaceVersion.load);
    await jusquAccueilNouveau(tester);
    await attendreQue(tester, () => Messagerie.instance.disponible.value == true, raison: 'profil');
    await tester.runAsync(() async {
      await StockageMessagerie.instance.ajouter(EnvoiLocal(ref: 'R-FICTIVE', cle: 'u:U-AWA', texte: 'Texte fictif', saisiLe: DateTime.now(), etat: EtatEnvoi.nonEnvoye));
    });
    expect(await stockeSurLeTelephone(tester), contains('R-FICTIVE'));
    serveur.expirerSessions();
    // Interrogation suivante (15 s) : la messagerie répond 200 {success:false, deconnecte:true}.
    await tester.pump(const Duration(seconds: 15));
    await attendreWidget(tester, find.byType(LoginScreen));
    final r = fm.recues('conversations').last;
    expect(r.sessionEnvoyee, isNotNull);
    await stabiliser(tester);
    expect(find.textContaining('session a expiré'), findsOneWidget, reason: 'même message que toute session expirée');
    expect(await stockeSurLeTelephone(tester), isNull);
    await terminer(tester);
  });

  testWidgets('ancienne interface : icône « Messages » avec pastille dans la barre de l\'accueil', (tester) async {
    fm.recevoir('U-KOFFI', 'Texte fictif');
    telephone(tester);
    preparerTelephone(serveur);
    await jusquAccueil(tester);
    await attendreQue(tester, () => Messagerie.instance.nonLus.value == 1, raison: 'non-lus');
    await stabiliser(tester, tours: 4);
    expect(find.byKey(const Key('accueil_messages')), findsOneWidget);
    expect(nombrePastille(tester), '1');
    await toucher(tester, find.byKey(const Key('accueil_messages')));
    await attendreWidget(tester, find.byType(ConversationsScreen));
    await attendreWidget(tester, find.byKey(const Key('conversation_U-KOFFI')));
    await terminer(tester);
  });

  testWidgets('serveur sans messagerie (404 sur profil) : aucune entrée « Messages », rien ne plante', (tester) async {
    serveur.quand('/messages-internes/profil', ReponseFausse.introuvable());
    telephone(tester);
    preparerNouvelle(serveur, p: Presentation.compact);
    await tester.runAsync(InterfaceVersion.load);
    await jusquAccueilNouveau(tester);
    await attendreQue(tester, () => Messagerie.instance.disponible.value == false, raison: 'messagerie absente');
    await stabiliser(tester);
    expect(menusAutorises().map((m) => m.titre), isNot(contains('Messages')));
    expect(find.text('Messages'), findsNothing);
    await ouvrirOnglet(tester, 'Équipe');
    await stabiliser(tester, tours: 4);
    expect(find.byKey(const Key('equipe_messages')), findsNothing);
    expect(fm.recues().map((r) => r.chemin), ['/messages-internes/profil']);
    expect(tester.takeException(), isNull);
    expect(find.byType(AccueilNouveau), findsOneWidget);
    await terminer(tester);
    // Ancienne interface : pas d'icône non plus (nouvelle session).
    Messagerie.instance.oublier();
    utiliserReseauReel();
    preparerTelephone(serveur);
    await jusquAccueil(tester);
    await stabiliser(tester);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byKey(const Key('accueil_messages')), findsNothing);
    await terminer(tester);
  });
}
