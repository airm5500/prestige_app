// lib/point_caisse/reglages_point_caisse.dart
// 3.22.0 — Réglages du « point de caisse » (notification à heures fixes), propres à CE téléphone :
//  - activé ou non (désactivé par défaut) ;
//  - heures choisies (heure:minute, 12 au plus, sans doublon, triées ; 12 h et 19 h proposées au départ) ;
//  - « Afficher le montant sur l'écran verrouillé » (désactivé par défaut ; Android seulement, iOS n'affiche jamais
//    de montant).
// Gardés dans les préférences (aucun chiffre de caisse, aucun identifiant : seulement ces choix).
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Une heure du point de caisse.
class HeurePoint implements Comparable<HeurePoint> {
  final int heure;
  final int minute;
  const HeurePoint(this.heure, this.minute) : assert(heure >= 0 && heure < 24 && minute >= 0 && minute < 60);

  /// « 12 h », « 12 h 30 », « 9 h 05 ».
  String get libelle => minute == 0 ? '$heure h' : '$heure h ${minute.toString().padLeft(2, '0')}';

  /// « 12:00 » (identifiants, préférences).
  String get code => '${heure.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  static HeurePoint? lire(Object? v) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch('$v');
    if (m == null) return null;
    final h = int.parse(m.group(1)!), mn = int.parse(m.group(2)!);
    if (h > 23 || mn > 59) return null;
    return HeurePoint(h, mn);
  }

  @override
  int compareTo(HeurePoint o) => heure != o.heure ? heure.compareTo(o.heure) : minute.compareTo(o.minute);

  @override
  bool operator ==(Object other) => other is HeurePoint && other.heure == heure && other.minute == minute;

  @override
  int get hashCode => Object.hash(heure, minute);

  @override
  String toString() => code;
}

class ReglagesPointCaisse {
  final bool actif;
  final List<HeurePoint> heures;
  final bool montantVerrouille;

  const ReglagesPointCaisse({this.actif = false, this.heures = heuresParDefaut, this.montantVerrouille = false});

  static const cle = 'point_caisse_reglages_v1';
  static const heuresParDefaut = [HeurePoint(12, 0), HeurePoint(19, 0)];
  static const maxHeures = 12;

  ReglagesPointCaisse copie({bool? actif, List<HeurePoint>? heures, bool? montantVerrouille}) => ReglagesPointCaisse(
        actif: actif ?? this.actif,
        heures: heures == null ? this.heures : normaliser(heures),
        montantVerrouille: montantVerrouille ?? this.montantVerrouille,
      );

  /// Sans doublon, triées, [maxHeures] au plus.
  static List<HeurePoint> normaliser(Iterable<HeurePoint> h) => (h.toSet().toList()..sort()).take(maxHeures).toList(growable: false);

  Map<String, Object> versJson() => {'actif': actif, 'heures': [for (final h in heures) h.code], 'montantVerrouille': montantVerrouille};

  static ReglagesPointCaisse depuisJson(Object? j) {
    if (j is! Map) return const ReglagesPointCaisse();
    final heures = j['heures'] is List ? [for (final v in j['heures'] as List) HeurePoint.lire(v)].whereType<HeurePoint>() : null;
    return ReglagesPointCaisse(
      actif: j['actif'] == true,
      heures: heures == null ? heuresParDefaut : normaliser(heures),
      montantVerrouille: j['montantVerrouille'] == true,
    );
  }

  /// Réglages enregistrés (défauts si rien, ou si illisible). N'échoue jamais.
  static Future<ReglagesPointCaisse> charger() async {
    try {
      final s = (await SharedPreferences.getInstance()).getString(cle);
      return s == null ? const ReglagesPointCaisse() : depuisJson(jsonDecode(s));
    } catch (_) {
      return const ReglagesPointCaisse();
    }
  }

  /// Le point de caisse a-t-il déjà été réglé sur ce téléphone ? (Sinon, rien n'est planifié ni annulé au lancement.)
  static Future<bool> dejaRegle() async {
    try {
      return (await SharedPreferences.getInstance()).containsKey(cle);
    } catch (_) {
      return false;
    }
  }

  Future<void> enregistrer() async => (await SharedPreferences.getInstance()).setString(cle, jsonEncode(versJson()));

  @override
  bool operator ==(Object other) =>
      other is ReglagesPointCaisse && other.actif == actif && other.montantVerrouille == montantVerrouille && _memes(other.heures, heures);

  static bool _memes(List<HeurePoint> a, List<HeurePoint> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(actif, montantVerrouille, Object.hashAll(heures));
}
