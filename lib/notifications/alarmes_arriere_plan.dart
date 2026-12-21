// lib/notifications/alarmes_arriere_plan.dart
// 3.22.0 — RÉVEILS EN ARRIÈRE-PLAN (Android seulement) : à l'heure dite, Android réveille l'application, qui exécute
// une fonction Dart dans un isolat d'arrière-plan, même application fermée (android_alarm_manager_plus).
//  - alarme EXACTE (setExactAndAllowWhileIdle) si « Alarmes et rappels » est permis (Android 12+ : SCHEDULE_EXACT_ALARM,
//    accordée par l'utilisateur ; USE_EXACT_ALARM n'est PAS demandée : refusée par Google Play hors applications
//    réveil / agenda) ; sinon INEXACTE (setAndAllowWhileIdle : peut être décalée de quelques minutes) ;
//  - « rescheduleOnReboot » : reprogrammée après un redémarrage du téléphone (récepteur BOOT_COMPLETED du greffon) et,
//    pour l'application, après sa mise à jour (récepteur MY_PACKAGE_REPLACED, android/app/.../ReplanificationApresMiseAJour.kt) ;
//  - brique commune : aujourd'hui le point de caisse, plus tard d'autres réveils (identifiants réservés par sujet).
// Remplaçable dans les tests ([AlarmesArrierePlan.instance]).
import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:flutter/foundation.dart';

import '../services/journal_app.dart';

/// Fonction exécutée au réveil : `(identifiant, paramètres)`, de premier niveau, marquée `@pragma('vm:entry-point')`.
typedef ReveilArrierePlan = Future<void> Function(int id, Map<String, dynamic> parametres);

abstract class AlarmesArrierePlan {
  /// Prépare le service (une fois par lancement de l'application, avant la première programmation).
  Future<bool> initialiser();

  /// Programme [reveil] à [quand] (une seule fois ; le réveil reprogramme le suivant).
  Future<bool> programmer(int id, DateTime quand, ReveilArrierePlan reveil, {required bool exacte, Map<String, dynamic> parametres = const {}});

  Future<bool> annuler(int id);

  static AlarmesArrierePlan instance = AlarmesAndroid();

  @visibleForTesting
  static void reinitialiser() => instance = AlarmesAndroid();
}

/// android_alarm_manager_plus.
class AlarmesAndroid implements AlarmesArrierePlan {
  bool _pret = false;

  @override
  Future<bool> initialiser() async {
    if (_pret) return true;
    try {
      _pret = await AndroidAlarmManager.initialize();
    } catch (e) {
      JournalApp.debug('Réveils : initialisation en échec (${e.runtimeType})');
    }
    return _pret;
  }

  @override
  Future<bool> programmer(int id, DateTime quand, ReveilArrierePlan reveil, {required bool exacte, Map<String, dynamic> parametres = const {}}) async {
    try {
      return await AndroidAlarmManager.oneShotAt(quand, id, reveil,
          exact: exacte, wakeup: true, allowWhileIdle: true, rescheduleOnReboot: true, params: parametres);
    } catch (e) {
      JournalApp.debug('Réveils : programmation en échec (${e.runtimeType})');
      return false;
    }
  }

  @override
  Future<bool> annuler(int id) async {
    try {
      return await AndroidAlarmManager.cancel(id);
    } catch (e) {
      JournalApp.debug('Réveils : annulation en échec (${e.runtimeType})');
      return false;
    }
  }
}
