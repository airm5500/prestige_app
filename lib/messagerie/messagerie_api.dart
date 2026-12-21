// lib/messagerie/messagerie_api.dart
// 3.21.0 — appels de l'API REST `v1/messages-internes` (MessagesInternesRessource.java), par ApiService (session
// habituelle : cookie JSESSIONID). L'expéditeur n'est JAMAIS envoyé : le serveur prend l'utilisateur de la session.
//
// Formes des réponses vérifiées dans le code du serveur (branche integration/recette-2026-10-29) :
//  - session absente : 200 {success:false, deconnecte:true, message} → traité comme un 401 par ApiService (retour à
//    l'écran de connexion, comme toute session expirée) ;
//  - droit manquant (`de=` sans voitTout) : 200 {success:false, interdit:true, message} → [RefusMessagerie] interdit,
//    message affiché, aucune déconnexion ;
//  - refus métier : 200 {success:false, message} → [RefusMessagerie], message affiché tel quel ;
//  - 404 de `profil` : serveur sans messagerie (le menu est masqué).
//
// Serveur « évolué » (profil.version >= 1, cahier § 6.2) : en-tête `X-Appareil` (une session absente répond alors
// 401), `a-signaler?canal=mobile` (signalement propre au téléphone, sans voler les toasts du poste) et pagination du
// fil (`limite`, `avant`). Sur le serveur actuel (mode compatible), rien de cela n'est envoyé ni appelé, sauf
// `X-Client-Ref` sur l'envoi (sans effet sur le serveur actuel, anti-doublon dès qu'il le connaîtra).
import 'dart:math';

import 'package:flutter/widgets.dart';

import '../services/api_service.dart';
import 'messagerie_modeles.dart';

class MessagerieApi {
  MessagerieApi._();

  static const racine = '/messages-internes';

  /// Taille d'une page du fil sur un serveur évolué (cahier § 6.2 : 50 par défaut, 200 au plus).
  static const pageFil = 50;

  /// Messages marqués lus en une fois (le serveur refuse plus de 500 identifiants).
  static const maxLus = 500;

  /// Identifiant de l'appareil pour l'en-tête `X-Appareil` (serveur évolué seulement) : tiré au hasard à chaque
  /// lancement, gardé EN MÉMOIRE (rien n'est enregistré sur le téléphone).
  static final String appareil = 'prestige-pharmacien-${nouvelleCle().substring(0, 8)}';

  /// En-têtes des appels sur un serveur évolué ([evolue]) ; aucun en mode compatible.
  static Map<String, String>? entetes(bool evolue) => evolue ? {'X-Appareil': appareil} : null;

  /// Clé anti-doublon `X-Client-Ref` (UUID v4 tiré par un générateur sûr), fixée à la SAISIE du message.
  static String nouvelleCle() {
    final r = Random.secure();
    final o = List<int>.generate(16, (_) => r.nextInt(256));
    o[6] = (o[6] & 0x0f) | 0x40;
    o[8] = (o[8] & 0x3f) | 0x80;
    final h = o.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  /// Refus du serveur (success:false) levé en [RefusMessagerie] ; sinon la réponse (objet).
  static Map verifier(Object? r) {
    if (r is! Map) throw const ApiLoadException(ApiLoadException.messageReponse, nature: NatureErreur.reponse);
    if (r['success'] == false) {
      final m = '${r['message'] ?? r['msg'] ?? ''}'.trim();
      throw RefusMessagerie(m.isEmpty ? 'Opération refusée par le serveur.' : m, interdit: r['interdit'] == true);
    }
    return r;
  }

  static List<Map> _data(Map r) => [for (final e in (r['data'] is List ? r['data'] as List : const [])) if (e is Map) e];

  static Map<String, String>? _params(Map<String, String?> p) {
    final m = {for (final e in p.entries) if ((e.value ?? '').isNotEmpty) e.key: e.value!};
    return m.isEmpty ? null : m;
  }

  /// GET profil. null : le serveur répond, mais pas avec un profil de messagerie (pas de messagerie).
  /// 404 : levé (route absente).
  static Future<ProfilMessagerie?> profil(BuildContext context) async =>
      ProfilMessagerie.lire(await ApiService().get(context, '$racine/profil'));

  /// GET conversations[?de=] (500 au plus, du plus récent au plus ancien).
  static Future<List<Conversation>> conversations(BuildContext context, {String? de, bool evolue = false}) async {
    final r = verifier(await ApiService().get(context, '$racine/conversations', queryParams: _params({'de': de}), entetes: entetes(evolue)));
    return [for (final m in _data(r)) Conversation.lire(m)];
  }

  /// GET fil?avec=[&de=] : 500 derniers (mode compatible) ; serveur évolué : [limite] derniers, [avant] = plus
  /// anciens que ce message.
  static Future<FilMessages> fil(BuildContext context, String avec, {String? de, bool evolue = false, String? avant}) async {
    final r = verifier(await ApiService().get(context, '$racine/fil',
        queryParams: _params({
          'avec': avec,
          'de': de,
          if (evolue) 'limite': '$pageFil',
          if (evolue) 'avant': avant,
        }),
        entetes: entetes(evolue)));
    return FilMessages([for (final m in _data(r)) MessageFil.lire(m)], nomAvec: '${r['nomAvec'] ?? ''}', nomDe: '${r['nomDe'] ?? ''}');
  }

  /// GET destinataires?query= (50 groupes et 100 collègues au plus).
  static Future<List<Destinataire>> destinataires(BuildContext context, String recherche, {bool evolue = false}) async {
    final r = verifier(await ApiService().get(context, '$racine/destinataires', queryParams: {'query': recherche}, entetes: entetes(evolue)));
    return [for (final m in _data(r)) Destinataire.lire(m)];
  }

  /// GET utilisateurs?query= (300 au plus) : « Échanges de… ».
  static Future<List<UtilisateurMessagerie>> utilisateurs(BuildContext context, String recherche, {bool evolue = false}) async {
    final r = verifier(await ApiService().get(context, '$racine/utilisateurs', queryParams: {'query': recherche}, entetes: entetes(evolue)));
    return [for (final m in _data(r)) UtilisateurMessagerie.lire(m)];
  }

  /// POST envoyer {destinataire, texte} avec `X-Client-Ref` = [cle] (même clé pour un renvoi). L'expéditeur n'est
  /// pas envoyé (utilisateur de la session).
  static Future<EnvoiAccepte> envoyer(BuildContext context, {required String destinataire, required String texte, required String cle, bool evolue = false}) async {
    final r = verifier(await ApiService().post(context, '$racine/envoyer', {'destinataire': destinataire, 'texte': texte},
        entetes: {'X-Client-Ref': cle, ...?entetes(evolue)}));
    return EnvoiAccepte.lire(r);
  }

  /// POST lus {avec, ids} : seulement les messages reçus AFFICHÉS ([ids], 500 au plus). Renvoie `nonLus`.
  static Future<int?> lus(BuildContext context, String avec, List<String> ids, {bool evolue = false}) async {
    if (ids.isEmpty) return null;
    final r = verifier(await ApiService().post(context, '$racine/lus', {'avec': avec, 'ids': ids.take(maxLus).toList()}, entetes: entetes(evolue)));
    return r['nonLus'] is num ? (r['nonLus'] as num).toInt() : null;
  }

  /// GET a-signaler?canal=mobile — SERVEUR ÉVOLUÉ SEULEMENT (sur le serveur actuel, cet appel prendrait les toasts du
  /// poste web : il n'est jamais fait en mode compatible).
  static Future<({int nonLus, List<MessageSignale> messages, int? duree})> aSignalerMobile(BuildContext context) async {
    final r = verifier(await ApiService().get(context, '$racine/a-signaler', queryParams: {'canal': 'mobile'}, entetes: entetes(true)));
    final msgs = [for (final m in (r['messages'] is List ? r['messages'] as List : const [])) if (m is Map) MessageSignale.lire(m)];
    return (nonLus: r['nonLus'] is num ? (r['nonLus'] as num).toInt() : 0, messages: msgs, duree: r['duree'] is num ? (r['duree'] as num).toInt() : null);
  }
}
