// lib/point_caisse/point_caisse.dart
// 3.22.0 — POINT DE CAISSE À HEURES FIXES (demande du pharmacien) : planification et réveil.
//
// Android : un réveil par heure choisie (alarmes_arriere_plan.dart, identifiants [PointCaisse.idBase] + rang). À
// l'heure dite, l'application est réveillée en arrière-plan ([pointCaisseReveil]) :
//   1. elle reprogramme le réveil du lendemain (avant toute lecture : rien n'est perdu si la lecture est coupée) ;
//   2. elle lit les chiffres du jour par la route du récap de caisse, avec la session courante du téléphone
//      (recuperation_point_caisse.dart) ;
//   3. elle affiche « Point de caisse 12 h » / « 1 234 500 F, 87 ventes » (écran verrouillé : « Point de caisse de
//      12 h » / « Touchez pour voir », sauf réglage contraire), ou l'annonce SANS montant si la lecture échoue.
//   Réveil exact si « Alarmes et rappels » est permis, sinon inexact (peut être décalé de quelques minutes). Un réveil
//   arrivé plus de [PointCaisse.retardMax] après l'heure prévue (téléphone éteint, rejoué au redémarrage) n'affiche
//   rien : il reprogramme seulement le suivant.
// iPhone : iOS n'exécute pas de code à heure fixe ; une notification locale QUOTIDIENNE est planifiée par heure, texte
//   fixe « Point de caisse de 12 h : touchez pour voir » (aucun montant).
// Toucher la notification ouvre le récap de caisse (ouverture_notifications.dart).
// Au lancement de l'application, tout est replanifié ([PointCaisse.auLancement]) — seulement si le point de caisse a
// déjà été réglé sur ce téléphone (sinon : aucun appel, aucun service démarré).
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/widgets.dart';

import '../notifications/alarmes_arriere_plan.dart';
import '../notifications/notifications_telephone.dart';
import '../notifications/ouverture_notifications.dart';
import '../plateforme/capacites.dart';
import 'point_caisse_textes.dart';
import 'recuperation_point_caisse.dart';
import 'reglages_point_caisse.dart';

/// Résultat d'une planification (affiché dans les réglages).
class EtatPointCaisse {
  /// Notifications autorisées pour l'application.
  final bool notificationsAutorisees;

  /// Android : réveils exacts (sinon inexacts, peuvent être décalés de quelques minutes). iOS : sans objet.
  final bool exactes;

  /// Heures effectivement planifiées.
  final int planifiees;
  const EtatPointCaisse({required this.notificationsAutorisees, required this.exactes, required this.planifiees});
}

class PointCaisse {
  PointCaisse._();

  /// Identifiants des réveils Android : [idBase] … [idBase] + 11 (un par heure).
  static const idBase = 7100;

  /// Préfixe des notifications planifiées iOS.
  static const prefixeIos = 'point_caisse_';

  /// Au-delà, un réveil en retard n'affiche rien (rejoué après un redémarrage).
  static const retardMax = Duration(hours: 2);

  /// Durée maximale du réveil gardé pendant la lecture (lecture bornée à 20 s).
  static const dureeEveil = Duration(seconds: 30);

  static DateTime Function() horloge = DateTime.now;

  /// Prochaine occurrence de [h] strictement après [apres] (heure locale ; changement d'heure respecté).
  static DateTime prochaine(DateTime apres, HeurePoint h) {
    final aujourdhui = DateTime(apres.year, apres.month, apres.day, h.heure, h.minute);
    return aujourdhui.isAfter(apres) ? aujourdhui : DateTime(apres.year, apres.month, apres.day + 1, h.heure, h.minute);
  }

  static Map<String, dynamic> parametres(HeurePoint h, DateTime prevu) => {'h': h.heure, 'm': h.minute, 'prevu': prevu.millisecondsSinceEpoch};

  static bool _lance = false;

  @visibleForTesting
  static void reinitialiser() => _lance = false;

  /// Au lancement (une fois) : replanifie si le point de caisse a déjà été réglé ici. N'échoue jamais.
  static Future<void> auLancement() async {
    if (_lance) return;
    _lance = true;
    try {
      if (await ReglagesPointCaisse.dejaRegle()) await synchroniser();
    } catch (_) {}
  }

  /// Applique les réglages enregistrés (ou [reglages]) : réveils Android ou notifications planifiées iOS.
  static Future<EtatPointCaisse> synchroniser({ReglagesPointCaisse? reglages}) async {
    final r = reglages ?? await ReglagesPointCaisse.charger();
    final p = NotificationsTelephone.plateforme;
    final autorisees = await p.autorisees();
    switch (Capacites.actuelles.systeme) {
      case SystemeAppareil.ios:
        await p.annulerPlanifiees(prefixeIos);
        var n = 0;
        if (r.actif) {
          for (final h in r.heures) {
            final ok = await p.planifierQuotidienne(
                id: '$prefixeIos${h.code}',
                heure: h.heure,
                minute: h.minute,
                titre: TextesPointCaisse.titreAnnonce(h),
                texte: TextesPointCaisse.texteAnnonce,
                charge: OuvertureNotifications.recapCaisse);
            if (ok) n++;
          }
        }
        return EtatPointCaisse(notificationsAutorisees: autorisees, exactes: false, planifiees: n);
      case SystemeAppareil.android:
        final alarmes = AlarmesArrierePlan.instance;
        if (!r.actif) {
          for (var i = 0; i < ReglagesPointCaisse.maxHeures; i++) {
            await alarmes.annuler(idBase + i);
          }
          return EtatPointCaisse(notificationsAutorisees: autorisees, exactes: await p.alarmesExactes(), planifiees: 0);
        }
        await alarmes.initialiser();
        final exacte = await p.alarmesExactes();
        final maintenant = horloge();
        var n = 0;
        for (var i = 0; i < ReglagesPointCaisse.maxHeures; i++) {
          if (i >= r.heures.length) {
            await alarmes.annuler(idBase + i);
            continue;
          }
          final h = r.heures[i];
          final quand = prochaine(maintenant, h);
          if (await alarmes.programmer(idBase + i, quand, pointCaisseReveil, exacte: exacte, parametres: parametres(h, quand))) n++;
        }
        return EtatPointCaisse(notificationsAutorisees: autorisees, exactes: exacte, planifiees: n);
      case SystemeAppareil.autre:
        return EtatPointCaisse(notificationsAutorisees: autorisees, exactes: false, planifiees: 0);
    }
  }

  /// Réveil Android du point de caisse [id] (paramètres : heure, minute, heure prévue).
  static Future<void> executer(int id, Map<String, dynamic> params) async {
    final hh = params['h'], mm = params['m'], prevuMs = params['prevu'];
    if (hh is! int || mm is! int || hh < 0 || hh > 23 || mm < 0 || mm > 59) return;
    final h = HeurePoint(hh, mm);
    final r = await ReglagesPointCaisse.charger();
    // Désactivé ou heure retirée entre-temps : rien (la planification a annulé ce réveil, ou le fera).
    if (!r.actif || !r.heures.contains(h)) return;
    final maintenant = horloge();
    final prevu = prevuMs is int ? DateTime.fromMillisecondsSinceEpoch(prevuMs) : maintenant;

    // 1. Réveil du lendemain, d'abord.
    final base = prevu.isAfter(maintenant) ? prevu : maintenant;
    final suivant = prochaine(base.add(const Duration(minutes: 1)), h);
    final p = NotificationsTelephone.plateforme;
    await AlarmesArrierePlan.instance
        .programmer(id, suivant, pointCaisseReveil, exacte: await p.alarmesExactes(), parametres: parametres(h, suivant));

    // 2. Réveil périmé (rejoué après un redémarrage) : rien à afficher.
    if (maintenant.difference(prevu) > retardMax) return;

    // 3. Chiffres puis notification.
    await afficher(h, r);
  }

  /// Lit les chiffres et affiche la notification de [h] (annonce sans montant si la lecture échoue).
  static Future<bool> afficher(HeurePoint h, ReglagesPointCaisse r) async {
    final p = NotificationsTelephone.plateforme;
    await p.garderEveille(dureeEveil);
    try {
      final res = await RecuperationPointCaisse.lire(horloge());
      final c = res.chiffres;
      final n = c != null ? TextesPointCaisse.avecChiffres(h, c, montantVerrouille: r.montantVerrouille) : TextesPointCaisse.annonce(h);
      return await p.afficher(n);
    } finally {
      await p.relacher();
    }
  }

  /// « Recevoir un essai maintenant » (réglages) : Android, même chemin qu'un réveil ; iOS, l'annonce fixe.
  static Future<bool> essai(ReglagesPointCaisse r) async {
    final m = horloge();
    final h = HeurePoint(m.hour, m.minute);
    if (Capacites.actuelles.ios) return NotificationsTelephone.plateforme.afficher(TextesPointCaisse.annonce(h));
    return afficher(h, r);
  }
}

/// Point d'entrée du réveil Android (isolat d'arrière-plan d'android_alarm_manager_plus).
@pragma('vm:entry-point')
Future<void> pointCaisseReveil(int id, Map<String, dynamic> params) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  try {
    await PointCaisse.executer(id, params);
  } catch (_) {
    // Jamais d'exception hors de l'isolat (aucun détail : il pourrait contenir un chiffre).
  }
}
