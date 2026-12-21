// lib/point_caisse/recuperation_point_caisse.dart
// 3.22.0 — Lecture des chiffres du jour pour le point de caisse, EN ARRIÈRE-PLAN (isolat sans écran ni BuildContext) :
//  - même route et même corps que le récap de caisse : POST /caisse/fetch-tickez {description: ALL, dtStart = dtEnd =
//    aujourd'hui, 00:00 → 23:59, userId: ALL} (RecapCaisse.corps) ;
//  - adresse du serveur : celle de la Configuration (préférences, mode local / distant actif) ;
//  - SESSION : la session COURANTE du téléphone (cookie JSESSIONID du stockage sécurisé, celui de la dernière
//    connexion). L'application ne sait pas se reconnecter seule (le mot de passe de « Rester connecté » sert seulement
//    à pré-remplir l'écran de connexion) : aucune connexion n'est tentée ici, aucun mot de passe n'est lu, et rien
//    n'est écrit (le cookie n'est ni renouvelé ni effacé : une session refusée ici ne déconnecte pas l'application).
//    Pas de cookie, session expirée (401, « Veuillez vous connecter », {deconnecte:true}), droit manquant, serveur
//    injoignable, délai, erreur, réponse illisible → échec : la notification annonce le point SANS montant.
//  - aucun chiffre gardé (ni préférences, ni fichier, ni journal) : le résultat ne sert qu'à la notification ; le
//    journal ne note que la nature d'un échec.
import 'dart:async';
import 'dart:convert';

import '../donnees/recap_caisse_donnees.dart';
import '../services/api_service.dart';
import '../services/journal_app.dart';
import '../services/stockage_securise.dart';
import '../services/storage_service.dart';
import '../utils/adresse_serveur.dart';
import '../utils/constants.dart';
import 'point_caisse_textes.dart';

enum EchecPointCaisse {
  /// Adresse du serveur jamais configurée.
  configuration,

  /// Pas de session sur le téléphone, ou session refusée par le serveur.
  session,

  /// Droit manquant (403).
  droit,

  /// Serveur injoignable ou trop lent.
  reseau,

  /// Erreur du serveur.
  serveur,

  /// Réponse illisible.
  reponse,
}

class ResultatPointCaisse {
  final ChiffresPointCaisse? chiffres;
  final EchecPointCaisse? echec;
  const ResultatPointCaisse.chiffres(ChiffresPointCaisse this.chiffres) : echec = null;
  const ResultatPointCaisse.echec(EchecPointCaisse this.echec) : chiffres = null;
}

class RecuperationPointCaisse {
  RecuperationPointCaisse._();

  static const route = '/caisse/fetch-tickez';

  /// Délai de la lecture (au-delà : annonce sans montant).
  static Duration delai = const Duration(seconds: 20);

  /// Lit les chiffres du jour de [maintenant]. N'échoue jamais (échec rendu dans le résultat).
  static Future<ResultatPointCaisse> lire(DateTime maintenant) async {
    final r = await _lire(maintenant);
    if (r.echec != null) JournalApp.debug('Point de caisse : chiffres non lus (${r.echec!.name})');
    return r;
  }

  static Future<ResultatPointCaisse> _lire(DateTime maintenant) async {
    final Map<String, dynamic> reglages;
    try {
      reglages = await StorageService().loadAllSettings();
    } catch (_) {
      return const ResultatPointCaisse.echec(EchecPointCaisse.configuration);
    }
    if (reglages['isConfigured'] != true) return const ResultatPointCaisse.echec(EchecPointCaisse.configuration);
    final local = reglages['useLocal'] as bool? ?? true;
    final adresse = local ? reglages['localIp'] as String? ?? AppConstants.defaultLocalIp : reglages['remoteIp'] as String? ?? AppConstants.defaultRemoteIp;
    final racine = AdresseServeur.racine(adresse, reglages['port'] as String? ?? AppConstants.defaultPort, reglages['appName'] as String? ?? AppConstants.defaultAppName);

    final String? cookie;
    try {
      cookie = await CookieSecurise.instance.lire();
    } catch (_) {
      return const ResultatPointCaisse.echec(EchecPointCaisse.session);
    }
    if (cookie == null || cookie.isEmpty) return const ResultatPointCaisse.echec(EchecPointCaisse.session);

    final jour = DateTime(maintenant.year, maintenant.month, maintenant.day);
    final dynamic reponse;
    try {
      final url = Uri.parse('$racine${AppConstants.apiBasePath}$route');
      JournalApp.debug('Point de caisse : ${JournalApp.requete('POST', url)}');
      final r = await ApiService.client
          .post(url,
              headers: {'Content-Type': 'application/json; charset=UTF-8', 'Cookie': cookie},
              body: jsonEncode(RecapCaisse.corps(debut: jour, fin: jour)))
          .timeout(delai);
      final code = r.statusCode;
      if (code == 401) return const ResultatPointCaisse.echec(EchecPointCaisse.session);
      if (code == 403) return const ResultatPointCaisse.echec(EchecPointCaisse.droit);
      if (code < 200 || code >= 300) {
        return ResultatPointCaisse.echec(r.body.contains('Veuillez vous connecter') ? EchecPointCaisse.session : EchecPointCaisse.serveur);
      }
      if (r.body.trim().isEmpty) {
        reponse = null;
      } else {
        try {
          reponse = jsonDecode(utf8.decode(r.bodyBytes));
        } catch (_) {
          return const ResultatPointCaisse.echec(EchecPointCaisse.reponse);
        }
      }
    } catch (_) {
      // Délai, réseau absent, connexion refusée, certificat, adresse mal formée.
      return const ResultatPointCaisse.echec(EchecPointCaisse.reseau);
    }
    if (reponse is Map &&
        reponse['success'] == false &&
        (reponse['deconnecte'] == true || reponse['message'] == 'Veuillez vous connecter' || reponse['msg'] == 'Veuillez vous connecter')) {
      return const ResultatPointCaisse.echec(EchecPointCaisse.session);
    }
    if (reponse != null && reponse is! Map) return const ResultatPointCaisse.echec(EchecPointCaisse.reponse);
    try {
      final chiffres = ChiffresPointCaisse.depuis(RecapCaisse.lire(reponse == null ? null : Map<String, dynamic>.from(reponse as Map)));
      return chiffres.lisible ? ResultatPointCaisse.chiffres(chiffres) : const ResultatPointCaisse.echec(EchecPointCaisse.reponse);
    } catch (_) {
      return const ResultatPointCaisse.echec(EchecPointCaisse.reponse);
    }
  }
}
