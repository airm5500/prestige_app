# notifications_prestige (greffon local, 3.22.0)

Notifications du téléphone pour Prestige Pharmacien, sans dépendance externe :

- **Android** (Java, `android/`) : canal de notification, visibilité privée + **version publique** pour l'écran
  verrouillé (ce que `flutter_local_notifications` ne sait pas faire), ouverture de l'application au toucher avec une
  « charge » (`prestige_notification_charge`), état des alarmes exactes et lien vers le réglage « Alarmes et rappels »,
  verrou de veille borné pendant la lecture des chiffres en arrière-plan.
- **iOS** (Swift, `ios/`) : autorisation, notification quotidienne planifiée (`UNCalendarNotificationTrigger`, heure
  locale), notification immédiate, ouverture au toucher. Notifications **locales** seulement : aucune capacité Push.

Aucun code Dart ici : l'application parle au greffon par le canal `prestige/notifications`
(`lib/notifications/notifications_telephone.dart`). La planification Android (réveil de l'application à heure fixe)
est faite par `android_alarm_manager_plus` (`lib/notifications/alarmes_arriere_plan.dart`).
