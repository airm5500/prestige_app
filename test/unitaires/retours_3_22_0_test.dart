// 3.22.0 — point de caisse à heures fixes : règles sans écran (données FICTIVES).
//  - réglages : désactivé par défaut, montant masqué sur l'écran verrouillé par défaut, heures sans doublon, triées,
//    12 au plus, lecture tolérante ;
//  - chiffres : « TOTAL (VNO/VO) » du récap de caisse, à défaut « TOTAL ESP » ; nombre de ventes seulement si le serveur
//    le donne ; journée sans vente ;
//  - textes : « Point de caisse 12 h » / « 1 234 500 F, 87 ventes » ; écran verrouillé et annonce sans montant :
//    « Point de caisse de 12 h » / « Touchez pour voir » (aucun chiffre de caisse) ;
//  - prochaine heure (aujourd'hui / demain, fin de mois) ;
//  - canal du greffon local (arguments, greffon absent) ;
//  - Android : permissions (POST_NOTIFICATIONS, SCHEDULE_EXACT_ALARM, démarrage, veille ; JAMAIS USE_EXACT_ALARM),
//    réveils déclarés, reprise après mise à jour ; iOS : aucune capacité Push, aucune autorisation de permission_handler ;
//    dépendances épinglées ; version 3.22.0+67.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_app/donnees/recap_caisse_donnees.dart';
import 'package:prestige_app/notifications/notifications_telephone.dart';
import 'package:prestige_app/notifications/ouverture_notifications.dart';
import 'package:prestige_app/point_caisse/point_caisse.dart';
import 'package:prestige_app/point_caisse/point_caisse_textes.dart';
import 'package:prestige_app/point_caisse/reglages_point_caisse.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/point_caisse_tests.dart';

String lire(String chemin) => File(chemin).readAsStringSync();

ChiffresPointCaisse chiffres(Map<String, Object?> reponse) => ChiffresPointCaisse.depuis(RecapCaisse.lire(reponse));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Réglages', () {
    test('par défaut : désactivé, montant masqué sur l\'écran verrouillé, 12 h et 19 h proposées', () {
      const r = ReglagesPointCaisse();
      expect(r.actif, isFalse);
      expect(r.montantVerrouille, isFalse);
      expect(r.heures, const [HeurePoint(12, 0), HeurePoint(19, 0)]);
    });

    test('heures : sans doublon, triées, 12 au plus', () {
      final r = const ReglagesPointCaisse().copie(heures: [
        const HeurePoint(20, 0),
        const HeurePoint(12, 0),
        const HeurePoint(20, 0),
        const HeurePoint(7, 30),
        for (var h = 0; h < 15; h++) HeurePoint(h, 15),
      ]);
      expect(r.heures.length, ReglagesPointCaisse.maxHeures);
      expect(r.heures.first, const HeurePoint(0, 15));
      for (var i = 1; i < r.heures.length; i++) {
        expect(r.heures[i - 1].compareTo(r.heures[i]), lessThan(0));
      }
    });

    test('libellés et codes : 12 h, 12 h 30, 9 h 05 ; « 12:00 »', () {
      expect(const HeurePoint(12, 0).libelle, '12 h');
      expect(const HeurePoint(12, 30).libelle, '12 h 30');
      expect(const HeurePoint(9, 5).libelle, '9 h 05');
      expect(const HeurePoint(9, 5).code, '09:05');
      expect(HeurePoint.lire('20:00'), const HeurePoint(20, 0));
      for (final faux in ['24:00', '12:60', 'midi', '', null, 12]) {
        expect(HeurePoint.lire(faux), isNull, reason: '$faux');
      }
    });

    test('enregistrés puis relus ; lecture tolérante (illisible → défauts)', () async {
      SharedPreferences.setMockInitialValues({});
      expect(await ReglagesPointCaisse.dejaRegle(), isFalse);
      expect(await ReglagesPointCaisse.charger(), const ReglagesPointCaisse());
      const r = ReglagesPointCaisse(actif: true, heures: [HeurePoint(12, 0), HeurePoint(20, 0)], montantVerrouille: true);
      await r.enregistrer();
      expect(await ReglagesPointCaisse.dejaRegle(), isTrue);
      expect(await ReglagesPointCaisse.charger(), r);
      SharedPreferences.setMockInitialValues({ReglagesPointCaisse.cle: '{pas du json'});
      expect(await ReglagesPointCaisse.charger(), const ReglagesPointCaisse());
      expect(ReglagesPointCaisse.depuisJson({'actif': true, 'heures': ['12:00', 'xx', '25:00', '08:00']}).heures,
          const [HeurePoint(8, 0), HeurePoint(12, 0)]);
    });

    test('rien de la caisse dans les préférences : seulement actif, heures, montant verrouillé', () {
      final j = const ReglagesPointCaisse(actif: true).versJson();
      expect(j.keys.toSet(), {'actif', 'heures', 'montantVerrouille'});
    });
  });

  group('Chiffres du récap de caisse', () {
    test('montant = TOTAL (VNO/VO), tel que le serveur le donne ; nombre de ventes si présent', () {
      final c = chiffres(ticketZFictif(ventes: 87));
      expect(c.montant, '1 234 500');
      expect(c.especes, isFalse);
      expect(c.ventes, 87);
      expect(TextesPointCaisse.texte(c), '1 234 500 F, 87 ventes');
    });

    test('sans nombre de ventes (serveur actuel) : montant seul', () {
      final c = chiffres(ticketZFictif());
      expect(c.ventes, isNull);
      expect(TextesPointCaisse.texte(c), '1 234 500 F');
    });

    test('sans TOTAL (VNO/VO) : espèces (TOTAL ESP)', () {
      final c = chiffres(ticketZFictif(sansVnoVo: true));
      expect(c.especes, isTrue);
      expect(TextesPointCaisse.texte(c), 'Espèces : 980 000 F');
    });

    test('journée sans vente (réponse sans « data » ou listes vides)', () {
      for (final r in [
        {'success': true},
        {
          'success': true,
          'data': {'datas': [], 'totaux': []}
        },
      ]) {
        final c = chiffres(r);
        expect(c.aucuneVente, isTrue);
        expect(c.lisible, isTrue);
        expect(TextesPointCaisse.texte(c), 'Aucune vente enregistrée');
      }
    });

    test('aucun total reconnu : rien de lisible (annonce sans montant)', () {
      final c = chiffres({
        'success': true,
        'data': {
          'datas': [
            {'user': 'CAISSIER FICTIF', 'modePaymentAmounts': [], 'totaux': []}
          ],
          'totaux': [
            {'modeLibelle': 'TOTAL OM', 'montant': '10 000'}
          ],
        }
      });
      expect(c.lisible, isFalse);
    });

    test('libellés du nombre de ventes reconnus', () {
      for (final (libelle, montant, attendu) in [
        ('Nombre de ventes', '87', 87),
        ('NB VENTES', '1 204', 1204),
        ('Nbre ventes', '1', 1),
        ('NB TICKETS', '12', 12),
        ('Nombre de tickets', '3', 3),
        ('TOTAL ESP', '87', null),
        ('Ventes annulées', '2', null),
        ('Nombre de ventes', 'beaucoup', null),
      ]) {
        final r = RecapCaisse.lire({
          'data': {
            'datas': [],
            'totaux': [
              {'modeLibelle': libelle, 'montant': montant}
            ],
          }
        });
        expect(ChiffresPointCaisse.nombreVentes(r), attendu, reason: libelle);
      }
      expect(TextesPointCaisse.texte(const ChiffresPointCaisse(montant: '5 000', ventes: 1)), '5 000 F, 1 vente');
      expect(TextesPointCaisse.texte(const ChiffresPointCaisse(montant: '5 000', ventes: 12345)), '5 000 F, 12 345 ventes');
    });
  });

  group('Notification', () {
    const midi = HeurePoint(12, 0);
    final c = chiffres(ticketZFictif(ventes: 87));

    test('avec chiffres : « Point de caisse 12 h » ; écran verrouillé masqué par défaut (« touchez pour voir »)', () {
      final n = TextesPointCaisse.avecChiffres(midi, c, montantVerrouille: false);
      expect(n.titre, 'Point de caisse 12 h');
      expect(n.texte, '1 234 500 F, 87 ventes');
      expect(n.prive, isTrue);
      expect(n.titrePublic, 'Point de caisse de 12 h');
      expect(n.textePublic, 'Touchez pour voir');
      expect('${n.titrePublic} ${n.textePublic}', isNot(contains('234')));
      expect(n.canal, CanalNotification.pointCaisse);
      expect(n.charge, OuvertureNotifications.recapCaisse);
    });

    test('réglage « montant sur l\'écran verrouillé » : notification publique', () {
      expect(TextesPointCaisse.avecChiffres(midi, c, montantVerrouille: true).prive, isFalse);
    });

    test('annonce sans montant : publique, aucun chiffre de caisse ; texte iOS « Point de caisse de 12 h : touchez pour voir »', () {
      final n = TextesPointCaisse.annonce(const HeurePoint(19, 30));
      expect(n.titre, 'Point de caisse de 19 h 30');
      expect(n.texte, 'Touchez pour voir');
      expect(n.prive, isFalse);
      expect(TextesPointCaisse.annonceComplete(midi), 'Point de caisse de 12 h : touchez pour voir');
    });

    test('même identifiant : le point suivant remplace le précédent', () {
      expect(TextesPointCaisse.annonce(midi).id, TextesPointCaisse.avecChiffres(const HeurePoint(19, 0), c, montantVerrouille: false).id);
    });

    test('arguments envoyés au greffon (canal, version publique, charge)', () {
      final m = TextesPointCaisse.avecChiffres(midi, c, montantVerrouille: false).versCanal();
      expect(m, {
        'id': TextesPointCaisse.idNotification,
        'canal': 'point_caisse',
        'nomCanal': 'Point de caisse',
        'descriptionCanal': CanalNotification.pointCaisse.description,
        'titre': 'Point de caisse 12 h',
        'texte': '1 234 500 F, 87 ventes',
        'prive': true,
        'titrePublic': 'Point de caisse de 12 h',
        'textePublic': 'Touchez pour voir',
        'charge': 'recap_caisse',
      });
    });
  });

  group('Prochaine heure', () {
    test('plus tard aujourd\'hui, sinon demain ; l\'heure même → demain ; fin de mois et d\'année', () {
      const midi = HeurePoint(12, 0);
      expect(PointCaisse.prochaine(DateTime(2026, 12, 21, 9), midi), DateTime(2026, 12, 21, 12));
      expect(PointCaisse.prochaine(DateTime(2026, 12, 21, 12), midi), DateTime(2026, 12, 22, 12));
      expect(PointCaisse.prochaine(DateTime(2026, 12, 21, 12, 0, 1), midi), DateTime(2026, 12, 22, 12));
      expect(PointCaisse.prochaine(DateTime(2026, 12, 31, 20), midi), DateTime(2027, 1, 1, 12));
      expect(PointCaisse.prochaine(DateTime(2027, 2, 28, 23), const HeurePoint(0, 30)), DateTime(2027, 3, 1, 0, 30));
    });
  });

  group('Canal du greffon local', () {
    const canal = MethodChannel('prestige/notifications');
    final appels = <MethodCall>[];

    setUp(() {
      appels.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(canal, (call) async {
        appels.add(call);
        return switch (call.method) {
          'afficher' || 'planifierQuotidienne' || 'autorisees' || 'alarmesExactes' => true,
          'lancement' => 'recap_caisse',
          _ => null,
        };
      });
    });
    tearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));

    test('afficher, planifier, annuler, lancement, réveil gardé : mêmes noms et arguments que le greffon', () async {
      final p = PlateformeNotificationsCanal();
      expect(await p.afficher(TextesPointCaisse.annonce(const HeurePoint(12, 0))), isTrue);
      expect(await p.planifierQuotidienne(id: 'point_caisse_12:00', heure: 12, minute: 0, titre: 't', texte: 'x', charge: 'recap_caisse'), isTrue);
      await p.annulerPlanifiees('point_caisse_');
      await p.garderEveille(const Duration(seconds: 30));
      await p.relacher();
      expect(await p.chargeLancement(), 'recap_caisse');
      expect(appels.map((c) => c.method), ['afficher', 'planifierQuotidienne', 'annulerPlanifiees', 'garderEveille', 'relacher', 'lancement']);
      expect(appels[1].arguments, {'id': 'point_caisse_12:00', 'heure': 12, 'minute': 0, 'titre': 't', 'texte': 'x', 'charge': 'recap_caisse'});
      expect(appels[2].arguments, {'prefixe': 'point_caisse_'});
      expect(appels[3].arguments, {'ms': 30000});
    });

    test('greffon absent : aucune exception, réponses prudentes', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(canal, null);
      final p = PlateformeNotificationsCanal();
      expect(await p.afficher(TextesPointCaisse.annonce(const HeurePoint(12, 0))), isFalse);
      expect(await p.autorisees(), isFalse);
      expect(await p.chargeLancement(), isNull);
    });

    test('toucher reçu du greffon → destination en attente ; charge inconnue ignorée', () async {
      OuvertureNotifications.reinitialiser();
      NotificationsTelephone.plateforme = PlateformeNotificationsCanal();
      await OuvertureNotifications.initialiser();
      expect(OuvertureNotifications.enAttente.value, 'recap_caisse', reason: 'notification qui a lancé l\'application');
      OuvertureNotifications.enAttente.value = null;
      Future<void> toucher(String charge) => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage('prestige/notifications', const StandardMethodCodec().encodeMethodCall(MethodCall('touchee', charge)), (_) {});
      await toucher('inconnue');
      expect(OuvertureNotifications.enAttente.value, isNull);
      await toucher('recap_caisse');
      expect(OuvertureNotifications.enAttente.value, 'recap_caisse');
      NotificationsTelephone.reinitialiser();
      OuvertureNotifications.reinitialiser();
    });
  });

  group('Android, iOS, dépendances, version', () {
    final manifeste = lire('android/app/src/main/AndroidManifest.xml');

    test('permissions : notifications, alarme exacte accordée par l\'utilisateur, démarrage, veille ; JAMAIS USE_EXACT_ALARM', () {
      final permissions = RegExp(r'<uses-permission[^>]*android:name="([^"]+)"').allMatches(manifeste).map((m) => m.group(1)).toSet();
      expect(permissions, containsAll({
        'android.permission.POST_NOTIFICATIONS',
        'android.permission.SCHEDULE_EXACT_ALARM',
        'android.permission.RECEIVE_BOOT_COMPLETED',
        'android.permission.WAKE_LOCK',
      }));
      expect(permissions, isNot(contains('android.permission.USE_EXACT_ALARM')));
      expect(permissions.where((p) => p!.contains('FOREGROUND_SERVICE')), isEmpty);
    });

    test('réveils déclarés (service, alarme, redémarrage désactivé par défaut) et reprise après mise à jour', () {
      expect(manifeste, contains('dev.fluttercommunity.plus.androidalarmmanager.AlarmService'));
      expect(manifeste, contains('dev.fluttercommunity.plus.androidalarmmanager.AlarmBroadcastReceiver'));
      expect(RegExp(r'RebootBroadcastReceiver"\s+android:enabled="false"\s+android:exported="false"').hasMatch(manifeste), isTrue);
      expect(manifeste, contains('android.intent.action.BOOT_COMPLETED'));
      expect(manifeste, contains('android.intent.action.MY_PACKAGE_REPLACED'));
      final recepteur = lire('android/app/src/main/kotlin/com/example/prestige_app/ReplanificationApresMiseAJour.kt');
      expect(recepteur, contains('AlarmService.reschedulePersistentAlarms(context)'));
      expect(recepteur, contains('ACTION_MY_PACKAGE_REPLACED'));
      for (final m in RegExp(r'<(receiver|service)[^>]*>').allMatches(manifeste)) {
        expect(m.group(0), contains('android:exported="false"'), reason: m.group(0));
      }
    });

    test('icône des notifications gardée en release ; greffon local : version publique de l\'écran verrouillé, aucun journal', () {
      expect(File('android/app/src/main/res/drawable/ic_stat_prestige.xml').existsSync(), isTrue);
      expect(lire('android/app/src/main/res/raw/garder_ressources.xml'), contains('@drawable/ic_stat_prestige'));
      final java = lire('packages/notifications_prestige/android/src/main/java/com/dici/notifications_prestige/NotificationsPrestigePlugin.java');
      expect(java, contains('setPublicVersion'));
      expect(java, contains('VISIBILITY_PRIVATE'));
      expect(java, contains('ACTION_REQUEST_SCHEDULE_EXACT_ALARM'));
      expect(java, isNot(contains('Log.')));
      expect(java, contains('FLAG_IMMUTABLE'));
      expect(java, contains('Math.min(ms, 60000L)'), reason: 'réveil gardé borné');
    });

    test('iOS : notifications LOCALES (aucune capacité Push, aucun mode d\'arrière-plan), aucune autorisation permission_handler', () {
      final plist = lire('ios/Runner/Info.plist');
      expect(plist, isNot(contains('UIBackgroundModes')));
      expect(Directory('ios/Runner').listSync().whereType<File>().where((f) => f.path.endsWith('.entitlements')), isEmpty);
      expect(lire('ios/Runner.xcodeproj/project.pbxproj'), isNot(contains('aps-environment')));
      expect(lire('ios/Podfile'), isNot(contains('PERMISSION_')));
      final swift = lire('packages/notifications_prestige/ios/Classes/NotificationsPrestigePlugin.swift');
      expect(swift, contains('UNCalendarNotificationTrigger(dateMatching: quand, repeats: true)'));
      expect(swift, isNot(contains('registerForRemoteNotifications')));
      expect(swift, isNot(contains('print(')));
    });

    test('dépendances : android_alarm_manager_plus épinglé, greffon local ; aucune autre dépendance de notification', () {
      final pubspec = lire('pubspec.yaml');
      expect(pubspec, contains('android_alarm_manager_plus: 4.0.8'));
      expect(pubspec, contains('path: packages/notifications_prestige'));
      expect(pubspec, isNot(contains('flutter_local_notifications')));
      expect(pubspec, isNot(contains('firebase_messaging')));
    });

    test('version 3.22.0+67, note de version, ligne du README des tests', () {
      expect(RegExp(r'^version:\s*(\S+)', multiLine: true).firstMatch(lire('pubspec.yaml'))!.group(1), '3.22.0+67');
      expect(File('docs/NOTE_VERSION_3.22.0.md').existsSync(), isTrue);
      expect(lire('test/README.md'), contains('retours_3_22_0_test.dart'));
    });
  });
}
