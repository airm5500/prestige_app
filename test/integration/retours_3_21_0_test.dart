// 3.21.0 — messagerie entre collègues contre le faux serveur (messagerie fictive fidèle au code du serveur,
// support/faux_messagerie.dart ; client HTTP en mémoire, horloge simulée ; données fictives) :
//  - mode compatible (serveur actuel, profil sans `version`) : `GET conversations` toutes les 15 s, JAMAIS
//    `a-signaler` (il volerait les toasts du poste web) ; pastille = somme des `nonLus` ; bandeaux ;
//  - E1 conversations, E2 fil (lus limité aux messages affichés, « Lu » seulement à une personne, nom du groupe,
//    réponse vers `u:<id>`, X-Client-Ref, aucun expéditeur envoyé), E3 nouveau message (groupe : « Envoyé à n
//    personnes »), E4 états d'envoi (Non envoyé, Renvoyer avec la même clé, Modifier, Supprimer confirmé) ;
//  - refus du serveur : texte remis dans la zone de saisie, message sous le champ ;
//  - « Échanges de… » : lecture seule, AUCUNE écriture (ni `lus` ni `lu`), refus `interdit` affiché sans déconnexion ;
//  - bascule : profil `version >= 1` → `a-signaler?canal=mobile` + `X-Appareil`, fil paginé, renvoi automatique
//    (même clé, un seul message) ; profil 404 → messagerie absente, rien d'autre n'est appelé ;
//  - bandeaux : 3 au plus puis « + n nouveaux messages », durée du profil (1 s, 0 = jusqu'à la fermeture), sans prendre
//    le focus ; brouillon gardé ; aucun texte dans le journal.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_app/messagerie/conversations_screen.dart';
import 'package:prestige_app/messagerie/fil_screen.dart';
import 'package:prestige_app/messagerie/messagerie.dart';
import 'package:prestige_app/messagerie/messagerie_stockage.dart';
import 'package:prestige_app/messagerie/nouveau_message_screen.dart';
import 'package:prestige_app/services/journal_app.dart';

import '../support/faux_messagerie.dart';
import '../support/faux_serveur_prestige.dart';
import '../support/messagerie_tests.dart';
import '../support/polices.dart';

final serveur = FauxServeurPrestige();
late FauxMessagerie fm;

Iterable<RequeteRecue> recues(String route) => fm.recues(route);

Future<void> toucher(WidgetTester tester, Finder f, [int fois = 6]) async {
  await tester.ensureVisible(f.first);
  await tester.pump(const Duration(milliseconds: 100));
  await tester.tap(f.first);
  await pomper(tester, fois);
}

Future<void> ouvrirFil(WidgetTester tester, String avec, String nom) async {
  ouvrir(tester, (_) => FilScreen.collegue(avec: avec, nom: nom));
  await pomper(tester, 8);
}

Future<void> saisirEtEnvoyer(WidgetTester tester, String texte) async {
  await tester.enterText(cle('fil_saisie'), texte);
  await tester.pump();
  await toucher(tester, cle('fil_envoyer'), 8);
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
  tearDown(() {
    horlogeMessagerie = DateTime.now;
    Messagerie.intervalle = const Duration(seconds: 15);
  });

  group('Mode compatible (serveur actuel)', () {
    testWidgets('profil puis conversations toutes les 15 s ; jamais a-signaler ; pastille = somme des nonLus', (tester) async {
      fm.recevoir('U-AWA', 'Il reste du Doliprane fictif en réserve ?');
      fm.recevoir('U-KOFFI', 'Bonjour fictif');
      fm.recevoir('U-KOFFI', 'Encore un message fictif');
      await monterMessagerie(tester, serveur);
      expect(Messagerie.instance.disponible.value, isTrue);
      expect(Messagerie.instance.evolue, isFalse);
      expect(recues('profil'), hasLength(1));
      expect(recues('conversations'), hasLength(1));
      expect(Messagerie.instance.nonLus.value, 3);
      expect(Messagerie.instance.alertes.value, isEmpty, reason: 'non-lus déjà là : pastille, pas de bandeau');
      await tester.pump(const Duration(seconds: 15));
      await pomper(tester, 2);
      expect(recues('conversations'), hasLength(2));
      await tester.pump(const Duration(seconds: 15));
      await pomper(tester, 2);
      expect(recues('conversations'), hasLength(3));
      expect(recues('a-signaler'), isEmpty, reason: 'a-signaler volerait les toasts du poste web');
      expect(fm.dests.where((d) => d.signale != null), isEmpty, reason: 'rien n\'est marqué signalé');
      expect(fm.ecritures, isEmpty, reason: 'l\'interrogation n\'écrit rien');
      expect(fm.recues().where((r) => r.entetes.containsKey('x-appareil')), isEmpty, reason: 'pas de X-Appareil en mode compatible');
      await demonter(tester);
    });

    testWidgets('nouveau message reçu : bandeau « nom + Nouveau message », pastille +1 ; touché : fil ouvert, lu des deux côtés', (tester) async {
      await monterMessagerie(tester, serveur);
      expect(Messagerie.instance.nonLus.value, 0);
      fm.recevoir('U-AWA', 'Texte fictif du web');
      await tester.pump(const Duration(seconds: 15));
      await pomper(tester, 3);
      expect(Messagerie.instance.nonLus.value, 1);
      expect(find.text('Awa Fictive'), findsOneWidget);
      expect(find.text('Nouveau message'), findsOneWidget, reason: 'compatible : conversations ne donne pas le texte');
      await toucher(tester, cle('bandeau_message_U-AWA'), 10);
      expect(find.byType(FilScreen), findsOneWidget);
      expect(find.text('Texte fictif du web'), findsOneWidget);
      expect(fm.nonLus(fm.moi), 0, reason: 'lu sur le serveur (donc sur le web)');
      expect(Messagerie.instance.nonLus.value, 0);
      expect(find.byKey(const Key('bandeau_message_U-AWA')), findsNothing);
      await demonter(tester);
    });

    testWidgets('bandeaux : 3 au plus, puis « + n nouveaux messages » ; durée 1 s ; durée 0 = jusqu\'à la fermeture', (tester) async {
      fm.duree = 0;
      fm.utilisateurs['U-B4'] = FauxUtilisateur('U-B4', 'Bintou Fictive');
      fm.utilisateurs['U-B5'] = FauxUtilisateur('U-B5', 'Bakary Fictif');
      await monterMessagerie(tester, serveur);
      for (final u in ['U-AWA', 'U-KOFFI', 'U-INES', 'U-B4', 'U-B5']) {
        fm.recevoir(u, 'Texte fictif');
      }
      fm.recevoir('U-B5', 'Second texte fictif');
      await tester.pump(const Duration(seconds: 15));
      await pomper(tester, 3);
      expect(Messagerie.instance.alertes.value, hasLength(5));
      expect(find.byKey(const Key('bandeau_en_plus')), findsOneWidget);
      expect(find.byType(InkWell).evaluate().where((e) => '${e.widget.key}'.contains('bandeau_message_')), hasLength(3));
      // Les 2 bandeaux non montrés portent 2 messages (1 + 1, les plus anciens).
      expect(find.text('+ 2 nouveaux messages'), findsOneWidget);
      await tester.pump(const Duration(minutes: 5));
      expect(Messagerie.instance.alertes.value, hasLength(5), reason: 'durée 0 : jusqu\'à la fermeture');
      await toucher(tester, cle('bandeau_fermer_U-B5'), 2);
      expect(Messagerie.instance.alertes.value, hasLength(4));
      await demonter(tester);

      fm.duree = 1;
      await monterMessagerie(tester, serveur);
      fm.recevoir('U-AWA', 'Texte fictif');
      await tester.pump(const Duration(seconds: 15));
      await pomper(tester, 3);
      expect(Messagerie.instance.alertes.value, hasLength(1));
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pump();
      expect(Messagerie.instance.alertes.value, isEmpty, reason: 'durée 1 s');
      await demonter(tester);
    });

    testWidgets('le bandeau ne prend pas le focus : la saisie en cours continue', (tester) async {
      await monterMessagerie(tester, serveur);
      final saisie = FocusNode();
      final texte = TextEditingController();
      addTearDown(saisie.dispose);
      addTearDown(texte.dispose);
      ouvrir(tester, (_) => Scaffold(body: Center(child: TextField(key: const Key('code_barres'), focusNode: saisie, controller: texte))));
      await pomper(tester, 3);
      await tester.tap(cle('code_barres'));
      await tester.pump();
      expect(saisie.hasFocus, isTrue);
      fm.recevoir('U-AWA', 'Texte fictif');
      await tester.pump(const Duration(seconds: 15));
      await pomper(tester, 3);
      expect(find.byKey(const Key('bandeau_message_U-AWA')), findsOneWidget);
      expect(saisie.hasFocus, isTrue, reason: 'le bandeau ne prend pas le focus');
      await tester.enterText(cle('code_barres'), '3400930000000');
      expect(texte.text, '3400930000000');
      await demonter(tester);
    });

    testWidgets('pas de bandeau pour le fil ouvert : il se relit et marque lus les messages affichés', (tester) async {
      remplirFil(fm, 'U-AWA', 4);
      await monterMessagerie(tester, serveur);
      await ouvrirFil(tester, 'U-AWA', 'Awa Fictive');
      final avant = recues('fil').length;
      fm.recevoir('U-AWA', 'Nouveau texte fictif');
      await tester.pump(const Duration(seconds: 15));
      await pomper(tester, 5);
      expect(Messagerie.instance.alertes.value, isEmpty);
      expect(recues('fil').length, avant + 1, reason: 'fil relu');
      expect(find.text('Nouveau texte fictif'), findsOneWidget);
      expect(fm.nonLus(fm.moi), 0);
      await demonter(tester);
    });
  });

  group('E1 Conversations', () {
    testWidgets('du plus récent, nom, nombre de messages, non-lus ; recherche ; état vide', (tester) async {
      fm.recevoir('U-KOFFI', 'Texte fictif', le: DateTime(2026, 12, 21, 8));
      fm.recevoir('U-AWA', 'Texte fictif', le: DateTime(2026, 12, 21, 10, 12));
      fm.envoyerComme(fm.moi, 'u:U-AWA', 'Réponse fictive', le: DateTime(2026, 12, 21, 10, 13));
      await monterMessagerie(tester, serveur);
      ouvrir(tester, (_) => const ConversationsScreen());
      await pomper(tester, 5);
      final ordre = [for (final e in find.byType(InkWell).evaluate()) '${e.widget.key}'].where((k) => k.contains('conversation_')).toList();
      expect(ordre, ["[<'conversation_U-AWA'>]", "[<'conversation_U-KOFFI'>]"]);
      expect(find.text('2 messages'), findsOneWidget);
      expect(find.text('10:13'), findsOneWidget);
      expect(find.byKey(const Key('conversation_non_lus_U-AWA')), findsOneWidget);
      await tester.enterText(cle('messages_recherche'), 'kof');
      await tester.pump();
      expect(find.byKey(const Key('conversation_U-AWA')), findsNothing);
      expect(find.byKey(const Key('conversation_U-KOFFI')), findsOneWidget);
      expect(find.byKey(const Key('messages_echanges_de')), findsOneWidget, reason: 'voitTout');
      await demonter(tester);
      fm.messages.clear();
      fm.dests.clear();
      fm.voitTout = false;
      await monterMessagerie(tester, serveur);
      ouvrir(tester, (_) => const ConversationsScreen());
      await pomper(tester, 5);
      expect(find.text(TextesMessagerie.aucunMessage), findsOneWidget);
      expect(find.byKey(const Key('messages_echanges_de')), findsNothing, reason: 'profil caissier : pas d\'« Échanges de… »');
      await demonter(tester);
    });
  });

  group('E2 Fil et E4 états d\'envoi', () {
    testWidgets('ouverture : lus {avec, ids} avec SEULEMENT les reçus affichés non lus ; « Lu » à une personne ; nom du groupe', (tester) async {
      remplirFil(fm, 'U-AWA', 6, nonLus: 2);
      final duGroupe = fm.recevoir('U-AWA', 'Message fictif au groupe', groupe: 'G-CAISSE');
      final aUnePersonne = fm.envoyerComme(fm.moi, 'u:U-AWA', 'Lu fictif')['id'] as String;
      fm.dests.firstWhere((d) => d.message == aUnePersonne).lu = DateTime(2026, 12, 21, 9, 30);
      final auGroupe = fm.envoyerComme(fm.moi, 'g:G-CAISSE', 'Au groupe fictif')['id'] as String;
      for (final d in fm.dests.where((d) => d.message == auGroupe)) {
        d.lu = DateTime(2026, 12, 21, 9, 31);
      }
      await monterMessagerie(tester, serveur);
      await ouvrirFil(tester, 'U-AWA', 'Awa Fictive');
      final lus = recues('lus').single.json as Map;
      expect(lus['avec'], 'U-AWA');
      final attendus = [for (final d in fm.dests) if (d.dest == fm.moi && fm.message(d.message).expediteur == 'U-AWA' && d.lu == DateTime(2026, 12, 21, 9)) d.message];
      expect(lus['ids'], unorderedEquals(attendus));
      expect((lus['ids'] as List), contains(duGroupe));
      expect((lus['ids'] as List), hasLength(3), reason: '2 non lus du fil + celui du groupe');
      expect(find.byKey(Key('fil_lu_$aUnePersonne')), findsOneWidget, reason: '« Lu » : message à une personne');
      expect(find.byKey(Key('fil_lu_$auGroupe')), findsNothing, reason: 'jamais « Lu » pour un groupe');
      expect(find.text('Groupe Caisse'), findsNWidgets(2));
      expect(fm.nonLus(fm.moi), 0);
      await demonter(tester);
    });

    testWidgets('réponse depuis un fil : vers u:<id> (même après un message de groupe), X-Client-Ref, aucun expéditeur', (tester) async {
      fm.recevoir('U-AWA', 'Question fictive au groupe', groupe: 'G-CAISSE');
      await monterMessagerie(tester, serveur);
      await ouvrirFil(tester, 'U-AWA', 'Awa Fictive');
      await saisirEtEnvoyer(tester, '  Réponse fictive 😀  ');
      final r = recues('envoyer').single;
      expect(r.json, {'destinataire': 'u:U-AWA', 'texte': 'Réponse fictive 😀'});
      expect(r.entetes['x-client-ref'], matches(RegExp(r'^[0-9a-f-]{36}$')));
      expect(r.entetes.containsKey('x-appareil'), isFalse);
      expect(fm.messages.last.expediteur, fm.moi);
      expect(find.text('Réponse fictive 😀'), findsOneWidget);
      expect(find.text('09:00 · Envoyé'), findsWidgets);
      expect(StockageMessagerie.instance.file, isEmpty);
      expect(tester.widget<TextField>(cle('fil_saisie')).controller!.text, isEmpty);
      await demonter(tester);
    });

    testWidgets('compteur en points de code ; 1001 refusé avant l\'envoi ; refus du serveur : texte remis, message sous le champ', (tester) async {
      await monterMessagerie(tester, serveur);
      await ouvrirFil(tester, 'U-KOFFI', 'Koffi Fictif');
      await tester.enterText(cle('fil_saisie'), '😀' * 1000);
      await tester.pump();
      expect(find.text('1000 / 1000'), findsOneWidget);
      expect(tester.widget<IconButton>(cle('fil_envoyer')).onPressed, isNotNull);
      await tester.enterText(cle('fil_saisie'), '😀' * 1001);
      await tester.pump();
      expect(find.text('1001 / 1000'), findsOneWidget);
      expect(find.text('Le message dépasse 1000 caractères : rien n\'est envoyé.'), findsOneWidget);
      expect(tester.widget<IconButton>(cle('fil_envoyer')).onPressed, isNull);
      // Collègue désactivé entre-temps : refus du serveur.
      fm.utilisateurs['U-KOFFI']!.actif = false;
      await saisirEtEnvoyer(tester, 'Texte fictif refusé');
      expect(find.text('Ce destinataire n\'est pas un collègue actif : rien n\'est envoyé.'), findsOneWidget);
      expect(tester.widget<TextField>(cle('fil_saisie')).controller!.text, 'Texte fictif refusé');
      expect(StockageMessagerie.instance.file, isEmpty, reason: 'un refus ne reste pas dans la file');
      expect(fm.messages, isEmpty);
      await demonter(tester);
    });

    testWidgets('sans réseau : « Non envoyé », jamais renvoyé tout seul ; Renvoyer avec la même clé ; Modifier ; Supprimer confirmé', (tester) async {
      await monterMessagerie(tester, serveur);
      await ouvrirFil(tester, 'U-AWA', 'Awa Fictive');
      serveur.coupe = true;
      await saisirEtEnvoyer(tester, 'Texte fictif hors réseau');
      final e = StockageMessagerie.instance.file.single;
      expect(e.etat, EtatEnvoi.nonEnvoye);
      expect(find.text('Non envoyé'), findsOneWidget);
      expect(find.text(Messagerie.motifReseau), findsOneWidget);
      serveur.coupe = false;
      final envois = recues('envoyer').length;
      await tester.pump(const Duration(seconds: 45));
      await pomper(tester, 3);
      expect(recues('envoyer').length, envois, reason: 'mode compatible : aucun renvoi automatique');
      expect(fm.messages, isEmpty);
      await toucher(tester, cle('fil_renvoyer_${e.ref}'), 8);
      expect(recues('envoyer').last.entetes['x-client-ref'], e.ref, reason: 'même clé');
      expect(fm.messages, hasLength(1));
      expect(StockageMessagerie.instance.file, isEmpty);
      // Modifier : le texte revient dans la zone de saisie, retiré de la file.
      serveur.coupe = true;
      await saisirEtEnvoyer(tester, 'Second texte fictif');
      final e2 = StockageMessagerie.instance.file.single;
      await toucher(tester, cle('fil_modifier_${e2.ref}'), 2);
      expect(tester.widget<TextField>(cle('fil_saisie')).controller!.text, 'Second texte fictif');
      expect(StockageMessagerie.instance.file, isEmpty);
      // Supprimer : confirmé dans le bouton.
      await saisirEtEnvoyer(tester, 'Troisième texte fictif');
      final e3 = StockageMessagerie.instance.file.single;
      await toucher(tester, cle('fil_supprimer_${e3.ref}'), 2);
      expect(find.text('Confirmer ?'), findsOneWidget);
      expect(StockageMessagerie.instance.file, hasLength(1));
      await toucher(tester, cle('fil_supprimer_${e3.ref}'), 2);
      expect(StockageMessagerie.instance.file, isEmpty);
      serveur.coupe = false;
      await demonter(tester);
    });

    testWidgets('brouillon gardé (chiffré) et rendu à la réouverture ; effacé à l\'envoi', (tester) async {
      await monterMessagerie(tester, serveur);
      await ouvrirFil(tester, 'U-AWA', 'Awa Fictive');
      await tester.enterText(cle('fil_saisie'), 'Brouillon fictif');
      await tester.pump(const Duration(seconds: 1));
      await pomper(tester, 2);
      expect(StockageMessagerie.instance.brouillon('u:U-AWA'), 'Brouillon fictif');
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await pomper(tester, 5);
      await ouvrirFil(tester, 'U-AWA', 'Awa Fictive');
      expect(tester.widget<TextField>(cle('fil_saisie')).controller!.text, 'Brouillon fictif');
      await toucher(tester, cle('fil_envoyer'), 8);
      expect(StockageMessagerie.instance.brouillon('u:U-AWA'), isEmpty);
      await demonter(tester);
    });

    testWidgets('E3 : collègues et groupes (membres actifs) ; envoi au groupe « Envoyé à 2 personnes » (inactif et moi exclus)', (tester) async {
      await monterMessagerie(tester, serveur);
      ouvrir(tester, (_) => const NouveauMessageScreen());
      await pomper(tester, 6);
      expect(find.text('Groupe Caisse'), findsOneWidget);
      expect(find.text('3 membres actifs'), findsOneWidget, reason: 'Ancien Fictif (inactif) ne compte pas');
      expect(find.text('Ancien Fictif'), findsNothing);
      expect(find.text('Pharmacien Fictif'), findsNothing, reason: 'pas soi-même');
      await toucher(tester, cle('destinataire_g:G-CAISSE'), 6);
      await saisirEtEnvoyer(tester, 'Message fictif au groupe');
      expect(recues('envoyer').single.json, {'destinataire': 'g:G-CAISSE', 'texte': 'Message fictif au groupe'});
      expect(find.textContaining('Envoyé à 2 personnes'), findsOneWidget);
      expect(fm.dests.map((d) => d.dest), unorderedEquals(['U-AWA', 'U-KOFFI']));
      // Groupe supprimé entre-temps : refus du serveur sous le champ.
      fm.groupes.clear();
      await saisirEtEnvoyer(tester, 'Encore au groupe');
      expect(find.text('Ce groupe n\'existe plus.'), findsOneWidget);
      await demonter(tester);
    });
  });

  group('M2 « Échanges de… » (voitTout)', () {
    testWidgets('choix d\'un collègue, ses conversations, fil en lecture seule ; AUCUNE écriture (ni lus ni lu)', (tester) async {
      fm.envoyerComme('U-AWA', 'u:U-KOFFI', 'Échange fictif Awa → Koffi');
      fm.envoyerComme('U-KOFFI', 'u:U-AWA', 'Réponse fictive Koffi → Awa');
      await monterMessagerie(tester, serveur);
      ouvrir(tester, (_) => const ConversationsScreen());
      await pomper(tester, 5);
      await toucher(tester, cle('messages_echanges_de'), 6);
      expect(find.text(TextesMessagerie.lectureSeule), findsOneWidget);
      expect(recues('utilisateurs'), hasLength(1));
      await toucher(tester, cle('echanges_utilisateur_U-AWA'), 6);
      expect(recues('conversations').last.parametres, {'de': 'U-AWA'});
      expect(find.text('Échanges de Awa Fictive'), findsOneWidget);
      await toucher(tester, cle('conversation_U-KOFFI'), 8);
      expect(recues('fil').last.parametres, {'avec': 'U-KOFFI', 'de': 'U-AWA'});
      expect(find.text('Échange fictif Awa → Koffi'), findsOneWidget);
      expect(find.text('Awa Fictive ↔ Koffi Fictif'), findsOneWidget);
      expect(find.text(TextesMessagerie.lectureSeule), findsOneWidget);
      expect(find.byKey(const Key('fil_saisie')), findsNothing, reason: 'aucune zone de saisie');
      expect(find.byKey(const Key('fil_envoyer')), findsNothing);
      await tester.pump(const Duration(seconds: 31));
      await pomper(tester, 3);
      expect(fm.ecritures, isEmpty, reason: 'rien n\'est marqué lu, rien n\'est écrit');
      expect(fm.dests.where((d) => d.lu != null), isEmpty);
      await demonter(tester);
    });

    testWidgets('refus du serveur {success:false, interdit:true} : message affiché, aucune déconnexion', (tester) async {
      fm.voitTout = false; // le serveur refuse, même si l'écran est ouvert
      await monterMessagerie(tester, serveur);
      ouvrir(tester, (_) => const ConversationsScreen(de: 'U-AWA', nomDe: 'Awa Fictive'));
      await pomper(tester, 6);
      expect(find.text(TextesMessagerie.droitManquant), findsOneWidget);
      expect(find.text('Seuls le pharmacien et l\'administrateur voient les échanges des autres.'), findsOneWidget);
      ouvrir(tester, (_) => FilScreen.lecture(avec: 'U-KOFFI', nom: 'Koffi Fictif', de: 'U-AWA', nomDe: 'Awa Fictive'));
      await pomper(tester, 6);
      expect(find.text('Seuls le pharmacien et l\'administrateur voient les échanges des autres.'), findsOneWidget);
      expect(Messagerie.instance.disponible.value, isTrue, reason: 'session gardée');
      expect(fm.ecritures, isEmpty);
      await demonter(tester);
    });
  });

  group('Garde de version (bascule vers le serveur évolué)', () {
    testWidgets('version 1 : a-signaler?canal=mobile + X-Appareil (pas conversations) ; bandeau avec l\'extrait ; toasts du poste intacts', (tester) async {
      fm.version = 1;
      await monterMessagerie(tester, serveur);
      expect(Messagerie.instance.evolue, isTrue);
      fm.recevoir('U-AWA', 'Il reste du Doliprane fictif ?');
      await tester.pump(const Duration(seconds: 15));
      await pomper(tester, 3);
      final s = recues('a-signaler');
      expect(s, isNotEmpty);
      expect(s.every((r) => r.parametres['canal'] == 'mobile' && r.entetes.containsKey('x-appareil')), isTrue);
      expect(recues('conversations'), isEmpty, reason: 'serveur évolué : pas de relevé des conversations en fond');
      expect(find.text('Il reste du Doliprane fictif ?'), findsOneWidget, reason: 'extrait dans l\'application');
      expect(fm.dests.single.signale, isNull, reason: 'le toast du poste n\'est pas volé');
      expect(fm.dests.single.signaleMobile, isNotNull);
      expect(Messagerie.instance.nonLus.value, 1);
      await demonter(tester);
    });

    testWidgets('version 1 : fil par pages de 50, anciens chargés en remontant (avant=) ; sans réseau « En attente d\'envoi » puis renvoi automatique, même clé, un seul message', (tester) async {
      fm.version = 1;
      remplirFil(fm, 'U-AWA', 120);
      await monterMessagerie(tester, serveur);
      await ouvrirFil(tester, 'U-AWA', 'Awa Fictive');
      expect(recues('fil').first.parametres, {'avec': 'U-AWA', 'limite': '50'});
      expect(tester.state<FilScreenState>(find.byType(FilScreen)).messages, hasLength(50));
      await tester.drag(cle('fil_liste'), const Offset(0, 30000));
      await pomper(tester, 5);
      await tester.drag(cle('fil_liste'), const Offset(0, 30000));
      await pomper(tester, 5);
      await tester.drag(cle('fil_liste'), const Offset(0, 30000));
      await pomper(tester, 5);
      expect(recues('fil').where((r) => r.parametres.containsKey('avant')), isNotEmpty);
      expect(tester.state<FilScreenState>(find.byType(FilScreen)).messages.map((m) => m.id).toSet(), hasLength(120), reason: 'sans trou ni doublon');
      // Coupure pendant l'envoi : en attente, puis renvoi automatique.
      serveur.coupe = true;
      await saisirEtEnvoyer(tester, 'Texte fictif différé');
      final e = StockageMessagerie.instance.file.single;
      expect(e.etat, EtatEnvoi.attente);
      expect(find.text('En attente d\'envoi'), findsOneWidget);
      serveur.coupe = false;
      // Réponse perdue : le serveur a déjà le message avec cette clé.
      fm.clesClient[e.ref] = fm.envoyerComme(fm.moi, 'u:U-AWA', 'Texte fictif différé');
      final n = fm.messages.length;
      await tester.pump(const Duration(seconds: 15));
      await pomper(tester, 5);
      expect(recues('envoyer').last.entetes['x-client-ref'], e.ref);
      expect(fm.messages.length, n, reason: 'même clé : un seul message');
      expect(StockageMessagerie.instance.file, isEmpty);
      await demonter(tester);
    });

    testWidgets('profil 404 : messagerie absente, rien d\'autre n\'est appelé ; menu masqué', (tester) async {
      serveur.quand('/messages-internes/profil', ReponseFausse.introuvable());
      await monterMessagerie(tester, serveur);
      expect(Messagerie.instance.disponible.value, isFalse);
      await tester.pump(const Duration(seconds: 60));
      expect(fm.recues().map((r) => r.chemin), ['/messages-internes/profil']);
      expect(serveur.recues('/officine'), isEmpty, reason: 'route sondée : aucune vérification /officine');
      await demonter(tester);
    });

    testWidgets('profil qui n\'en est pas un (liste vide d\'un serveur ancien) : messagerie absente', (tester) async {
      serveur.quand('/messages-internes/profil', ReponseFausse.json({'data': [], 'total': 0}));
      await monterMessagerie(tester, serveur);
      expect(Messagerie.instance.disponible.value, isFalse);
      await demonter(tester);
    });
  });

  testWidgets('journal : jamais le texte d\'un message (réception, envoi, refus, coupure)', (tester) async {
    final journal = <String>[];
    JournalApp.sortie = journal.add;
    addTearDown(() => JournalApp.sortie = (m) {});
    fm.recevoir('U-AWA', 'SECRET-RECU patient fictif');
    await monterMessagerie(tester, serveur, journal: true);
    await ouvrirFil(tester, 'U-AWA', 'Awa Fictive');
    await saisirEtEnvoyer(tester, 'SECRET-ENVOYE patient fictif');
    fm.utilisateurs['U-AWA']!.actif = false;
    await saisirEtEnvoyer(tester, 'SECRET-REFUSE patient fictif');
    serveur.coupe = true;
    await tester.enterText(cle('fil_saisie'), 'SECRET-COUPE patient fictif');
    await toucher(tester, cle('fil_envoyer'), 8);
    serveur.coupe = false;
    expect(journal, isNotEmpty, reason: 'le journal est bien actif');
    expect(journal.where((l) => l.contains('SECRET') || l.contains('patient')), isEmpty, reason: journal.join('\n'));
    JournalApp.actif = false;
    await demonter(tester);
  });
}
