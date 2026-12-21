// RÉSEAU — messagerie (3.21.0), faux serveur (client en mémoire : coupures et délais en temps simulé) :
//  - réponse d'envoi coupée en plein transfert (le serveur a peut-être enregistré le message) : « Non envoyé », AUCUN
//    renvoi automatique en mode compatible (le serveur actuel ignore X-Client-Ref : un renvoi automatique pourrait
//    doubler le message) ; « Renvoyer » garde la même clé ;
//  - relevé des conversations tronqué ou serveur éteint : pastille et liste gardées, aucune erreur affichée, reprise
//    au relevé suivant ;
//  - profil trop lent (délai dépassé) : rien n'est conclu (menu ni affiché ni masqué pour de bon), nouvel essai au
//    retour au premier plan ;
//  - serveur lent sur le fil : indicateur, puis le fil.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_app/messagerie/fil_screen.dart';
import 'package:prestige_app/messagerie/messagerie.dart';
import 'package:prestige_app/messagerie/messagerie_stockage.dart';
import 'package:prestige_app/messagerie/veille_messagerie.dart';

import '../support/faux_messagerie.dart';
import '../support/faux_serveur_prestige.dart';
import '../support/messagerie_tests.dart';
import '../support/polices.dart';

final serveur = FauxServeurPrestige();
late FauxMessagerie fm;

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
  });

  testWidgets('envoi : réponse coupée → « Non envoyé », jamais renvoyé tout seul ; Renvoyer garde la clé', (tester) async {
    ecran(tester);
    await monterMessagerie(tester, serveur);
    ouvrir(tester, (_) => FilScreen.collegue(avec: 'U-AWA', nom: 'Awa Fictive'));
    await pomper(tester, 6);
    // Le serveur enregistre le message, mais la réponse est coupée pendant le transfert.
    serveur.route('/messages-internes/envoyer', (q) {
      fm.envoyerComme(fm.moi, 'u:U-AWA', 'Texte fictif');
      return ReponseFausse.tronquee('{"success":true,"id":"M-0');
    }, methode: 'POST');
    await tester.enterText(cle('fil_saisie'), 'Texte fictif');
    await tester.pump();
    await tester.tap(cle('fil_envoyer'));
    await pomper(tester, 6);
    final e = StockageMessagerie.instance.file.single;
    expect(e.etat, EtatEnvoi.nonEnvoye);
    expect(find.text('Non envoyé'), findsOneWidget);
    await tester.pump(const Duration(minutes: 1));
    await pomper(tester, 3);
    expect(fm.recues('envoyer'), hasLength(1), reason: 'aucun renvoi automatique (le serveur actuel ne déduplique pas)');
    serveur.installerRoutesParDefaut();
    fm.installer();
    await tester.tap(cle('fil_renvoyer_${e.ref}'));
    await pomper(tester, 6);
    expect(fm.recues('envoyer').last.entetes['x-client-ref'], e.ref);
    expect(StockageMessagerie.instance.file, isEmpty);
    await demonter(tester);
  });

  testWidgets('relevé tronqué ou serveur éteint : pastille gardée, rien d\'affiché ; reprise au relevé suivant', (tester) async {
    ecran(tester);
    fm.recevoir('U-AWA', 'Texte fictif');
    await monterMessagerie(tester, serveur);
    expect(Messagerie.instance.nonLus.value, 1);
    serveur.quand('/messages-internes/conversations', ReponseFausse.tronquee('{"success":true,"data":[{"avec":'));
    await tester.pump(const Duration(seconds: 15));
    await pomper(tester, 3);
    expect(Messagerie.instance.nonLus.value, 1);
    serveur.coupe = true;
    await tester.pump(const Duration(seconds: 15));
    await pomper(tester, 3);
    expect(Messagerie.instance.nonLus.value, 1);
    expect(Messagerie.instance.disponible.value, isTrue);
    expect(tester.takeException(), isNull);
    serveur.coupe = false;
    serveur.installerRoutesParDefaut();
    fm.installer();
    fm.recevoir('U-KOFFI', 'Texte fictif');
    await tester.pump(const Duration(seconds: 15));
    await pomper(tester, 3);
    expect(Messagerie.instance.nonLus.value, 2);
    expect(find.byKey(const Key('bandeau_message_U-KOFFI')), findsOneWidget);
    await demonter(tester);
  });

  testWidgets('profil trop lent : rien n\'est conclu ; nouvel essai au retour au premier plan', (tester) async {
    ecran(tester);
    serveur.route('/messages-internes/profil', (_) => ReponseFausse.json({'success': true, 'moi': fm.moi, 'duree': 45}).apres(const Duration(seconds: 50)));
    await monterMessagerie(tester, serveur, demarrer: false);
    ouvrir(tester, (_) => const VeilleMessagerie(child: Scaffold(body: SizedBox())));
    await pomper(tester, 2);
    expect(fm.recues('profil'), hasLength(1));
    await tester.pump(const Duration(seconds: 46));
    await pomper(tester, 3);
    expect(Messagerie.instance.disponible.value, isNull, reason: 'délai dépassé : ni affiché ni masqué pour de bon');
    await tester.pump(const Duration(seconds: 10));
    serveur.installerRoutesParDefaut();
    fm.installer();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await pomper(tester, 5);
    expect(Messagerie.instance.disponible.value, isTrue);
    expect(fm.recues('profil'), hasLength(2));
    await demonter(tester);
  });

  testWidgets('arrière-plan : aucune interrogation ; retour au premier plan : une tout de suite', (tester) async {
    ecran(tester);
    await monterMessagerie(tester, serveur);
    final avant = fm.recues('conversations').length;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(minutes: 2));
    expect(fm.recues('conversations').length, avant, reason: 'rien en arrière-plan');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await pomper(tester, 3);
    expect(fm.recues('conversations').length, avant + 1);
    await tester.pump(const Duration(seconds: 15));
    await pomper(tester, 2);
    expect(fm.recues('conversations').length, avant + 2, reason: 'puis toutes les 15 s');
    await demonter(tester);
  });

  testWidgets('serveur lent sur le fil : indicateur de chargement, puis le fil', (tester) async {
    ecran(tester);
    remplirFil(fm, 'U-AWA', 6);
    await monterMessagerie(tester, serveur);
    serveur.route('/messages-internes/fil', (q) => ReponseFausse.json({'success': true, 'data': <Object>[], 'total': 0}).apres(const Duration(seconds: 8)));
    ouvrir(tester, (_) => FilScreen.collegue(avec: 'U-AWA', nom: 'Awa Fictive'));
    await pomper(tester, 5);
    expect(find.byKey(const Key('etat_chargement')), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
    await pomper(tester, 2);
    expect(find.byKey(const Key('etat_chargement')), findsNothing);
    expect(find.text('Aucun message'), findsOneWidget);
    await demonter(tester);
  });
}
