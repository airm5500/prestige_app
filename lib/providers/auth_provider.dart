// lib/providers/auth_provider.dart

import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../demo/mode_demo.dart';
import '../messagerie/messagerie.dart';
import '../messagerie/messagerie_stockage.dart';
import '../models/user_model.dart';
import '../models/officine_model.dart';
import '../nouvelle_interface/vague1/profil_acces.dart';
import '../services/api_service.dart';
import '../services/journal_app.dart';
import '../services/stockage_securise.dart';
import '../utils/constants.dart';
import '../utils/date_formatter.dart';

class AuthProvider with ChangeNotifier {
  final ApiService _apiService = ApiService();

  AppUser? _user;
  Officine? _officine;
  bool _isLoggedIn = false;
  bool _isLoading = true;
  String? _errorMessage;

  final StreamController<String> _eventController = StreamController<String>.broadcast();
  Stream<String> get events => _eventController.stream;

  AppUser? get user => _user;
  Officine? get officine => _officine;
  bool get isLoggedIn => _isLoggedIn;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  /// Message affiché quand le serveur signale une session expirée (HTTP 401).
  static const messageSessionExpiree = 'Votre session a expiré. Reconnectez-vous pour continuer.';

  AuthProvider() {
    // Toute session expirée détectée par ApiService ramène à l'écran de connexion, avec un message.
    ApiService.surSessionExpiree = () => forceLogout(motif: messageSessionExpiree);
    _prepareApp();
  }

  @override
  void dispose() {
    _eventController.close();
    super.dispose();
  }

  Future<void> _prepareApp() async {
    final startTime = DateTime.now();
    // Migrations silencieuses vers le stockage sécurisé (cookie de session et mot de passe mémorisé).
    await _apiService.loadSessionCookie();
    await IdentifiantsSecurises.instance.migrer();
    // 3.21.0 : messages non envoyés et brouillons de plus de 30 jours effacés du téléphone.
    await StockageMessagerie.instance.purger();
    await _loadUserData();
    const minDuration = Duration(milliseconds: 2500);
    final elapsedTime = DateTime.now().difference(startTime);
    if (elapsedTime < minDuration) {
      await Future.delayed(minDuration - elapsedTime);
    }
    _isLoading = false;
    notifyListeners();
  }

  Future<void> checkSessionTimeout(int timeoutInMinutes) async {
    // MODIFICATION: Si le délai est 0 ou moins, on désactive la vérification.
    if (timeoutInMinutes <= 0) return;

    if (!_isLoggedIn) return;

    final prefs = await SharedPreferences.getInstance();
    final lastPausedTimestamp = prefs.getInt(AppConstants.lastPausedTimeKey);
    if (lastPausedTimestamp == null) return;

    final lastPausedTime = DateTime.fromMillisecondsSinceEpoch(lastPausedTimestamp);
    final now = DateTime.now();
    final inactiveDuration = now.difference(lastPausedTime);

    if (inactiveDuration.inMinutes >= timeoutInMinutes) {
      final userName = _user?.fullName ?? 'Utilisateur';
      final formattedDuration = DateFormatter.formatDuration(inactiveDuration);

      final message = "Veuillez vous reconnecter Dr $userName, vous avez fait $formattedDuration sans venir me consulter 😢";
      _eventController.add(message);

      forceLogout();
    }
  }

  Future<String?> login(BuildContext context, String username, String password, bool rememberMe) async {
    // [isLoading] reste réservé au démarrage : s'il passait à true ici, AuthWrapper remplacerait l'écran de
    // connexion par l'écran de démarrage, et l'écran de connexion reconstruit perdrait le message d'erreur
    // (« Identifiants incorrects », serveur injoignable…) et la saisie. L'écran de connexion affiche son propre
    // indicateur pendant la connexion.
    _errorMessage = null;
    notifyListeners();
    try {
      final response = await _apiService.post(context, AppConstants.authEndpoint, {
        "login": username,
        "password": password,
      });
      if (response['success'] == true) {
        // 3.21.0 : nouvelle session de la messagerie (profil relu à l'accueil).
        Messagerie.instance.nouvelleSession();
        _user = AppUser.fromJson(response);
        ProfilAcces.utilisateur.value = _user;
        _isLoggedIn = true;

        await fetchAndStoreOfficineInfo(context);

        await _saveUserData(_user!);
        await _saveCredentials(username, password, rememberMe);
        _isLoading = false;
        notifyListeners();
        return null;
      } else {
        throw Exception(response['message'] ?? "Identifiants incorrects.");
      }
    } catch (e) {
      _isLoading = false;
      // 3.10.3 (pharmacien) : deux cas distincts, jamais un code brut.
      //  1. serveur injoignable (Wi-Fi, PC serveur éteint, Payara arrêté = connexion refusée, délai dépassé) ;
      //  2. le serveur répond mais Prestige n'est pas déployé (404 de Payara, 502 / 503 / 504).
      // Mot de passe faux (200 success:false), 500, réponse illisible, certificat refusé : message d'origine.
      _errorMessage = switch (e) {
        ApiLoadException(serveurIndisponible: true) => ApiLoadException.messageServeurIndisponible,
        ApiLoadException(nature: NatureErreur.delai) => ApiLoadException.messageReseau,
        _ => e.toString().replaceFirst("Exception: ", ""),
      };
      notifyListeners();
      return _errorMessage;
    }
  }

  Future<void> fetchAndStoreOfficineInfo(BuildContext context) async {
    try {
      final data = await _apiService.get(context, AppConstants.officineEndpoint);
      if (data is List && data.isNotEmpty) {
        _officine = Officine.fromJson(data[0]);
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('officine_name', _officine!.nomComplet);
        notifyListeners();
      }
    } catch (e) {
      JournalApp.debug('Officine non chargée : ${e.runtimeType}');
    }
  }

  // --- Mode démonstration (lib/demo/mode_demo.dart) : tout en mémoire, rien d'enregistré ---

  bool _demo = false;

  /// Ouvre la session de démonstration (aucune requête, aucun identifiant, aucune écriture sur le téléphone).
  void entrerDemo(Map<String, Object?> utilisateur, Map<String, Object?> officine) {
    _demo = true;
    _user = AppUser.fromJson(utilisateur);
    _officine = Officine.fromJson(officine);
    ProfilAcces.utilisateur.value = _user;
    _errorMessage = null;
    _isLoggedIn = true;
    _isLoading = false;
    notifyListeners();
  }

  /// Ferme la session de démonstration : retour à l'écran de connexion, données réelles intactes.
  void quitterDemo() {
    if (!_demo) return;
    _demo = false;
    _user = null;
    _officine = null;
    ProfilAcces.utilisateur.value = null;
    _isLoggedIn = false;
    _isLoading = false;
    notifyListeners();
  }

  /// Déconnexion locale. [motif] : message affiché (session expirée), aucun pour une déconnexion voulue.
  void forceLogout({String? motif}) {
    if (!_isLoggedIn) return;
    if (_demo) {
      // Déconnexion pendant la démonstration (bouton, inactivité) : on quitte la démonstration.
      ModeDemo.quitter();
      return;
    }
    JournalApp.debug('Déconnexion forcée (session invalide)');
    // 3.21.0 : messagerie oubliée ; file d'envoi et brouillons effacés du téléphone.
    Messagerie.instance.oublier();
    _user = null;
    ProfilAcces.utilisateur.value = null;
    _isLoggedIn = false;
    _apiService.clearSessionCookie();
    _clearUserData();
    notifyListeners();
    if (motif != null && !_eventController.isClosed) _eventController.add(motif);
  }

  Future<void> logout(BuildContext context) async {
    if (_demo) return ModeDemo.quitter();
    try {
      await _apiService.post(context, AppConstants.logoutEndpoint, {});
    } catch (e) {
      JournalApp.debug('Déconnexion serveur impossible (${e.runtimeType}) : déconnexion locale');
    }
    forceLogout();
  }

  Future<void> _saveUserData(AppUser user) async {
    final prefs = await SharedPreferences.getInstance();
    final userData = {
      'str_USER_ID': user.userId, 'str_FIRST_NAME': user.firstName, 'str_LAST_NAME': user.lastName,
      'str_LOGIN': user.login, 'OFFICINE': user.officineName, 'str_PIC': user.profilePicUrl, 'xtypeuser': user.typeUser,
      if (user.roleCode.isNotEmpty) 'role': {'code': user.roleCode, 'libelle': user.roleLibelle},
    };
    await prefs.setString(AppConstants.userDataKey, jsonEncode(userData));
  }

  Future<void> _loadUserData() async {
    final prefs = await SharedPreferences.getInstance();
    // Démonstration ouverte pendant le démarrage : l'utilisateur fictif reste en place.
    if (_demo) return;
    final userDataString = prefs.getString(AppConstants.userDataKey);
    if (userDataString != null) {
      _user = AppUser.fromJson(jsonDecode(userDataString));
    }
    ProfilAcces.utilisateur.value = _user;
  }

  Future<String?> getLastKnownOfficineName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('officine_name');
  }

  Future<void> _clearUserData() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(AppConstants.userDataKey);
  }

  Future<void> _saveCredentials(String username, String password, bool rememberMe) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(AppConstants.rememberMeKey, rememberMe);
    if (rememberMe) {
      await prefs.setString(AppConstants.savedUsernameKey, username);
      // Mot de passe : stockage sécurisé, plus jamais en clair dans les préférences.
      await IdentifiantsSecurises.instance.ecrire(password);
    } else {
      await prefs.remove(AppConstants.savedUsernameKey);
      await IdentifiantsSecurises.instance.effacer();
    }
  }
}