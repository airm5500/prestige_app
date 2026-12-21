// lib/notifications/notifications_telephone.dart
// 3.22.0 — BRIQUE COMMUNE des notifications du téléphone (point de caisse aujourd'hui ; plus tard, alertes de la
// messagerie en arrière-plan, sans rien changer ici) :
//  - [CanalNotification] : canaux Android (nom et description visibles dans les réglages du téléphone) ;
//  - [NotificationLocale] : ce qui est affiché, avec la version de l'ÉCRAN VERROUILLÉ (jamais de chiffre) et la
//    destination ouverte au toucher ([charge], voir ouverture_notifications.dart) ;
//  - [PlateformeNotifications] : greffon local `packages/notifications_prestige` (canal « prestige/notifications »),
//    remplaçable dans les tests ([NotificationsTelephone.plateforme]).
// Rien n'est journalisé : ni titre, ni texte, ni charge (seulement le type d'un échec).
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../plateforme/capacites.dart';
import '../services/journal_app.dart';

/// Canaux de notification (Android : un canal par sujet, réglable par l'utilisateur dans les réglages du téléphone).
enum CanalNotification {
  pointCaisse('point_caisse', 'Point de caisse', 'Point de la caisse aux heures choisies dans Prestige Pharmacien');
  // Plus tard : messagerie('messagerie', 'Messages', 'Nouveaux messages des collègues').

  final String id;
  final String nom;
  final String description;
  const CanalNotification(this.id, this.nom, this.description);
}

/// Une notification à afficher.
class NotificationLocale {
  /// Identifiant (une nouvelle notification de même identifiant remplace la précédente).
  final int id;
  final CanalNotification canal;
  final String titre;
  final String texte;

  /// Contenu privé (chiffres) : sur l'écran verrouillé, seule la version publique ([titrePublic], [textePublic]) est
  /// montrée. Faux : la notification entière est visible sur l'écran verrouillé.
  final bool prive;
  final String titrePublic;
  final String textePublic;

  /// Destination ouverte au toucher (ex. « recap_caisse »).
  final String charge;

  const NotificationLocale({
    required this.id,
    required this.canal,
    required this.titre,
    required this.texte,
    required this.charge,
    this.prive = false,
    this.titrePublic = '',
    this.textePublic = '',
  });

  Map<String, Object> versCanal() => {
        'id': id,
        'canal': canal.id,
        'nomCanal': canal.nom,
        'descriptionCanal': canal.description,
        'titre': titre,
        'texte': texte,
        'prive': prive,
        'titrePublic': titrePublic,
        'textePublic': textePublic,
        'charge': charge,
      };
}

/// Ce que le téléphone sait faire en matière de notifications.
abstract class PlateformeNotifications {
  /// Affiche tout de suite (Android : depuis l'application ou l'arrière-plan ; iOS : application ouverte).
  Future<bool> afficher(NotificationLocale n);
  Future<void> annuler(int id);

  /// iOS : notification quotidienne planifiée à heure:minute (texte fixe), identifiant [id].
  Future<bool> planifierQuotidienne({required String id, required int heure, required int minute, required String titre, required String texte, required String charge});

  /// iOS : retire les notifications planifiées dont l'identifiant commence par [prefixe].
  Future<void> annulerPlanifiees(String prefixe);

  /// Demande l'autorisation d'afficher des notifications (Android 13+ : POST_NOTIFICATIONS ; iOS : alerte et son).
  Future<bool> autoriser();

  /// Notifications autorisées pour l'application.
  Future<bool> autorisees();

  /// Android 12+ : alarmes exactes permises (« Alarmes et rappels ») ; vrai avant Android 12 ; faux sur iOS.
  Future<bool> alarmesExactes();

  /// Android 12+ : ouvre le réglage système « Alarmes et rappels » de l'application.
  Future<bool> ouvrirReglageAlarmes();

  /// Android : réveil gardé (borné) le temps de lire les chiffres en arrière-plan, puis relâché.
  Future<void> garderEveille(Duration duree);
  Future<void> relacher();

  /// Charge de la notification qui a lancé l'application (une seule fois), sinon null.
  Future<String?> chargeLancement();

  /// Appelé quand une notification est touchée application ouverte.
  set surToucher(void Function(String charge)? f);
}

/// Greffon local `packages/notifications_prestige`.
class PlateformeNotificationsCanal implements PlateformeNotifications {
  static const canal = MethodChannel('prestige/notifications');

  void Function(String)? _surToucher;

  @override
  set surToucher(void Function(String charge)? f) {
    _surToucher = f;
    canal.setMethodCallHandler(f == null
        ? null
        : (call) async {
            if (call.method == 'touchee' && call.arguments is String) _surToucher?.call(call.arguments as String);
          });
  }

  Future<T?> _appel<T>(String methode, [Map<String, Object>? arguments]) async {
    try {
      return await canal.invokeMethod<T>(methode, arguments);
    } on MissingPluginException {
      return null; // tests, plateforme sans greffon
    } catch (e) {
      JournalApp.debug('Notifications : $methode en échec (${e.runtimeType})');
      return null;
    }
  }

  @override
  Future<bool> afficher(NotificationLocale n) async => await _appel<bool>('afficher', n.versCanal()) ?? false;

  @override
  Future<void> annuler(int id) => _appel<bool>('annuler', {'id': id});

  @override
  Future<bool> planifierQuotidienne({required String id, required int heure, required int minute, required String titre, required String texte, required String charge}) async =>
      await _appel<bool>('planifierQuotidienne', {'id': id, 'heure': heure, 'minute': minute, 'titre': titre, 'texte': texte, 'charge': charge}) ?? false;

  @override
  Future<void> annulerPlanifiees(String prefixe) => _appel<int>('annulerPlanifiees', {'prefixe': prefixe});

  @override
  Future<bool> autoriser() async {
    if (Capacites.actuelles.ios) return await _appel<bool>('autoriser') ?? false;
    // Android 13+ : fenêtre du système (POST_NOTIFICATIONS) ; avant : toujours accordé (réglage du téléphone).
    try {
      final s = await Permission.notification.request();
      return s.isGranted || s.isLimited || s.isProvisional;
    } catch (e) {
      JournalApp.debug('Notifications : autorisation en échec (${e.runtimeType})');
      return autorisees();
    }
  }

  @override
  Future<bool> autorisees() async => await _appel<bool>('autorisees') ?? false;

  @override
  Future<bool> alarmesExactes() async => !Capacites.actuelles.ios && (await _appel<bool>('alarmesExactes') ?? false);

  @override
  Future<bool> ouvrirReglageAlarmes() async => await _appel<bool>('ouvrirReglageAlarmes') ?? false;

  @override
  Future<void> garderEveille(Duration duree) => _appel<bool>('garderEveille', {'ms': duree.inMilliseconds});

  @override
  Future<void> relacher() => _appel<bool>('relacher');

  @override
  Future<String?> chargeLancement() => _appel<String>('lancement');
}

class NotificationsTelephone {
  NotificationsTelephone._();

  /// Plateforme utilisée (remplaçable dans les tests).
  static PlateformeNotifications plateforme = PlateformeNotificationsCanal();

  @visibleForTesting
  static void reinitialiser() => plateforme = PlateformeNotificationsCanal();
}
