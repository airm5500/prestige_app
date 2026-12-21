// 3.21.0 — messagerie entre collègues : règles sans écran (docs/serveur/CAHIER_MESSAGERIE_MOBILE_2026-12-21.md).
//  - texte : bords retirés, « \r\n » → « \n », longueur en POINTS DE CODE (emojis), 1000 accepté, 1001 refusé, vide
//    refusé, mêmes messages que le serveur (MessagesInternes.refusTexte) ;
//  - lecture tolérante des réponses (profil avec ou sans `version`, conversations, fil, destinataires) ;
//  - clé `X-Client-Ref` : UUID v4, différente à chaque saisie ;
//  - stockage chiffré : seulement la file non envoyée et les brouillons, liés au compte et au serveur, effacés à la
//    déconnexion, au changement de compte ou de serveur et après 30 jours ;
//  - menu « Messages » : visible seulement quand le serveur a la messagerie ;
//  - « Lu » seulement pour un message à une personne ; aucun texte dans le journal.
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_app/messagerie/messagerie.dart';
import 'package:prestige_app/messagerie/messagerie_api.dart';
import 'package:prestige_app/messagerie/messagerie_modeles.dart';
import 'package:prestige_app/messagerie/messagerie_stockage.dart';
import 'package:prestige_app/nouvelle_interface/icones_illustrees.dart';
import 'package:prestige_app/nouvelle_interface/menus.dart';
import 'package:prestige_app/services/journal_app.dart';
import 'package:prestige_app/services/stockage_securise.dart';

/// Coffre en mémoire (lectures et écritures comptées).
class CoffreMemoire implements CoffreIdentifiants {
  final valeurs = <String, String>{};
  bool panne = false;

  @override
  Future<void> effacer(String cle) async {
    if (panne) throw Exception('coffre en panne');
    valeurs.remove(cle);
  }

  @override
  Future<void> ecrire(String cle, String valeur) async {
    if (panne) throw Exception('coffre en panne');
    valeurs[cle] = valeur;
  }

  @override
  Future<String?> lire(String cle) async {
    if (panne) throw Exception('coffre en panne');
    return valeurs[cle];
  }
}

void main() {
  group('Texte d\'un message (règles du serveur)', () {
    test('1000 points de code acceptés, 1001 refusés ; un emoji compte pour 1', () {
      expect(TexteMessage.refus('a' * 1000), isNull);
      expect(TexteMessage.refus('a' * 1001), TexteMessage.refusLong);
      final emojis = '😀' * 1000; // 2000 unités UTF-16, 1000 points de code
      expect(emojis.length, 2000);
      expect(TexteMessage.longueur(emojis), 1000);
      expect(TexteMessage.refus(emojis), isNull);
      expect(TexteMessage.refus('$emojis😀'), TexteMessage.refusLong);
      expect(TexteMessage.refusLong, 'Le message dépasse 1000 caractères : rien n\'est envoyé.');
    });

    test('bords retirés, « \\r\\n » → « \\n », vide refusé', () {
      expect(TexteMessage.normaliser('  Bonjour\r\nà tous \n '), 'Bonjour\nà tous');
      expect(TexteMessage.refus('   \r\n  '), TexteMessage.refusVide);
      expect(TexteMessage.refusVide, 'Le message est vide : rien n\'est envoyé.');
      expect(TexteMessage.longueur('${' ' * 50}${'b' * 1000}${' ' * 50}'), 1000, reason: 'les espaces de bord ne comptent pas');
    });
  });

  group('Lecture des réponses', () {
    test('profil : serveur actuel (sans version) = mode compatible ; version 1 = serveur évolué', () {
      final p = ProfilMessagerie.lire({'success': true, 'moi': 'U1', 'nom': 'Moi', 'voitTout': true, 'tachesDroit': false, 'duree': 0})!;
      expect((p.moi, p.voitTout, p.duree, p.version, p.evolue), ('U1', true, 0, 0, false));
      expect(ProfilMessagerie.lire({'success': true, 'moi': 'U1', 'duree': 45, 'version': 1})!.evolue, isTrue);
      expect(ProfilMessagerie.lire({'success': true, 'moi': 'U1', 'duree': 9999})!.duree, 45, reason: 'hors bornes : 45');
      expect(ProfilMessagerie.lire({'data': [], 'total': 0}), isNull, reason: 'liste vide d\'un autre service : pas de messagerie');
      expect(ProfilMessagerie.lire({'success': false, 'deconnecte': true}), isNull);
      expect(ProfilMessagerie.lire([]), isNull);
    });

    test('conversations, fil, destinataires : champs du serveur', () {
      final c = Conversation.lire({'avec': 'U2', 'nom': 'Awa', 'dernier': '2026-12-21 10:12:30', 'total': 3, 'nonLus': 2});
      expect((c.avec, c.nom, c.total, c.nonLus, c.extrait), ('U2', 'Awa', 3, 2, null));
      expect(c.date, DateTime(2026, 12, 21, 10, 12, 30));
      expect(Conversation.lire({'avec': 'U2', 'extrait': 'Bonjour'}).extrait, 'Bonjour');
      final m = MessageFil.lire({
        'id': 'M1', 'expediteur': 'U1', 'destinataire': 'U2', 'de': 'Moi', 'a': 'Awa', 'groupe': '', 'texte': 'x',
        'creeLe': '2026-12-21 10:12:30', 'luLe': '2026-12-21 10:13:00', 'lu': true, 'sens': 'envoye',
      });
      expect((m.envoye, m.lu, m.deGroupe, m.luAffiche), (true, true, false, true));
      final g = MessageFil.lire({'id': 'M2', 'groupe': 'Caisse', 'lu': true, 'sens': 'envoye'});
      expect(g.luAffiche, isFalse, reason: '« Lu » jamais pour un message à un groupe');
      expect(MessageFil.lire({'id': 'M3', 'lu': false, 'sens': 'recu'}).luAffiche, isFalse);
      final d = Destinataire.lire({'cle': 'g:G1', 'nom': 'Groupe Caisse', 'type': 'groupe', 'membres': 4});
      expect((d.groupe, d.id, d.membres), (true, 'G1', 4));
      expect(Destinataire.lire({'cle': 'u:U2', 'nom': 'Awa', 'type': 'collegue'}).groupe, isFalse);
    });

    test('dates : heure du serveur telle quelle ; « Hier », jj/mm', () {
      final maintenant = DateTime(2026, 12, 21, 18);
      expect(dateCourte(DateTime(2026, 12, 21, 9, 5), maintenant), '09:05');
      expect(dateCourte(DateTime(2026, 12, 20, 9, 5), maintenant), 'Hier');
      expect(dateCourte(DateTime(2026, 12, 1, 9, 5), maintenant), '01/12');
      expect(dateCourte(DateTime(2025, 12, 1, 9, 5), maintenant), '01/12/2025');
      expect(jourFil(DateTime(2026, 12, 14), maintenant), 'lundi 14 décembre 2026');
      expect(dateServeur('illisible'), isNull);
    });

    test('clé X-Client-Ref : UUID v4, différente à chaque saisie', () {
      final cles = {for (var i = 0; i < 200; i++) MessagerieApi.nouvelleCle()};
      expect(cles, hasLength(200));
      for (final c in cles) {
        expect(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$').hasMatch(c), isTrue, reason: c);
      }
      expect(MessagerieApi.entetes(false), isNull, reason: 'mode compatible : aucun X-Appareil');
      expect(MessagerieApi.entetes(true)!.keys, ['X-Appareil']);
    });

    test('refus du serveur : message, interdit ; jamais le texte dans toString', () {
      expect(() => MessagerieApi.verifier({'success': false, 'interdit': true, 'message': 'Seuls…'}),
          throwsA(isA<RefusMessagerie>().having((e) => e.interdit, 'interdit', true).having((e) => e.message, 'message', 'Seuls…')));
      expect(const RefusMessagerie('Patient X').toString(), isNot(contains('Patient')));
    });
  });

  group('Stockage chiffré (file non envoyée et brouillons seulement)', () {
    late CoffreMemoire coffre;
    late StockageMessagerie s;
    setUp(() {
      coffre = CoffreMemoire();
      s = StockageMessagerie(coffre: coffre);
      StockageMessagerie.maintenant = () => DateTime(2026, 12, 21, 10);
    });
    tearDown(() => StockageMessagerie.maintenant = DateTime.now);

    EnvoiLocal envoi(String ref, {DateTime? le}) =>
        EnvoiLocal(ref: ref, cle: 'u:U2', texte: 'Texte fictif $ref', saisiLe: le ?? DateTime(2026, 12, 21, 9), etat: EtatEnvoi.nonEnvoye);

    test('lié au compte ET au serveur : autre compte ou autre serveur → tout est effacé', () async {
      await s.ouvrir('U1', 'http://serveur-a');
      await s.ajouter(envoi('R1'));
      await s.ecrireBrouillon('u:U3', 'Brouillon fictif');
      expect(jsonDecode(coffre.valeurs[StockageMessagerie.cle]!)['compte'], 'U1');
      final s2 = StockageMessagerie(coffre: coffre);
      await s2.ouvrir('U1', 'http://serveur-a');
      expect(s2.file.map((e) => e.ref), ['R1']);
      expect(s2.brouillon('u:U3'), 'Brouillon fictif');
      final s3 = StockageMessagerie(coffre: coffre);
      await s3.ouvrir('U9', 'http://serveur-a');
      expect(s3.file, isEmpty, reason: 'autre compte');
      expect(coffre.valeurs, isEmpty, reason: 'rien ne reste du compte précédent');
      await s3.ajouter(envoi('R2'));
      final s4 = StockageMessagerie(coffre: coffre);
      await s4.ouvrir('U9', 'http://serveur-b');
      expect(s4.file, isEmpty, reason: 'autre serveur : jamais envoyé à une autre officine');
    });

    test('après 30 jours : effacé (à l\'ouverture et au lancement de l\'application)', () async {
      await s.ouvrir('U1', 'srv');
      await s.ajouter(envoi('VIEUX', le: DateTime(2026, 11, 20, 9)));
      await s.ajouter(envoi('RECENT', le: DateTime(2026, 12, 20, 9)));
      final s2 = StockageMessagerie(coffre: coffre);
      await s2.ouvrir('U1', 'srv');
      expect(s2.file.map((e) => e.ref), ['RECENT']);
      // Au lancement, personne n'est connecté : la purge efface aussi ce qui a dépassé 30 jours.
      StockageMessagerie.maintenant = () => DateTime(2027, 1, 25);
      await StockageMessagerie(coffre: coffre).purger();
      expect(coffre.valeurs, isEmpty);
    });

    test('envoi interrompu (application fermée pendant l\'envoi) : « Non envoyé », jamais renvoyé tout seul', () async {
      await s.ouvrir('U1', 'srv');
      await s.ajouter(EnvoiLocal(ref: 'R1', cle: 'u:U2', texte: 'x', saisiLe: DateTime(2026, 12, 21, 9)));
      final s2 = StockageMessagerie(coffre: coffre);
      await s2.ouvrir('U1', 'srv');
      expect(s2.file.single.etat, EtatEnvoi.nonEnvoye);
    });

    test('effacer (déconnexion) : coffre vide ; file vide = rien sur le téléphone', () async {
      await s.ouvrir('U1', 'srv');
      await s.ajouter(envoi('R1'));
      expect(coffre.valeurs, isNotEmpty);
      await s.effacer();
      expect(coffre.valeurs, isEmpty);
      expect(s.file, isEmpty);
      await s.ouvrir('U1', 'srv');
      await s.ajouter(envoi('R2'));
      await s.retirer('R2');
      expect(coffre.valeurs, isEmpty, reason: 'plus rien à garder : la clé est retirée du coffre');
    });

    test('coffre en panne : aucune exception, seul le TYPE d\'erreur est journalisé (jamais le texte)', () async {
      final journal = <String>[];
      JournalApp.actif = true;
      JournalApp.sortie = journal.add;
      addTearDown(() {
        JournalApp.actif = false;
        JournalApp.sortie = (m) {};
      });
      coffre.panne = true;
      await s.ouvrir('U1', 'srv');
      await s.ajouter(envoi('R1'));
      await s.ecrireBrouillon('u:U2', 'Brouillon secret fictif');
      expect(s.file, hasLength(1), reason: 'gardé en mémoire');
      expect(journal, isNotEmpty);
      expect(journal.join('\n'), isNot(contains('fictif')));
    });

    test('stockage réel : flutter_secure_storage (chiffré), clé unique', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final reel = StockageMessagerie();
      expect(reel.coffre, isA<CoffreIdentifiantsSecurise>());
      await reel.ouvrir('U1', 'srv');
      await reel.ajouter(envoi('R1'));
      expect(await const FlutterSecureStorage().read(key: StockageMessagerie.cle), contains('R1'));
      await reel.effacer();
      expect(await const FlutterSecureStorage().read(key: StockageMessagerie.cle), isNull);
    });
  });

  group('Menu « Messages »', () {
    tearDown(() => Messagerie.instance.disponible.value = null);

    test('visible seulement quand le serveur a la messagerie, pour tous les profils ; icône illustrée', () {
      final m = menusModules.singleWhere((x) => x.messagerie);
      expect(m.titre, 'Messages');
      expect(m.famille, Famille.equipe);
      expect(illustrationMenu(m.titre), isNotNull);
      for (final dispo in [null, false]) {
        Messagerie.instance.disponible.value = dispo;
        expect(menuAutorise(m, responsable: true), isFalse, reason: '$dispo');
        expect(menuAutorise(m, responsable: false), isFalse);
      }
      Messagerie.instance.disponible.value = true;
      expect(menuAutorise(m, responsable: true), isTrue);
      expect(menuAutorise(m, responsable: false), isTrue, reason: 'aucun droit propre (même règle que le web)');
    });
  });

  group('Bandeaux (état)', () {
    tearDown(Messagerie.instance.oublier);

    test('premier relevé : aucun bandeau ; nonLus qui augmente : bandeau ; pas pour le fil ouvert', () {
      final m = Messagerie.instance;
      Conversation c(String avec, int nonLus, String dernier) => Conversation(avec: avec, nom: 'Nom $avec', dernier: dernier, total: nonLus + 1, nonLus: nonLus);
      m.appliquerConversations([c('A', 2, '1'), c('B', 0, '1')]);
      expect(m.nonLus.value, 2);
      expect(m.alertes.value, isEmpty, reason: 'les non-lus déjà là sont comptés par la pastille, sans bandeau');
      m.filOuvert = 'B';
      m.appliquerConversations([c('A', 3, '2'), c('B', 1, '2')]);
      expect(m.nonLus.value, 4);
      expect(m.alertes.value.map((a) => (a.avec, a.nombre, a.ligne)), [('A', 1, 'Nouveau message')]);
      m.appliquerConversations([c('A', 5, '3'), c('B', 1, '2')]);
      expect(m.alertes.value.single.ligne, '3 nouveaux messages', reason: 'même collègue : un seul bandeau');
      expect(m.revisionAvec['B'], 1, reason: 'le fil ouvert est prévenu (il se relit)');
    });
  });
}
