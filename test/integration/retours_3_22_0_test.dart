// 3.22.0 — point de caisse contre le faux serveur en HTTP RÉEL (données FICTIVES ; notifications et réveils simulés) :
//  - lecture en arrière-plan : même route et même corps que le récap de caisse (POST /caisse/fetch-tickez, jour même,
//    00:00 → 23:59, tous les caissiers), avec la SESSION COURANTE du téléphone (cookie du stockage sécurisé) ;
//  - pas de session / session refusée (401, 200 {deconnecte:true}, « Veuillez vous connecter ») / droit manquant / 500
//    / réponse illisible / serveur jamais configuré → échec, AUCUNE connexion tentée, cookie ni effacé ni modifié ;
//  - réveil : réveil du lendemain reprogrammé AVANT la lecture ; notification avec chiffres (écran verrouillé masqué
//    sauf réglage), annonce sans montant si la lecture échoue ; réveil périmé (> 2 h, redémarrage) : rien d'affiché ;
//    désactivé ou heure retirée : rien ; réveil gardé puis relâché ;
//  - planification : Android, un réveil par heure (exact si permis, sinon inexact), désactivation = tous annulés ;
//    iPhone, notifications quotidiennes au texte fixe sans montant ; lancement sans réglage = aucun appel ;
//  - aucun montant dans le journal.
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_app/donnees/recap_caisse_donnees.dart';
import 'package:prestige_app/plateforme/capacites.dart';
import 'package:prestige_app/point_caisse/point_caisse.dart';
import 'package:prestige_app/point_caisse/recuperation_point_caisse.dart';
import 'package:prestige_app/point_caisse/reglages_point_caisse.dart';
import 'package:prestige_app/services/journal_app.dart';
import 'package:prestige_app/services/stockage_securise.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/application.dart';
import '../support/faux_serveur_prestige.dart';
import '../support/point_caisse_tests.dart';

final serveur = FauxServeurPrestige();

const actif = ReglagesPointCaisse(actif: true, heures: [HeurePoint(12, 0), HeurePoint(19, 0), HeurePoint(20, 0)]);

Iterable<RequeteRecue> lectures() => serveur.recues('/caisse/fetch-tickez', methode: 'POST');

void main() {
  late List<String> journal;

  setUpAll(serveur.demarrer);
  tearDownAll(serveur.arreter);
  setUp(() {
    serveur
      ..installerRoutesParDefaut()
      ..controlerSession = true
      ..oublierRequetes();
    serveur.quand('/caisse/fetch-tickez', ReponseFausse.json(ticketZFictif(ventes: 87)), methode: 'POST');
    utiliserReseauReel();
    simulerTelephone();
    PointCaisse.horloge = () => DateTime(2026, 12, 21, 12, 0, 5);
    journal = [];
    JournalApp.actif = true;
    JournalApp.sortie = journal.add;
  });
  tearDown(() {
    restaurerClient();
    oublierSimulation();
    JournalApp.sortie = (m) {};
    JournalApp.actif = false;
  });

  void sansMontantAuJournal() {
    for (final m in montantsFictifs) {
      expect(journal.where((l) => l.contains(m)), isEmpty, reason: 'montant « $m » au journal');
    }
    expect(journal.where((l) => l.contains(cookieFictif)), isEmpty);
  }

  group('Lecture des chiffres (session courante)', () {
    test('même route et même corps que le récap de caisse ; cookie de la session courante ; 1 seule requête', () async {
      telephonePointCaisse(serveur);
      final r = await RecuperationPointCaisse.lire(DateTime(2026, 12, 21, 12));
      expect(r.echec, isNull);
      expect(r.chiffres!.montant, '1 234 500');
      expect(r.chiffres!.ventes, 87);
      final l = lectures().single;
      expect(l.json, RecapCaisse.corps(debut: DateTime(2026, 12, 21), fin: DateTime(2026, 12, 21)));
      expect(l.json, {'description': 'ALL', 'dtStart': '2026-12-21', 'dtEnd': '2026-12-21', 'hrStart': '00:00', 'hrEnd': '23:59', 'userId': 'ALL'});
      expect(l.sessionEnvoyee, cookieFictif);
      expect(serveur.requetes, hasLength(1), reason: 'aucune autre requête (ni connexion, ni officine)');
      sansMontantAuJournal();
    });

    test('pas de session sur le téléphone : échec « session », AUCUNE requête, aucun mot de passe lu', () async {
      telephonePointCaisse(serveur, cookie: null, autres: {'saved_username': 'FICTIF', 'remember_me': true});
      await IdentifiantsSecurises.instance.ecrire('mot-de-passe-fictif');
      final r = await RecuperationPointCaisse.lire(DateTime(2026, 12, 21, 12));
      expect(r.echec, EchecPointCaisse.session);
      expect(serveur.requetes, isEmpty);
      expect(serveur.recues('/user/auth'), isEmpty, reason: 'aucune reconnexion automatique');
    });

    for (final (nom, reponse) in [
      ('401 « Veuillez vous connecter »', ReponseFausse.sessionExpiree()),
      ('200 success:false « Veuillez vous connecter »', ReponseFausse.sessionExpireeEn200()),
      ('200 {deconnecte:true}', ReponseFausse.json({'success': false, 'deconnecte': true, 'message': 'Veuillez vous connecter'})),
    ]) {
      test('session refusée ($nom) : échec « session », cookie NI effacé NI remplacé, aucune reconnexion', () async {
        telephonePointCaisse(serveur);
        serveur.quand('/caisse/fetch-tickez', reponse, methode: 'POST');
        final r = await RecuperationPointCaisse.lire(DateTime(2026, 12, 21, 12));
        expect(r.echec, EchecPointCaisse.session);
        expect(await const FlutterSecureStorage().read(key: CookieSecurise.cleSure), cookieFictif);
        expect(serveur.recues('/user/auth'), isEmpty);
        expect(serveur.requetes, hasLength(1));
      });
    }

    test('session expirée côté serveur (cookie inconnu) : échec « session »', () async {
      telephonePointCaisse(serveur, accepterSession: false);
      serveur.expirerSessions();
      expect((await RecuperationPointCaisse.lire(DateTime(2026, 12, 21, 12))).echec, EchecPointCaisse.session);
    });

    for (final (nom, reponse, echec) in [
      ('403', ReponseFausse.texte('interdit', statut: 403), EchecPointCaisse.droit),
      ('500', ReponseFausse.erreurServeur(), EchecPointCaisse.serveur),
      ('503', ReponseFausse.erreurServeur(statut: 503), EchecPointCaisse.serveur),
      ('JSON illisible', ReponseFausse.texte('<html>pas du json</html>', type: 'text/html', statut: 200), EchecPointCaisse.reponse),
      ('liste au lieu d\'un objet', ReponseFausse.json([1, 2]), EchecPointCaisse.reponse),
    ]) {
      test('$nom : échec « ${echec.name} »', () async {
        telephonePointCaisse(serveur);
        serveur.quand('/caisse/fetch-tickez', reponse, methode: 'POST');
        expect((await RecuperationPointCaisse.lire(DateTime(2026, 12, 21, 12))).echec, echec);
        sansMontantAuJournal();
      });
    }

    test('serveur jamais configuré : échec « configuration », aucune requête', () async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({CookieSecurise.cleSure: cookieFictif});
      expect((await RecuperationPointCaisse.lire(DateTime(2026, 12, 21, 12))).echec, EchecPointCaisse.configuration);
      expect(serveur.requetes, isEmpty);
    });

    test('mode distant : adresse distante de la Configuration', () async {
      telephonePointCaisse(serveur, autres: {'use_local_ip': false, 'remote_ip': '127.0.0.1', 'local_ip': '192.0.2.1'});
      expect((await RecuperationPointCaisse.lire(DateTime(2026, 12, 21, 12))).echec, isNull);
    });
  });

  group('Réveil Android', () {
    Map<String, dynamic> params(int h, int m, DateTime prevu) => PointCaisse.parametres(HeurePoint(h, m), prevu);

    test('12 h : réveil de demain reprogrammé AVANT la lecture, puis notification chiffrée masquée sur l\'écran verrouillé', () async {
      telephonePointCaisse(serveur, reglages: actif);
      await PointCaisse.executer(PointCaisse.idBase, params(12, 0, DateTime(2026, 12, 21, 12)));
      final suivant = alarmes.programmes[PointCaisse.idBase]!;
      expect(suivant.quand, DateTime(2026, 12, 22, 12));
      expect(suivant.exacte, isTrue);
      expect(suivant.parametres, {'h': 12, 'm': 0, 'prevu': DateTime(2026, 12, 22, 12).millisecondsSinceEpoch});
      final n = plateforme.affichees.single;
      expect(n.titre, 'Point de caisse 12 h');
      expect(n.texte, '1 234 500 F, 87 ventes');
      expect(n.prive, isTrue);
      expect(n.titrePublic, 'Point de caisse de 12 h');
      expect(n.textePublic, 'Touchez pour voir');
      expect(plateforme.journal, ['eveil', 'afficher', 'relacher'], reason: 'réveil gardé pendant la lecture, puis relâché');
      expect(lectures(), hasLength(1));
      sansMontantAuJournal();
    });

    test('« montant sur l\'écran verrouillé » activé : notification publique', () async {
      telephonePointCaisse(serveur, reglages: actif.copie(montantVerrouille: true));
      await PointCaisse.executer(PointCaisse.idBase, params(12, 0, DateTime(2026, 12, 21, 12)));
      expect(plateforme.affichees.single.prive, isFalse);
    });

    test('alarmes exactes refusées : réveil suivant inexact', () async {
      telephonePointCaisse(serveur, reglages: actif);
      plateforme.exactes = false;
      await PointCaisse.executer(PointCaisse.idBase + 1, params(19, 0, DateTime(2026, 12, 21, 19)));
      expect(alarmes.programmes[PointCaisse.idBase + 1]!.exacte, isFalse);
    });

    for (final (nom, preparer) in [
      ('pas de session', () => telephonePointCaisse(serveur, cookie: null, reglages: actif)),
      ('session expirée', () {
        telephonePointCaisse(serveur, reglages: actif);
        serveur.quand('/caisse/fetch-tickez', ReponseFausse.sessionExpiree(), methode: 'POST');
      }),
      ('serveur injoignable', () {
        telephonePointCaisse(serveur, reglages: actif, autres: {'port_key': '1'});
      }),
      ('erreur du serveur', () {
        telephonePointCaisse(serveur, reglages: actif);
        serveur.quand('/caisse/fetch-tickez', ReponseFausse.erreurServeur(), methode: 'POST');
      }),
    ]) {
      test('$nom : annonce SANS montant « Point de caisse de 12 h » / « Touchez pour voir », réveil suivant quand même', () async {
        preparer();
        await PointCaisse.executer(PointCaisse.idBase, params(12, 0, DateTime(2026, 12, 21, 12)));
        final n = plateforme.affichees.single;
        expect((n.titre, n.texte, n.prive), ('Point de caisse de 12 h', 'Touchez pour voir', false));
        expect(alarmes.programmes[PointCaisse.idBase]!.quand, DateTime(2026, 12, 22, 12));
        expect(plateforme.relachements, 1);
      });
    }

    test('réveil périmé (téléphone éteint, rejoué 3 h plus tard au redémarrage) : rien d\'affiché, aucune requête, suivant programmé', () async {
      telephonePointCaisse(serveur, reglages: actif);
      PointCaisse.horloge = () => DateTime(2026, 12, 21, 15, 2);
      await PointCaisse.executer(PointCaisse.idBase, params(12, 0, DateTime(2026, 12, 21, 12)));
      expect(plateforme.affichees, isEmpty);
      expect(serveur.requetes, isEmpty);
      expect(alarmes.programmes[PointCaisse.idBase]!.quand, DateTime(2026, 12, 22, 12));
    });

    test('réveil en retard de moins de 2 h (inexact) : affiché', () async {
      telephonePointCaisse(serveur, reglages: actif);
      PointCaisse.horloge = () => DateTime(2026, 12, 21, 12, 40);
      await PointCaisse.executer(PointCaisse.idBase, params(12, 0, DateTime(2026, 12, 21, 12)));
      expect(plateforme.affichees.single.titre, 'Point de caisse 12 h');
      expect(alarmes.programmes[PointCaisse.idBase]!.quand, DateTime(2026, 12, 22, 12));
    });

    test('désactivé, ou heure retirée entre-temps : rien (ni notification, ni requête, ni reprogrammation)', () async {
      telephonePointCaisse(serveur, reglages: actif.copie(actif: false));
      await PointCaisse.executer(PointCaisse.idBase, params(12, 0, DateTime(2026, 12, 21, 12)));
      telephonePointCaisse(serveur, reglages: actif.copie(heures: [const HeurePoint(19, 0)]));
      await PointCaisse.executer(PointCaisse.idBase, params(12, 0, DateTime(2026, 12, 21, 12)));
      expect(plateforme.affichees, isEmpty);
      expect(alarmes.programmes, isEmpty);
      expect(serveur.requetes, isEmpty);
    });

    test('paramètres illisibles : rien', () async {
      telephonePointCaisse(serveur, reglages: actif);
      await PointCaisse.executer(PointCaisse.idBase, {'h': 'midi'});
      await PointCaisse.executer(PointCaisse.idBase, {'h': 25, 'm': 0});
      expect(plateforme.affichees, isEmpty);
      expect(alarmes.programmes, isEmpty);
    });

    test('point d\'entrée de l\'isolat d\'arrière-plan : même résultat, jamais d\'exception', () async {
      telephonePointCaisse(serveur, reglages: actif);
      await pointCaisseReveil(PointCaisse.idBase, params(12, 0, DateTime(2026, 12, 21, 12)));
      expect(plateforme.affichees.single.titre, 'Point de caisse 12 h');
      await pointCaisseReveil(PointCaisse.idBase, {'h': 12, 'm': 0, 'prevu': 'pas un nombre'});
    });
  });

  group('Planification', () {
    test('Android : un réveil par heure (prochaine occurrence, exact si permis) ; anciens rangs annulés', () async {
      telephonePointCaisse(serveur, reglages: actif);
      PointCaisse.horloge = () => DateTime(2026, 12, 21, 19, 30);
      final e = await PointCaisse.synchroniser();
      expect(e.planifiees, 3);
      expect(e.exactes, isTrue);
      expect(alarmes.initialisations, 1);
      expect(alarmes.programmes.keys, [7100, 7101, 7102]);
      expect(alarmes.programmes[7100]!.quand, DateTime(2026, 12, 22, 12));
      expect(alarmes.programmes[7101]!.quand, DateTime(2026, 12, 22, 19));
      expect(alarmes.programmes[7102]!.quand, DateTime(2026, 12, 21, 20));
      expect(alarmes.programmes.values.every((r) => r.exacte && r.reveil == pointCaisseReveil), isTrue);
      expect(alarmes.annulees, [for (var i = 3; i < 12; i++) 7100 + i]);
      expect(plateforme.affichees, isEmpty, reason: 'rien n\'est affiché à la planification');
      expect(serveur.requetes, isEmpty, reason: 'aucune lecture à la planification');
    });

    test('Android : « Alarmes et rappels » refusé → réveils inexacts (état « peut être décalée »)', () async {
      plateforme.exactes = false;
      final e = await PointCaisse.synchroniser(reglages: actif);
      expect(e.exactes, isFalse);
      expect(alarmes.programmes.values.every((r) => !r.exacte), isTrue);
    });

    test('Android : désactivé → les 12 réveils annulés, aucun programmé, service non démarré', () async {
      await PointCaisse.synchroniser(reglages: actif);
      alarmes.initialisations = 0;
      await PointCaisse.synchroniser(reglages: actif.copie(actif: false));
      expect(alarmes.programmes, isEmpty);
      expect(alarmes.initialisations, 0);
      expect(alarmes.annulees.toSet(), {for (var i = 0; i < 12; i++) 7100 + i});
    });

    test('iPhone : une notification QUOTIDIENNE par heure, texte fixe sans montant ; aucun réveil, aucune requête', () async {
      simulerTelephone(systeme: SystemeAppareil.ios);
      final e = await PointCaisse.synchroniser(reglages: actif);
      expect(e.planifiees, 3);
      expect(plateforme.prefixesAnnules, ['point_caisse_']);
      expect(plateforme.planifiees.keys, ['point_caisse_12:00', 'point_caisse_19:00', 'point_caisse_20:00']);
      expect(plateforme.planifiees['point_caisse_19:00'],
          {'heure': 19, 'minute': 0, 'titre': 'Point de caisse de 19 h', 'texte': 'Touchez pour voir', 'charge': 'recap_caisse'});
      expect(alarmes.appels, 0);
      expect(serveur.requetes, isEmpty);
      await PointCaisse.synchroniser(reglages: actif.copie(actif: false));
      expect(plateforme.planifiees, isEmpty);
    });

    test('lancement : point de caisse jamais réglé → AUCUN appel ; réglé → replanifié (une fois par lancement)', () async {
      SharedPreferences.setMockInitialValues({});
      await PointCaisse.auLancement();
      expect(alarmes.appels + plateforme.appels, 0);
      PointCaisse.reinitialiser(); // nouveau lancement
      SharedPreferences.setMockInitialValues({});
      await actif.enregistrer();
      await PointCaisse.auLancement();
      await PointCaisse.auLancement();
      expect(alarmes.initialisations, 1);
      expect(alarmes.programmes, hasLength(3));
    });
  });
}
