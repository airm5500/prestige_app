// Prestige Pharmacien 3.22.0 — notifications locales iOS (UserNotifications), greffon local sans dépendance.
//
// iOS n'exécute pas de code à heure fixe : la notification du point de caisse est PLANIFIÉE ici, quotidienne, avec un
// texte fixe (aucun chiffre). Aucune capacité Push : notifications locales seulement.
//
// Canal « prestige/notifications » (lib/notifications/notifications_telephone.dart) :
//  - autoriser : demande l'autorisation (alerte, son) ; renvoie vrai si accordée
//  - autorisees : autorisation accordée (ou provisoire)
//  - planifierQuotidienne {id, heure, minute, titre, texte, charge} : chaque jour à heure:minute (heure locale du
//    téléphone, changement d'heure et de fuseau suivis par iOS)
//  - annulerPlanifiees {prefixe} : retire les notifications planifiées dont l'identifiant commence par « prefixe »
//  - afficher {id, titre, texte, charge} : notification immédiate
//  - annuler {id}
//  - lancement : charge de la notification touchée avant que l'application soit prête (une seule fois)
//  Appel vers Dart : « touchee » (charge) quand une notification est touchée.
// Rien n'est journalisé.
import Flutter
import UIKit
import UserNotifications

@objc(NotificationsPrestigePlugin)
public class NotificationsPrestigePlugin: NSObject, FlutterPlugin, UNUserNotificationCenterDelegate {
  // Le délégué du centre de notifications est une référence faible : l'instance est gardée ici.
  private static var instance: NotificationsPrestigePlugin?

  private var canal: FlutterMethodChannel?
  private var chargeEnAttente: String?
  private var dartPret = false

  public static func register(with registrar: FlutterPluginRegistrar) {
    let canal = FlutterMethodChannel(name: "prestige/notifications", binaryMessenger: registrar.messenger())
    let i = NotificationsPrestigePlugin()
    i.canal = canal
    instance = i
    registrar.addMethodCallDelegate(i, channel: canal)
    UNUserNotificationCenter.current().delegate = i
  }

  private func texte(_ a: [String: Any], _ cle: String) -> String {
    return a[cle] as? String ?? ""
  }

  private func contenu(_ a: [String: Any]) -> UNMutableNotificationContent {
    let c = UNMutableNotificationContent()
    c.title = texte(a, "titre")
    c.body = texte(a, "texte")
    c.sound = UNNotificationSound.default
    c.userInfo = ["charge": texte(a, "charge")]
    return c
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let a = call.arguments as? [String: Any] ?? [:]
    let centre = UNUserNotificationCenter.current()
    switch call.method {
    case "autoriser":
      centre.requestAuthorization(options: [.alert, .sound]) { accordee, _ in
        DispatchQueue.main.async { result(accordee) }
      }
    case "autorisees":
      centre.getNotificationSettings { reglages in
        let ok = reglages.authorizationStatus == .authorized || reglages.authorizationStatus == .provisional
        DispatchQueue.main.async { result(ok) }
      }
    case "planifierQuotidienne":
      var quand = DateComponents()
      quand.hour = a["heure"] as? Int ?? 12
      quand.minute = a["minute"] as? Int ?? 0
      let declencheur = UNCalendarNotificationTrigger(dateMatching: quand, repeats: true)
      let demande = UNNotificationRequest(identifier: texte(a, "id"), content: contenu(a), trigger: declencheur)
      centre.add(demande) { erreur in
        DispatchQueue.main.async { result(erreur == nil) }
      }
    case "annulerPlanifiees":
      let prefixe = texte(a, "prefixe")
      centre.getPendingNotificationRequests { demandes in
        let ids = demandes.map { $0.identifier }.filter { !prefixe.isEmpty && $0.hasPrefix(prefixe) }
        centre.removePendingNotificationRequests(withIdentifiers: ids)
        DispatchQueue.main.async { result(ids.count) }
      }
    case "afficher":
      let demande = UNNotificationRequest(identifier: "\(a["id"] ?? "0")", content: contenu(a), trigger: nil)
      centre.add(demande) { erreur in
        DispatchQueue.main.async { result(erreur == nil) }
      }
    case "annuler":
      let id = "\(a["id"] ?? "")"
      centre.removeDeliveredNotifications(withIdentifiers: [id])
      centre.removePendingNotificationRequests(withIdentifiers: [id])
      result(true)
    case "lancement":
      dartPret = true
      let charge = chargeEnAttente
      chargeEnAttente = nil
      result(charge)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // Application au premier plan : la notification s'affiche quand même (bannière).
  public func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                     withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
    if #available(iOS 14.0, *) {
      completionHandler([.banner, .list, .sound])
    } else {
      completionHandler([.alert, .sound])
    }
  }

  // Notification touchée : charge transmise à l'application (gardée si elle n'est pas encore prête).
  public func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                     withCompletionHandler completionHandler: @escaping () -> Void) {
    let charge = response.notification.request.content.userInfo["charge"] as? String ?? ""
    if dartPret, let canal = canal {
      canal.invokeMethod("touchee", arguments: charge)
    } else {
      chargeEnAttente = charge
    }
    completionHandler()
  }
}
