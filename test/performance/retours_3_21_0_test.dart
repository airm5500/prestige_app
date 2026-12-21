// PERFORMANCE — messagerie (3.21.0), données fictives, faux serveur en mémoire :
//  - lecture de 500 messages (format de GET fil) ;
//  - ouverture d'un fil de 500 messages (cahier § 10.4 : moins de 1 s sur réseau local, mesure avec plafond) : à froid
//    (seuil des longues listes, mode test) puis à chaud (1 s) ; défilement jusqu'au plus ancien, pire image ;
//  - requêtes : connexion de la messagerie = profil + conversations ; 1 minute au premier plan = 4 conversations,
//    rien d'autre ; ouverture d'un fil = 1 fil + 1 lus (messages reçus affichés non lus) ; réouverture sans non-lu =
//    1 fil, aucun lus.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_app/messagerie/fil_screen.dart';
import 'package:prestige_app/messagerie/messagerie_modeles.dart';

import '../support/faux_messagerie.dart';
import '../support/faux_serveur_prestige.dart';
import '../support/messagerie_tests.dart' as m;
import '../support/performance.dart';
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

  test('lecture de 500 messages', () {
    final brut = [
      for (var i = 0; i < 500; i++)
        {
          'id': 'M$i', 'expediteur': 'U1', 'destinataire': 'U2', 'de': 'Moi', 'a': 'Awa', 'groupe': '', 'texte': 'Texte fictif $i' * 10,
          'creeLe': '2026-12-21 10:12:30', 'luLe': '', 'lu': false, 'sens': i.isEven ? 'envoye' : 'recu',
        }
    ];
    final sw = Stopwatch()..start();
    final l = [for (final x in brut) MessageFil.lire(x)];
    sw.stop();
    expect(l, hasLength(500));
    mesurer('Messagerie — lecture de 500 messages', sw.elapsedMicroseconds / 1000, seuil: 200, unite: 'ms');
  });

  testWidgets('fil de 500 messages : ouverture à froid puis à chaud (< 1 s), défilement ; requêtes exactes', (tester) async {
    m.ecran(tester);
    m.remplirFil(fm, 'U-AWA', 500, nonLus: 3);
    await m.monterMessagerie(tester, serveur);
    // monterMessagerie oublie les requêtes du montage de l'application : seules celles de la messagerie restent.
    final messagerie = [for (final r in serveur.requetes) if (r.chemin.startsWith('/messages-internes/')) r];
    mesurer('Requêtes — démarrage de la messagerie (profil, conversations)', messagerie.length, seuil: 2, unite: 'requêtes',
        detail: detailRequetes(messagerie));

    Future<double> ouvrirFil() async {
      final sw = Stopwatch()..start();
      m.ouvrir(tester, (_) => FilScreen.collegue(avec: 'U-AWA', nom: 'Awa Fictive'));
      await pomper(tester, () => find.byKey(const Key('fil_liste')).evaluate().isNotEmpty, raison: 'fil affiché');
      await tester.pump();
      return sw.elapsedMicroseconds / 1000;
    }

    late double froid;
    final ouverture = await compter(serveur, () async => froid = await ouvrirFil());
    expect(tester.state<FilScreenState>(find.byType(FilScreen)).messages, hasLength(500));
    mesurer('Messagerie — ouverture d\'un fil de 500 messages, à froid', froid, seuil: Seuils.ouvertureListeMs, unite: 'ms');
    mesurer('Requêtes — ouverture d\'un fil avec des non-lus', ouverture.length, seuil: 2, unite: 'requêtes', detail: detailRequetes(ouverture));
    expect(ouverture.map((r) => r.chemin), ['/messages-internes/fil', '/messages-internes/lus']);
    expect((ouverture.last.json as Map)['ids'], hasLength(3), reason: 'seulement les reçus affichés non lus');

    await deuxPassages(tester, 'Messagerie — fil de 500 messages', cle: 'fil_liste');

    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pump(const Duration(milliseconds: 500));
    late double chaud;
    final reouverture = await compter(serveur, () async => chaud = await ouvrirFil());
    mesurer('Messagerie — ouverture d\'un fil de 500 messages, à chaud (cahier : < 1 s)', chaud, seuil: 1000, unite: 'ms');
    mesurer('Requêtes — réouverture d\'un fil sans non-lu', reouverture.length, seuil: 1, unite: 'requêtes', detail: detailRequetes(reouverture));

    // Une minute au premier plan : 4 relevés des conversations, rien d'autre (mode compatible).
    final minute = await compter(serveur, () async {
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(seconds: 15));
        await tester.pump(const Duration(milliseconds: 100));
      }
    });
    mesurer('Requêtes — 1 minute au premier plan (fil ouvert)', minute.where((r) => r.chemin == '/messages-internes/conversations').length,
        seuil: 4, unite: 'requêtes', detail: detailRequetes(minute));
    expect(minute.where((r) => r.chemin == '/messages-internes/a-signaler'), isEmpty);
    expect(minute.where((r) => r.methode != 'GET'), isEmpty, reason: 'aucun nouveau message : rien n\'est écrit');
    await m.demonter(tester);
  });
}
