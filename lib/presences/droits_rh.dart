// lib/presences/droits_rh.dart
// 3.20.0 — droits « Ressources humaines » du compte connecté, tels que le serveur les révèle pendant la session.
// Prestige ne donne pas les droits à la connexion (POST /user/auth) : ils sont appris SANS requête de plus, à chaque
// réponse d'une route RH (RhRessource.java, @Path("v1/rh")) :
//  - réponse acceptée d'une route qui exige P_SM_RH (présence du jour de l'accueil, écrans Présences, congés) → oui ;
//  - refus « Vous n'avez pas accès aux ressources humaines. » (200 success:false) ou 403 « Droit manquant » → non ;
//  - GET /rh/droits (lue à l'ouverture de « Ressources humaines ») → `gerer` (P_SM_RH) et `valider`
//    (P_RH_VALIDER_CONGE, droit relu en base par le serveur à chaque appel).
// Tout est oublié à chaque connexion / déconnexion (ProfilAcces.utilisateur). Rien n'est enregistré sur l'appareil.
import 'package:flutter/foundation.dart';

class DroitsRh {
  DroitsRh._();

  /// Droit P_SM_RH : null tant que le serveur ne l'a pas dit pendant cette session.
  static final ValueNotifier<bool?> gerer = ValueNotifier<bool?>(null);

  /// Droit de valider / refuser les congés et absences (P_RH_VALIDER_CONGE) : null tant qu'inconnu.
  static bool? valider;

  /// Nouvelle session (connexion, déconnexion) : rien n'est connu.
  static void reinitialiser() {
    gerer.value = null;
    valider = null;
  }

  /// Le serveur a accepté ([oui]) ou refusé une route RH qui exige P_SM_RH.
  static void noterAcces(bool oui) {
    gerer.value = oui;
    if (!oui) valider = false;
  }
}
