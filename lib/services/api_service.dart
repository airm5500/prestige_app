// lib/services/api_service.dart

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show compute;
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:flutter/material.dart';

import '../demo/mode_demo.dart';
import '../providers/ip_config_provider.dart';
import 'journal_app.dart';
import 'stockage_securise.dart';
import '../utils/adresse_serveur.dart';
import '../utils/constants.dart';
// Assurez-vous que ces fichiers existent bien dans votre projet
import '../models/common_data_model.dart';
import '../models/etat_stock_article_model.dart';
import '../models/suivi_peremption_model.dart';
import '../models/licence_model.dart';
import '../models/bon_livraison_model.dart';
import '../models/licence_lookup.dart';

export '../models/licence_lookup.dart';

/// Nature d'un échec d'appel au serveur (≠ liste vide).
enum NatureErreur {
  /// Aucun serveur ne répond (Wi-Fi, données mobiles, adresse, serveur éteint).
  reseau,

  /// Le serveur n'a pas répondu à temps.
  delai,

  /// Erreur interne du serveur (HTTP 5xx).
  serveur,

  /// Session expirée (HTTP 401 ou « Veuillez vous connecter ») : reconnexion.
  session,

  /// Droit manquant (HTTP 403).
  droit,

  /// Demande refusée (autre code HTTP 4xx).
  refus,

  /// Réponse illisible.
  reponse,
}

/// Échec de chargement (à distinguer d'une liste vide). Même nom et même usage que dans prestige_vente_app.
class ApiLoadException implements Exception {
  final String message;
  final NatureErreur nature;
  final int? code;

  /// Le serveur a REFUSÉ la connexion (port fermé : PC serveur éteint ou Payara arrêté). Depuis la 3.10.3, c'est le
  /// cas « serveur injoignable » (comme le Wi-Fi coupé) ; l'indication reste pour le diagnostic.
  final bool connexionRefusee;

  /// Le serveur répond mais Prestige n'y est pas déployé (3.10.3) : 404 de Payara (route toujours présente, ou
  /// confirmé par /officine) ou 502 / 503 / 504.
  final bool prestigeNonDeploye;

  /// 3.18.1 — Écriture refusée parce que l'heure du SERVEUR est fausse (HTTP 423, `horlogeBloquee:true`, serveur du
  /// 24/11) : [message] est celui du serveur, affiché tel quel ; ni panne, ni réseau, ni erreur inconnue.
  final bool horlogeBloquee;
  const ApiLoadException(this.message,
      {this.nature = NatureErreur.reseau,
      this.code,
      this.connexionRefusee = false,
      this.prestigeNonDeploye = false,
      this.horlogeBloquee = false});

  /// 3.18.1 — Refus « heure du serveur fausse » (HTTP 423) : demande refusée ([NatureErreur.refus]), message du
  /// serveur tel quel. Rien n'est enregistré ; aucune relance automatique (seuls l'administrateur ou la tâche Windows
  /// du serveur remettent l'heure).
  const ApiLoadException.horloge(this.message)
      : nature = NatureErreur.refus,
        code = codeHorlogeBloquee,
        connexionRefusee = false,
        prestigeNonDeploye = false,
        horlogeBloquee = true;

  /// Code HTTP du refus « heure du serveur fausse ».
  static const codeHorlogeBloquee = 423;

  /// Message affiché si le serveur répond 423 sans message lisible.
  static const messageHorlogeParDefaut = 'Opération refusée par le serveur (code 423).';

  /// Titre des écrans pour ce refus.
  static const titreHorloge = 'Heure du serveur fausse';

  /// Prestige pas déployé (démarrage ou redéploiement) : message « Serveur indisponible ».
  const ApiLoadException.nonDeploye(int this.code)
      : message = messageServeurIndisponible,
        nature = NatureErreur.serveur,
        connexionRefusee = false,
        prestigeNonDeploye = true,
        horlogeBloquee = false;

  /// Cas 2 du pharmacien (3.10.3) : le serveur répond, Prestige n'est pas déployé.
  static const messageServeurIndisponible =
      'Serveur indisponible : Prestige est en cours de démarrage ou de redéploiement. Veuillez réessayer dans un instant.';

  /// Titre court des écrans pour ce cas.
  static const titreServeurIndisponible = 'Serveur indisponible';

  /// Codes HTTP d'un serveur qui répond sans Prestige (Bad Gateway, Service Unavailable, Gateway Timeout).
  static const codesIndisponible = {502, 503, 504};

  /// Prestige n'est pas déployé (cas 2) ; ≠ serveur injoignable (cas 1 : Wi-Fi, PC éteint, Payara arrêté, délai).
  bool get serveurIndisponible => prestigeNonDeploye;

  /// Cas 1 du pharmacien (3.10.3) : Wi-Fi bon mais serveur injoignable (réseau absent, hôte inaccessible, connexion
  /// refusée = PC serveur éteint ou Payara arrêté).
  static const messageReseau = 'Serveur injoignable. Vérifiez le Wi-Fi et que le PC serveur est allumé.';
  static const messageDelai = 'Le serveur met trop de temps à répondre. Vérifiez le réseau puis réessayez.';
  static const messageSession = 'Session expirée. Reconnectez-vous.';
  static const messageDroit = 'Accès refusé : ce compte n\'a pas le droit de consulter ces données.';
  static const messageReponse = 'Réponse inattendue du serveur.';
  static const messageCertificat = 'Connexion sécurisée (HTTPS) impossible : certificat du serveur refusé.';
  static const messageAdresse = 'Adresse du serveur incorrecte. Vérifiez la configuration.';

  /// 3.17.1 : requête abandonnée par l'application (écran fermé) ; jamais affiché à l'utilisateur.
  static const messageAnnulee = 'Requête annulée.';

  /// La requête a été abandonnée par l'application ([ApiService.get] avec « annulation »).
  bool get annulee => message == messageAnnulee;

  /// Titre des écrans quand le certificat HTTPS du serveur est refusé (≠ « Serveur injoignable », 3.9.1).
  static const titreCertificat = 'Certificat du serveur refusé';

  /// Le serveur a répondu, mais son certificat HTTPS n'est pas reconnu (poignée de main refusée).
  bool get certificatRefuse => message == messageCertificat;

  /// Même échec, précisé par ce qui n'a pas pu être chargé (« … (rayons non chargés) »).
  ApiLoadException pour(String quoi) {
    switch (nature) {
      case NatureErreur.reseau:
        return ApiLoadException(message == messageReseau
            ? 'Serveur injoignable ($quoi non chargés). Vérifiez le Wi-Fi et que le PC serveur est allumé.'
            : message, nature: nature, code: code, connexionRefusee: connexionRefusee);
      case NatureErreur.delai:
        return ApiLoadException('Le serveur met trop de temps à répondre ($quoi non chargés). Vérifiez le réseau puis réessayez.',
            nature: nature, code: code);
      case NatureErreur.serveur:
        if (prestigeNonDeploye) return this;
        return ApiLoadException('Erreur du serveur (code $code) lors du chargement des $quoi.', nature: nature, code: code);
      case NatureErreur.session:
      case NatureErreur.droit:
      case NatureErreur.refus:
      case NatureErreur.reponse:
        return this;
    }
  }

  @override
  String toString() => message;
}

/// Fichier téléchargé ([ApiService.getBytes]).
class FichierTelecharge {
  final Uint8List octets;

  /// Nom proposé (en-tête Content-Disposition du serveur, nettoyé), ex. « tableau_rh.xlsx ».
  final String nom;

  /// Type annoncé par le serveur (application/pdf…).
  final String type;
  const FichierTelecharge(this.octets, this.nom, this.type);

  /// « attachment; filename=tableau_rh.xlsx » → « tableau_rh.xlsx » ; seuls lettres, chiffres, « . », « _ »,
  /// « - » sont gardés (jamais de chemin) ; [defaut] si rien d'utilisable.
  static String nomDepuisEntete(String? entete, String defaut) {
    final m = RegExp(r'''filename\*?=(?:UTF-8'')?"?([^";]+)"?''', caseSensitive: false).firstMatch(entete ?? '');
    var nom = (m?.group(1) ?? '').split(RegExp(r'[\\/]')).last.trim();
    nom = nom.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_').replaceFirst(RegExp(r'^\.+'), '');
    if (nom.isEmpty) return defaut;
    return nom.length > 80 ? nom.substring(nom.length - 80) : nom;
  }
}

class ApiService {
  ApiService._privateConstructor();
  static final ApiService _instance = ApiService._privateConstructor();
  factory ApiService() {
    return _instance;
  }

  String? _sessionCookie;

  /// Client HTTP (remplaçable dans les tests par un `MockClient` de package:http/testing.dart).
  static http.Client client = http.Client();

  // --- INFRASTRUCTURE DE BASE ---

  static Future<bool> ping(String ip, String port, String appName) async {
    if (ip.trim().isEmpty) {
      return false;
    }
    // Adresse avec ou sans protocole (« https://… » accepté, HTTP par défaut).
    final url = Uri.parse(AdresseServeur.racine(ip, port, appName));
    try {
      await client.head(url).timeout(const Duration(seconds: 5));
      return true;
    } catch (e) {
      JournalApp.debug('Test de connexion échoué (${JournalApp.requete('HEAD', url)}) : ${e.runtimeType}');
      return false;
    }
  }

  // Cookie de session : stockage sécurisé (migration transparente de l'ancienne clé en clair
  // `session_cookie`, repli sans perte si le stockage sûr échoue) — voir stockage_securise.dart.
  Future<void> loadSessionCookie() async {
    _sessionCookie = await CookieSecurise.instance.lire();
  }

  /// Cookie de la RÉPONSE de connexion : le serveur renouvelle JSESSIONID à chaque connexion (audit du 12/10),
  /// seul ce nouveau cookie est valable. Plusieurs cookies peuvent arriver dans le même en-tête (séparés par
  /// « , ») : on garde JSESSIONID, sinon le premier cookie (comportement d'origine).
  static String extraireCookieSession(String rawCookie) {
    final morceaux = rawCookie.split(RegExp(r'[;,]')).map((c) => c.trim()).where((c) => c.isNotEmpty);
    final session = morceaux.where((c) => c.startsWith('JSESSIONID=')).firstOrNull;
    if (session != null) return session;
    return rawCookie.contains(';') ? rawCookie.substring(0, rawCookie.indexOf(';')) : rawCookie;
  }

  Future<void> setSessionCookie(String rawCookie) async {
    _numeroSession++;
    _sessionCookie = extraireCookieSession(rawCookie);
    await CookieSecurise.instance.ecrire(_sessionCookie!);
  }

  /// Numéro de la session : augmente à chaque connexion (nouveau cookie) et à chaque déconnexion.
  int _numeroSession = 0;

  /// Empreinte de la session et du client HTTP en cours (3.16.0, clés des caches courts, lib/donnees/cache_court.dart) :
  /// change à chaque connexion / déconnexion (et quand un test remplace le client). Le cookie n'y figure pas ; sa
  /// relecture au démarrage (loadSessionCookie : même session) ne la change pas.
  int get empreinteSession => Object.hash(identityHashCode(client), _numeroSession);

  /// Adresse du serveur modifiée dans la Configuration : les caches courts repartent de zéro.
  void serveurModifie() => _numeroSession++;

  /// Mode démonstration (lib/demo/mode_demo.dart) : session fictive EN MÉMOIRE, rien n'est enregistré.
  void entrerDemo() {
    _numeroSession++;
    _sessionCookie = 'JSESSIONID=demonstration';
  }

  /// Fin de la démonstration : nouvelle empreinte de session, cookie réel relu (stockage sécurisé intact).
  Future<void> quitterDemo() async {
    _numeroSession++;
    _sessionCookie = null;
    await loadSessionCookie();
  }

  Future<void> clearSessionCookie() async {
    _numeroSession++;
    _sessionCookie = null;
    await CookieSecurise.instance.effacer();
  }

  /// [entetes] : en-têtes propres à un appel (3.21.0, messagerie : `X-Client-Ref`, `X-Appareil`), jamais journalisés.
  Map<String, String> _getHeaders([Map<String, String>? entetes]) {
    final headers = <String, String>{
      'Content-Type': 'application/json; charset=UTF-8',
      ...?entetes,
    };
    if (_sessionCookie != null) {
      headers['Cookie'] = _sessionCookie!;
    }
    return headers;
  }

  // --- MÉTHODES GÉNÉRIQUES HTTP ---
  //
  // Tout échec lève une [ApiLoadException] dont la [NatureErreur] distingue : serveur injoignable,
  // délai dépassé, erreur du serveur (5xx), session expirée (401 → reconnexion), droit manquant (403),
  // demande refusée (autre 4xx) et réponse illisible. Une réponse vide ou une liste vide n'est JAMAIS
  // une erreur : c'est une vraie absence de données. Les messages reprennent ceux de prestige_vente_app.

  static const delaiPost = Duration(seconds: 20);
  static const delaiGet = Duration(seconds: 45);

  /// Appelé à chaque session expirée détectée (en plus du `onSessionInvalid` de l'appel) :
  /// AuthProvider s'y abonne pour revenir à l'écran de connexion, même depuis un écran qui ne passe pas
  /// de `onSessionInvalid`.
  static VoidCallback? surSessionExpiree;

  Future<Map<String, dynamic>> post(BuildContext context, String endpoint, Map<String, dynamic> body,
      {VoidCallback? onSessionInvalid, Map<String, String>? entetes}) async {
    if (ModeDemo.bloquee('POST', endpoint)) throw ModeDemo.refuser();
    final ipProvider = Provider.of<IpConfigProvider>(context, listen: false);
    final url = Uri.parse('${ipProvider.activeBaseUrl}$endpoint');
    JournalApp.debug(JournalApp.requete('POST', url));

    final response = await _envoyer(() => client.post(url, headers: _getHeaders(entetes), body: jsonEncode(body)), delaiPost);
    if (endpoint == AppConstants.authEndpoint && response.headers['set-cookie'] != null) {
      await setSessionCookie(response.headers['set-cookie']!);
    }
    final decoded = await _verifier404(ipProvider.activeBaseUrl, endpoint, () => _handleResponse(response, onSessionInvalid));
    if (decoded == null) return <String, dynamic>{};
    if (decoded is! Map<String, dynamic>) {
      throw const ApiLoadException(ApiLoadException.messageReponse, nature: NatureErreur.reponse);
    }
    return decoded;
  }

  /// [delai] : délai d'attente de cette requête (par défaut [delaiGet]) ; les calculs longs demandés explicitement
  /// (vague 2 : 3 ans, 24 / 36 mois, contrôle du pilotage) attendent plus longtemps, toujours de façon bornée.
  /// 3.17.1 : [annulation] (facultatif) : quand ce futur se termine, la requête est ABANDONNÉE pour de bon (connexion
  /// fermée par le client HTTP, http.AbortableRequest) et l'appel échoue avec [ApiLoadException.annulee].
  Future<dynamic> get(BuildContext context, String endpoint,
      {Map<String, String>? queryParams,
      VoidCallback? onSessionInvalid,
      Duration? delai,
      Future<void>? annulation,
      Map<String, String>? entetes}) async {
    if (ModeDemo.bloquee('GET', endpoint)) throw ModeDemo.refuser();
    final ipProvider = Provider.of<IpConfigProvider>(context, listen: false);
    var uri = Uri.parse('${ipProvider.activeBaseUrl}$endpoint');

    if (queryParams != null) {
      uri = uri.replace(queryParameters: queryParams);
    }
    JournalApp.debug(JournalApp.requete('GET', uri));
    final response = await _envoyer(
        () => annulation == null ? client.get(uri, headers: _getHeaders(entetes)) : _getAnnulable(uri, annulation), delai ?? delaiGet);
    return _verifier404(ipProvider.activeBaseUrl, endpoint, () => _handleResponse(response, onSessionInvalid));
  }

  /// GET abandonnable : la connexion est fermée quand [annulation] se termine (client dart:io) ; un client qui ne sait
  /// pas abandonner (client de test) voit quand même l'appel échouer tout de suite.
  Future<http.Response> _getAnnulable(Uri uri, Future<void> annulation) {
    final req = http.AbortableRequest('GET', uri, abortTrigger: annulation)..headers.addAll(_getHeaders());
    final envoi = client.send(req).then(http.Response.fromStream);
    return Future.any([envoi, annulation.then<http.Response>((_) => throw http.RequestAbortedException(uri))]);
  }

  /// 3.16.0 (« CA crédit lent ») : taille de réponse à partir de laquelle [getLourd] décode HORS du fil de l'interface.
  static const seuilDecodageIsole = 256 * 1024;

  /// GET d'une route qui peut renvoyer une très grande liste (ex. /ca-credit, non paginé par le serveur) : même
  /// requête, mêmes contrôles et mêmes erreurs que [get], mais une réponse de [seuilDecodageIsole] octets ou plus est
  /// décodée ET lue par [lire] dans un isolat (compute) : l'écran reste fluide pendant le décodage. [lire] doit être
  /// une fonction statique ou de premier niveau (envoyée à l'isolat).
  Future<T> getLourd<T>(BuildContext context, String endpoint, T Function(dynamic data) lire,
      {Map<String, String>? queryParams, VoidCallback? onSessionInvalid, Duration? delai}) async {
    if (ModeDemo.bloquee('GET', endpoint)) throw ModeDemo.refuser();
    final ipProvider = Provider.of<IpConfigProvider>(context, listen: false);
    var uri = Uri.parse('${ipProvider.activeBaseUrl}$endpoint');
    if (queryParams != null) uri = uri.replace(queryParameters: queryParams);
    JournalApp.debug(JournalApp.requete('GET', uri));
    final response = await _envoyer(() => client.get(uri, headers: _getHeaders()), delai ?? delaiGet);
    final code = response.statusCode;
    if (code >= 200 && code < 300 && response.bodyBytes.length >= seuilDecodageIsole) {
      try {
        return await compute(_decoderEtLire<T>, (response.bodyBytes, lire));
      } catch (_) {
        JournalApp.debug('Réponse illisible (JSON incorrect)');
        throw const ApiLoadException(ApiLoadException.messageReponse, nature: NatureErreur.reponse);
      }
    }
    return lire(await _verifier404(ipProvider.activeBaseUrl, endpoint, () => _handleResponse(response, onSessionInvalid)));
  }

  static T _decoderEtLire<T>((Uint8List, T Function(dynamic)) m) => m.$2(jsonDecode(utf8.decode(m.$1)));

  Future<dynamic> getV3(BuildContext context, String endpoint, {Map<String, String>? queryParams, VoidCallback? onSessionInvalid}) async {
    if (ModeDemo.bloquee('GET', endpoint)) throw ModeDemo.refuser();
    final ipProvider = Provider.of<IpConfigProvider>(context, listen: false);
    final baseUrl = ipProvider.activeBaseUrlV3;

    var uri = Uri.parse('$baseUrl$endpoint');

    if (queryParams != null) {
      uri = uri.replace(queryParameters: queryParams);
    }
    JournalApp.debug(JournalApp.requete('GET', uri));
    final response = await _envoyer(() => client.get(uri, headers: _getHeaders()), delaiGet);
    return _verifier404(ipProvider.activeBaseUrl, endpoint, () => _handleResponse(response, onSessionInvalid));
  }

  Future<Map<String, dynamic>> delete(BuildContext context, String endpoint, {VoidCallback? onSessionInvalid}) async {
    if (ModeDemo.bloquee('DELETE', endpoint)) throw ModeDemo.refuser();
    final ipProvider = Provider.of<IpConfigProvider>(context, listen: false);
    final baseUrl = ipProvider.activeBaseUrl;
    final url = Uri.parse('$baseUrl$endpoint');
    JournalApp.debug(JournalApp.requete('DELETE', url));

    final response = await _envoyer(() => client.delete(url, headers: _getHeaders()), delaiGet);
    final decoded = await _verifier404(baseUrl, endpoint, () => _handleResponse(response, onSessionInvalid));
    if (decoded == null) return <String, dynamic>{};
    if (decoded is! Map<String, dynamic>) {
      throw const ApiLoadException(ApiLoadException.messageReponse, nature: NatureErreur.reponse);
    }
    return decoded;
  }

  /// PUT sans corps, paramètres dans l'adresse (vague 3 : pointage des BL, N° de séquence, référence d'avoir).
  /// Mêmes natures d'échec que [post] ; délai [delaiPost].
  Future<Map<String, dynamic>> put(BuildContext context, String endpoint,
      {Map<String, String>? queryParams, VoidCallback? onSessionInvalid}) async {
    if (ModeDemo.bloquee('PUT', endpoint)) throw ModeDemo.refuser();
    final ipProvider = Provider.of<IpConfigProvider>(context, listen: false);
    var uri = Uri.parse('${ipProvider.activeBaseUrl}$endpoint');
    if (queryParams != null) uri = uri.replace(queryParameters: queryParams);
    JournalApp.debug(JournalApp.requete('PUT', uri));
    final response = await _envoyer(() => client.put(uri, headers: _getHeaders()), delaiPost);
    return _objet(await _verifier404(ipProvider.activeBaseUrl, endpoint, () => _handleResponse(response, onSessionInvalid)));
  }

  /// POST d'un corps JSON avec paramètres dans l'adresse (vague 3 : /rappels-habitude/marquer?statut=).
  Future<Map<String, dynamic>> postAvecParametres(BuildContext context, String endpoint, Map<String, dynamic> body,
      {Map<String, String>? queryParams, VoidCallback? onSessionInvalid, Duration? delai}) async {
    if (ModeDemo.bloquee('POST', endpoint)) throw ModeDemo.refuser();
    final ipProvider = Provider.of<IpConfigProvider>(context, listen: false);
    var uri = Uri.parse('${ipProvider.activeBaseUrl}$endpoint');
    if (queryParams != null) uri = uri.replace(queryParameters: queryParams);
    JournalApp.debug(JournalApp.requete('POST', uri));
    // [delai] : calcul long demandé explicitement (actualisation des rappels) ; sinon [delaiPost].
    final response = await _envoyer(() => client.post(uri, headers: _getHeaders(), body: jsonEncode(body)), delai ?? delaiPost);
    return _objet(await _verifier404(ipProvider.activeBaseUrl, endpoint, () => _handleResponse(response, onSessionInvalid)));
  }

  static Map<String, dynamic> _objet(dynamic decoded) {
    if (decoded == null) return <String, dynamic>{};
    if (decoded is! Map<String, dynamic>) {
      throw const ApiLoadException(ApiLoadException.messageReponse, nature: NatureErreur.reponse);
    }
    return decoded;
  }

  // --- TÉLÉCHARGEMENT DE FICHIERS (Excel, PDF) ---

  static const delaiTelechargement = Duration(seconds: 90);

  /// Télécharge un fichier (Excel, PDF…) sans le décoder en JSON. Mêmes natures d'échec que [get] ; en plus,
  /// une réponse vide, une page HTML/JSON à la place du fichier (édition non générée) ou un fichier dont la
  /// signature ne correspond pas au type annoncé (PDF : « %PDF », Excel : « PK ») sont refusés
  /// ([NatureErreur.reponse]) : on ne partage jamais un faux fichier.
  ///
  /// [ambigu401] : certaines routes (exports RH) répondent 401 aussi bien pour une session expirée que pour un
  /// droit manquant ; l'échec est alors levé en [NatureErreur.refus] code 401 SANS déconnecter, et c'est à
  /// l'appelant de vérifier la session (voir PresencesApi).
  Future<FichierTelecharge> getBytes(
    BuildContext context,
    String endpoint, {
    Map<String, String>? queryParams,
    String nomParDefaut = 'export',
    bool ambigu401 = false,
    VoidCallback? onSessionInvalid,
  }) async {
    // Démonstration : aucun fichier n'est produit (les éditions viennent du serveur).
    if (ModeDemo.bloquee('EXPORT', endpoint)) throw ModeDemo.refuser();
    final ipProvider = Provider.of<IpConfigProvider>(context, listen: false);
    var uri = Uri.parse('${ipProvider.activeBaseUrl}$endpoint');
    if (queryParams != null) uri = uri.replace(queryParameters: queryParams);
    JournalApp.debug(JournalApp.requete('GET', uri));
    final headers = <String, String>{'Accept': '*/*'};
    if (_sessionCookie != null) headers['Cookie'] = _sessionCookie!;
    final response = await _envoyer(() => client.get(uri, headers: headers), delaiTelechargement);
    return lireFichier(response, nomParDefaut: nomParDefaut, ambigu401: ambigu401, onSessionInvalid: onSessionInvalid);
  }

  /// Contrôle d'une réponse de téléchargement (séparé pour les tests).
  FichierTelecharge lireFichier(http.Response response, {String nomParDefaut = 'export', bool ambigu401 = false, VoidCallback? onSessionInvalid}) {
    final code = response.statusCode;
    final type = (response.headers['content-type'] ?? '').toLowerCase();
    if (code == 401 && ambigu401) {
      throw const ApiLoadException('Le serveur a refusé le fichier (code 401).', nature: NatureErreur.refus, code: 401);
    }
    if (code < 200 || code >= 300) {
      // Mêmes règles et messages que les autres appels (401 session, 403 droit, 404, 5xx…) ; le contenu d'une
      // page d'erreur n'est jamais affiché.
      _handleResponse(http.Response(code == 401 ? 'Veuillez vous connecter' : '', code), onSessionInvalid);
    }
    final octets = response.bodyBytes;
    if (octets.isEmpty) {
      throw const ApiLoadException('Le serveur a renvoyé un fichier vide.', nature: NatureErreur.reponse);
    }
    if (type.contains('html') || type.contains('json') || type.startsWith('text/')) {
      final texte = utf8.decode(octets, allowMalformed: true);
      if (texte.contains('Veuillez vous connecter')) _sessionExpiree(onSessionInvalid);
      throw const ApiLoadException('Le serveur n\'a pas pu produire le fichier. Réessayez dans un instant ou réduisez la période.',
          nature: NatureErreur.reponse);
    }
    bool commencePar(String s) => octets.length >= s.length && String.fromCharCodes(octets.sublist(0, s.length)) == s;
    final estPdf = type.contains('pdf'), estExcel = type.contains('spreadsheet') || type.contains('excel');
    // Classeur : .xlsx (zip, « PK ») ou, depuis la 3.11.0 (sur-stocks du web), .xls (OLE : D0 CF 11 E0).
    final estOle = octets.length >= 4 && octets[0] == 0xD0 && octets[1] == 0xCF && octets[2] == 0x11 && octets[3] == 0xE0;
    if ((estPdf && !commencePar('%PDF')) || (estExcel && !commencePar('PK') && !estOle)) {
      throw const ApiLoadException('Fichier reçu illisible.', nature: NatureErreur.reponse);
    }
    return FichierTelecharge(octets, FichierTelecharge.nomDepuisEntete(response.headers['content-disposition'], nomParDefaut), type);
  }

  /// Envoie la requête ; les échecs réseau et les délais deviennent des [ApiLoadException].
  /// Connexion refusée par la machine du serveur (ECONNREFUSED : 111 Linux / Android, 61 iOS / macOS, 10061 Windows),
  /// directement ou enveloppée par le client HTTP (« Connection refused »). Rien de nominatif n'est lu.
  static bool connexionRefusee(Object e) {
    if (e is SocketException) {
      final c = e.osError?.errorCode;
      if (c == 111 || c == 61 || c == 10061) return true;
      return '${e.message} ${e.osError?.message ?? ''}'.toLowerCase().contains('refused');
    }
    if (e is http.ClientException) return e.message.toLowerCase().contains('connection refused');
    return false;
  }

  static Future<http.Response> _envoyer(Future<http.Response> Function() requete, Duration delai) async {
    try {
      return await requete().timeout(delai);
    } on TimeoutException {
      throw const ApiLoadException(ApiLoadException.messageDelai, nature: NatureErreur.delai);
    } on HandshakeException {
      throw const ApiLoadException(ApiLoadException.messageCertificat, nature: NatureErreur.reseau);
    } on http.RequestAbortedException {
      throw const ApiLoadException(ApiLoadException.messageAnnulee, nature: NatureErreur.refus);
    } on SocketException catch (e) {
      throw ApiLoadException(ApiLoadException.messageReseau, nature: NatureErreur.reseau, connexionRefusee: connexionRefusee(e));
    } on http.ClientException catch (e) {
      throw ApiLoadException(ApiLoadException.messageReseau, nature: NatureErreur.reseau, connexionRefusee: connexionRefusee(e));
    } on HttpException {
      throw const ApiLoadException(ApiLoadException.messageReseau, nature: NatureErreur.reseau);
    } on ArgumentError {
      // Adresse du serveur mal formée.
      throw const ApiLoadException(ApiLoadException.messageAdresse, nature: NatureErreur.reseau);
    }
  }

  /// Routes présentes sur TOUT serveur Prestige déployé (publiques ou de connexion) : un 404 y signifie que Prestige
  /// n'est pas déployé (démarrage ou redéploiement de Payara), jamais « élément introuvable ».
  /// 3.17.0 : routes récentes ESSAYÉES par l'application, avec un repli connu (ex. carte TVA de l'accueil, demande
  /// serveur 68 → api/v3/tvas). Leur 404 veut dire « serveur pas encore à jour » : aucune vérification /officine (le
  /// repli, s'il répond 404 à son tour, fait la vérification).
  /// 3.17.1 : /tableau-bord/version (routes annoncées) : lue en arrière-plan, son échec ne conclut rien.
  /// 3.21.0 : /messages-internes/profil (messagerie) : un 404 veut dire « serveur sans messagerie » (menu masqué).
  static const routesSondees = {'/tableau-bord/tva', '/tableau-bord/version', '/messages-internes/profil'};

  static const routesToujoursPresentes = {AppConstants.authEndpoint, AppConstants.officineEndpoint, '/licence/find'};

  /// 3.10.3 (pharmacien : distinguer « serveur injoignable » et « Prestige pas déployé ») : un 404 d'une autre route
  /// peut être une réponse MÉTIER (élément introuvable) ou une route absente d'un serveur plus ancien… ou Prestige
  /// pas déployé. Sur un tel 404 SEULEMENT (aucune requête de plus en fonctionnement normal), GET /officine lève le
  /// doute : 404 ou 502 / 503 / 504 → Prestige n'est pas déployé ([ApiLoadException.nonDeploye]) ; sinon le 404 d'origine.
  Future<dynamic> _verifier404(String base, String endpoint, dynamic Function() traiter) async {
    try {
      return traiter();
    } on ApiLoadException catch (e) {
      if (e.nature != NatureErreur.refus || e.code != 404) rethrow;
      final chemin = endpoint.split('?').first;
      if (routesToujoursPresentes.contains(chemin)) throw const ApiLoadException.nonDeploye(404);
      if (routesSondees.contains(chemin)) rethrow;
      if (await prestigeNonDeploye(base)) throw const ApiLoadException.nonDeploye(404);
      rethrow;
    }
  }

  /// GET /officine (route publique, toujours présente) : Prestige est-il absent du serveur ? Faux si /officine répond
  /// ou si la vérification elle-même échoue (rien n'est conclu).
  Future<bool> prestigeNonDeploye(String base) async {
    try {
      final r = await _envoyer(() => client.get(Uri.parse('$base${AppConstants.officineEndpoint}'), headers: _getHeaders()),
          const Duration(seconds: 10));
      return r.statusCode == 404 || ApiLoadException.codesIndisponible.contains(r.statusCode);
    } catch (_) {
      return false;
    }
  }

  dynamic _handleResponse(http.Response response, VoidCallback? onSessionInvalid) {
    final code = response.statusCode;
    if (code == 401 || (code != 200 && response.body.contains("Veuillez vous connecter"))) {
      _sessionExpiree(onSessionInvalid);
    }
    if (code == 403) {
      JournalApp.debug('Accès refusé HTTP 403');
      throw const ApiLoadException(ApiLoadException.messageDroit, nature: NatureErreur.droit, code: 403);
    }

    if (code >= 200 && code < 300) {
      if (response.body.trim().isEmpty) return null;
      final dynamic decodedBody;
      try {
        // Décodage UTF8 manuel pour éviter les problèmes d'accent
        decodedBody = jsonDecode(utf8.decode(response.bodyBytes));
      } catch (_) {
        JournalApp.debug('Réponse illisible (JSON incorrect)');
        throw const ApiLoadException(ApiLoadException.messageReponse, nature: NatureErreur.reponse);
      }
      // Certains services répondent 200 avec success:false « Veuillez vous connecter ».
      // 3.21.0 : la messagerie (MessagesInternesRessource) signale une session absente par 200 {success:false,
      // deconnecte:true} : même traitement qu'un 401.
      if (decodedBody is Map &&
          decodedBody['success'] == false &&
          (decodedBody['deconnecte'] == true ||
              decodedBody['message'] == 'Veuillez vous connecter' ||
              decodedBody['msg'] == 'Veuillez vous connecter')) {
        _sessionExpiree(onSessionInvalid);
      }
      return decodedBody;
    }
    // 3.18.1 : heure du serveur fausse → écriture refusée (423). Message du serveur tel quel ; le journal ne garde que
    // le code (jamais le message ni le corps).
    if (code == ApiLoadException.codeHorlogeBloquee) {
      JournalApp.debug('Écriture refusée HTTP 423 (heure du serveur fausse)');
      throw ApiLoadException.horloge(messageHorloge(response));
    }
    JournalApp.debug('Erreur serveur HTTP $code');
    // 502 / 503 / 504 : le serveur répond mais Prestige n'est pas disponible (démarrage, redéploiement).
    if (ApiLoadException.codesIndisponible.contains(code)) throw ApiLoadException.nonDeploye(code);
    if (code >= 500) {
      throw ApiLoadException('Erreur du serveur (code $code). Réessayez dans un instant.', nature: NatureErreur.serveur, code: code);
    }
    throw ApiLoadException('Le serveur a refusé la demande (code $code).', nature: NatureErreur.refus, code: code);
  }

  /// 3.18.1 — Message d'un refus 423 : `msg` (ou `message`) du corps JSON, tel quel ; sinon message par défaut.
  /// 3.18.2 (demande 73, serveur du 29/10) : `msgAppli` (message destiné aux applications ; `msg` parle du bouton
  /// « Mettre à jour », qui n'existe que sur le web) s'il est présent et non vide, sinon `msg` comme avant.
  static String messageHorloge(http.Response response) {
    try {
      final d = jsonDecode(utf8.decode(response.bodyBytes, allowMalformed: true));
      if (d is Map) {
        final appli = '${d['msgAppli'] ?? ''}'.trim();
        if (appli.isNotEmpty) return appli;
        final m = '${d['msg'] ?? d['message'] ?? ''}'.trim();
        if (m.isNotEmpty) return m;
      }
    } catch (_) {}
    return ApiLoadException.messageHorlogeParDefaut;
  }

  Never _sessionExpiree(VoidCallback? onSessionInvalid) {
    // D'abord le traitement global (déconnexion AVEC message), puis celui de l'appel.
    surSessionExpiree?.call();
    onSessionInvalid?.call();
    throw const ApiLoadException(ApiLoadException.messageSession, nature: NatureErreur.session, code: 401);
  }

  /// Liste `{data: [...]}` ou `[...]` : une liste vide n'est renvoyée que si le serveur a bien répondu ;
  /// tout échec lève [ApiLoadException] (≠ « aucun résultat »), précisé par [quoi].
  static List<T> _liste<T>(dynamic response, String quoi, T Function(Map<String, dynamic>) parse) {
    if (response == null) return <T>[];
    final dynamic data = response is Map ? (response['data'] ?? response['items']) : response;
    if (data == null) return <T>[];
    if (data is! List) throw ApiLoadException('Réponse inattendue du serveur pour les $quoi.', nature: NatureErreur.reponse);
    try {
      return [for (final e in data) parse(Map<String, dynamic>.from(e as Map))];
    } catch (_) {
      throw ApiLoadException('Données des $quoi illisibles.', nature: NatureErreur.reponse);
    }
  }

  /// Exécute [appel] ; un échec est requalifié avec [quoi] (« … ($quoi non chargés) »).
  static Future<T> _charger<T>(String quoi, Future<T> Function() appel) async {
    try {
      return await appel();
    } on ApiLoadException catch (e) {
      throw e.pour(quoi);
    }
  }

  // --- MÉTHODES MÉTIER SPÉCIFIQUES (ETAT DE STOCK) ---

  // Récupérer la liste des rayons (Emplacements). Échec : ApiLoadException (≠ liste vide).
  Future<List<CommonData>> getRayons(BuildContext context) => _charger('rayons', () async {
        final response = await get(context, '/common/rayons', queryParams: {'limit': '9999', 'page': '1', 'start': '0'});
        return _liste(response, 'rayons', CommonData.fromJson);
      });

  // Récupérer la liste des grossistes. Échec : ApiLoadException (≠ liste vide).
  Future<List<CommonData>> getGrossistes(BuildContext context) => _charger('grossistes', () async {
        final response = await get(context, '/common/grossiste', queryParams: {'limit': '9999', 'page': '1', 'start': '0'});
        return _liste(response is Map ? {'data': response['data']} : response, 'grossistes', CommonData.fromJson);
      });

  // Recherche avec filtres multiples (Stock, Rayon, Query)
  Future<Map<String, dynamic>> getEtatStockArticles(
      BuildContext context, {
        String query = '',
        String codeRayon = '',
        String codeGrossiste = '',
        String stock = '',
        String filtreStock = '',
        int page = 1,
        int limit = 15,
      }) => _charger('articles', () async {
        final response = await get(
          context,
          '/fichearticle/comparaison',
          queryParams: {
            'query': query,
            'codeRayon': codeRayon,
            'codeGrossiste': codeGrossiste,
            'seuil': '',
            'stock': stock,
            'filtreSeuil': '',
            'filtreStock': filtreStock,
            'codeFamile': '',
            'page': page.toString(),
            'start': ((page - 1) * limit).toString(),
            'limit': limit.toString(),
          },
        );
        if (response == null) return {'total': 0, 'data': <EtatStockArticleModel>[]};
        if (response is! Map) throw const ApiLoadException('Réponse inattendue du serveur pour les articles.', nature: NatureErreur.reponse);
        return {
          'total': response['total'] ?? 0,
          'data': _liste(response, 'articles', EtatStockArticleModel.fromJson),
        };
      });

  // --- GESTION PEREMPTION --- (échec : ApiLoadException ; réponse vide du serveur : null = aucun produit)
  Future<SuiviPeremptionResponse?> getSuiviPeremption(
      BuildContext context, {
        String query = '',
        String nbreMois = '',
        String codeRayon = '',
        String codeGrossiste = '',
        String dtStart = '',
        String dtEnd = '',
        int page = 1,
        int limit = 20,
      }) => _charger('produits périmés', () async {
        final response = await get(
          context,
          AppConstants.suiviPeremptionEndpoint,
          queryParams: {
            'query': query,
            'nbreMois': nbreMois,
            'codeRayon': codeRayon,
            'codeGrossiste': codeGrossiste,
            'dtStart': dtStart,
            'dtEnd': dtEnd,
            'page': page.toString(),
            'start': ((page - 1) * limit).toString(),
            'limit': limit.toString(),
          },
        );
        if (response == null) return null;
        if (response is! Map<String, dynamic>) {
          throw const ApiLoadException('Réponse inattendue du serveur pour les produits périmés.', nature: NatureErreur.reponse);
        }
        try {
          return SuiviPeremptionResponse.fromJson(response);
        } catch (_) {
          throw const ApiLoadException('Données des produits périmés illisibles.', nature: NatureErreur.reponse);
        }
      });

  // --- GESTION LICENCE ---

  /// Vérification de licence qui distingue la cause d'un échec (même principe que prestige_vente_app) :
  /// serveur injoignable / erreur du serveur ≠ licence absente (réponse vide du serveur) ≠ licence trouvée.
  Future<LicenceLookup> lookupLicence(BuildContext context) async {
    try {
      final response = await get(context, '/licence/find');
      if (response == null) return const LicenceLookup.noLicence();
      if (response is! Map<String, dynamic>) {
        return const LicenceLookup.failure(LicenceIssue.unexpectedResponse, 'Réponse inattendue du serveur.');
      }
      final licence = LicenceModel.fromJson(response);
      if (licence.id.isEmpty && licence.dateEnd.isEmpty) return const LicenceLookup.noLicence();
      return LicenceLookup.found(licence);
    } on ApiLoadException catch (e) {
      switch (e.nature) {
        case NatureErreur.reseau:
        case NatureErreur.delai:
          return LicenceLookup.failure(LicenceIssue.unreachable, e.message);
        case NatureErreur.refus:
          // 404 : l'application Prestige n'est pas déployée à cette adresse (nom ou port incorrect).
          return LicenceLookup.failure(e.code == 404 ? LicenceIssue.appNotFound : LicenceIssue.serverError, e.message);
        case NatureErreur.reponse:
          return LicenceLookup.failure(LicenceIssue.unexpectedResponse, e.message);
        case NatureErreur.serveur when e.prestigeNonDeploye:
          // Le serveur répond, Prestige n'est pas déployé (404 de Payara, 502 / 503 / 504) : cas 2 (3.10.3).
          return LicenceLookup.failure(LicenceIssue.appNotFound, e.message);
        case NatureErreur.serveur:
        case NatureErreur.session:
        case NatureErreur.droit:
          return LicenceLookup.failure(LicenceIssue.serverError, e.message);
      }
    }
  }

  // Vérifier la licence existante (ancienne méthode : null seulement si aucune licence ; échec : exception).
  Future<LicenceModel?> findLicence(BuildContext context) async {
    final r = await lookupLicence(context);
    if (r.isConnectionProblem) throw ApiLoadException(r.detail ?? ApiLoadException.messageReseau);
    return r.licence;
  }

  // Enregistrer une nouvelle licence
  // Note: L'URL demandée est /licence/save/{KEY}
  Future<bool> registerLicence(BuildContext context, String licenceKey) async {
    try {
      // GET (route serveur existante) : la clé fait partie de l'URL ; elle n'est jamais journalisée.
      final response = await get(
        context,
        '/licence/save/${Uri.encodeComponent(licenceKey)}',
      );

      // On suppose que l'API renvoie la licence ou un succès si ça marche
      return response != null;
    } on ApiLoadException catch (e) {
      JournalApp.debug('registerLicence : ${e.nature.name}');
      if (e.nature == NatureErreur.reseau || e.nature == NatureErreur.delai) throw e;
      throw const ApiLoadException("Clé de licence invalide ou erreur serveur.", nature: NatureErreur.refus);
    }
  }

  // 1. Récupérer les Bons de Livraison. Échec : ApiLoadException (≠ « aucun BL »).
  Future<Map<String, dynamic>> getBonLivraisons(
      BuildContext context, {
        String search = '',
        String grossisteId = '',
        String groupeId = '',
        String userId = '',
        String statut = '', // "checked" dans l'API (écran d'origine ; ignoré par le serveur actuel)
        // Filtre de statut LU par le serveur (EtatControlBonResource.list : TOUS, CONTROLE, NON_CONTROLE), envoyé
        // seulement s'il est choisi (nouvelle interface, 3.8.0) : sans lui, la requête reste celle d'origine.
        String statutControle = '',
        String dtStart = '',
        String dtEnd = '',
        int page = 1,
        int limit = 20,
      }) => _charger('bons de livraison', () async {
        // Construction des paramètres de tri (codés en dur comme dans votre exemple)
        final sortParam = jsonEncode([{"property":"fournisseurId","direction":"ASC"}]);

        final response = await get(
          context,
          '/etat-control-bon/list',
          queryParams: {
            'search': search,
            'grossisteId': grossisteId,
            'groupeId': groupeId,
            'userId': userId,
            'checked': statut, // TERMINE, NON_TRAITE, etc.
            if (statutControle.isNotEmpty) 'statutControle': statutControle,
            'dtStart': dtStart,
            'dtEnd': dtEnd,
            'page': page.toString(),
            'start': ((page - 1) * limit).toString(),
            'limit': limit.toString(),
            'group': sortParam,
            'sort': sortParam,
          },
        );
        if (response == null) return {'total': 0, 'data': <BonLivraisonModel>[]};
        if (response is! Map) throw const ApiLoadException('Réponse inattendue du serveur pour les bons de livraison.', nature: NatureErreur.reponse);
        return {
          'total': response['total'] ?? 0,
          'data': _liste(response, 'bons de livraison', BonLivraisonModel.fromJson),
        };
      });

  // 2. Récupérer les Groupes Grossistes. Échec : ApiLoadException (≠ liste vide).
  Future<List<CommonData>> getGroupeGrossistes(BuildContext context) => _charger('groupes de grossistes', () async {
        final response = await get(context, '/groupegrossiste', queryParams: {'limit': '9999'});
        return _liste(response is Map ? {'data': response['data']} : response, 'groupes de grossistes', CommonData.fromJson);
      });

  // 3. Récupérer les Utilisateurs. Échec : ApiLoadException (≠ liste vide).
  Future<List<CommonData>> getUsers(BuildContext context) => _charger('utilisateurs', () async {
        final response = await get(context, '/common/users', queryParams: {'limit': '9999'});
        // Mapping spécifique car l'API User renvoie "fullName" et "lgUSERID"
        return _liste(
          response is Map ? {'data': response['data']} : response,
          'utilisateurs',
          (e) => CommonData(id: e['lgUSERID']?.toString() ?? '', libelle: e['fullName']?.toString() ?? ''),
        );
      });

  // --- NOUVELLE MÉTHODE : TICKET Z / RECAP CAISSE ---
  Future<Map<String, dynamic>?> fetchTicketZ(BuildContext context, Map<String, dynamic> payload) async {
    try {
      // Utilisation du point de terminaison spécifié pour fetch-tickez
      final response = await post(context, '/caisse/fetch-tickez', payload);
      return response;
    } on ApiLoadException catch (e) {
      JournalApp.debug('fetchTicketZ : ${e.nature.name}');
      // Message précis (serveur injoignable, délai, session…) au lieu d'un message unique.
      throw e.pour('ticket Z');
    }
  }

}