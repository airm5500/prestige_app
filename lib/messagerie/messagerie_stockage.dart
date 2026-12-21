// lib/messagerie/messagerie_stockage.dart
// 3.21.0 — ce que la messagerie garde sur le téléphone, et RIEN d'autre : la file des messages non envoyés et les
// brouillons. Les conversations et les fils sont toujours relus au serveur.
//  - stockage CHIFFRÉ (flutter_secure_storage : Keystore Android / trousseau iOS, déjà utilisé pour le cookie de
//    session ; coffre en mémoire pendant la démonstration) ;
//  - lié au compte (`moi` du profil) ET au serveur (adresse active) : ouvert pour un autre compte ou un autre serveur,
//    tout est effacé avant usage (un message saisi pour une officine n'est jamais envoyé à une autre) ;
//  - effacé à la déconnexion (AuthProvider.forceLogout) ;
//  - un message ou un brouillon de plus de 30 jours est effacé (cahier, question 10).
// Le texte n'est jamais journalisé : un échec du coffre ne note que son type.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../services/journal_app.dart';
import '../services/stockage_securise.dart';

/// État d'un message saisi sur le téléphone et pas encore accepté par le serveur (cahier, écran E4).
enum EtatEnvoi {
  /// Envoi en cours.
  envoi,

  /// Serveur évolué : repartira tout seul (même clé `X-Client-Ref`).
  attente,

  /// Pas parti (réseau, refus) : « Renvoyer », « Modifier », « Supprimer » à la main.
  nonEnvoye,
}

class EnvoiLocal {
  /// Clé anti-doublon `X-Client-Ref`, fixée à la saisie (gardée pour un renvoi).
  final String ref;

  /// Destinataire : `u:<id>` ou `g:<id>`.
  final String cle;
  final String texte;
  final DateTime saisiLe;
  EtatEnvoi etat;

  /// Motif montré sous le message (réseau, message du serveur).
  String? motif;

  EnvoiLocal({required this.ref, required this.cle, required this.texte, required this.saisiLe, this.etat = EtatEnvoi.envoi, this.motif});

  Map<String, Object?> versJson() =>
      {'ref': ref, 'cle': cle, 'texte': texte, 'saisiLe': saisiLe.millisecondsSinceEpoch, 'etat': etat.name, 'motif': motif};

  static EnvoiLocal? lire(Object? m) {
    if (m is! Map) return null;
    final ref = '${m['ref'] ?? ''}', cle = '${m['cle'] ?? ''}', texte = '${m['texte'] ?? ''}';
    final le = m['saisiLe'];
    if (ref.isEmpty || cle.isEmpty || texte.isEmpty || le is! int) return null;
    return EnvoiLocal(
      ref: ref,
      cle: cle,
      texte: texte,
      saisiLe: DateTime.fromMillisecondsSinceEpoch(le),
      etat: EtatEnvoi.values.where((e) => e.name == m['etat']).firstOrNull ?? EtatEnvoi.nonEnvoye,
      motif: m['motif'] is String ? m['motif'] as String : null,
    );
  }
}

class StockageMessagerie {
  StockageMessagerie({CoffreIdentifiants? coffre}) : coffre = coffre ?? const CoffreIdentifiantsSecurise();

  /// Instance de l'application (remplaçable dans les tests).
  static StockageMessagerie instance = StockageMessagerie();

  /// Clé unique dans le coffre.
  static const cle = 'messagerie_locale_v1';

  /// Durée de conservation sur le téléphone (cahier, question 10).
  static const conservation = Duration(days: 30);

  /// Horloge (tests).
  static DateTime Function() maintenant = DateTime.now;

  final CoffreIdentifiants coffre;

  String? _compte;
  String? _serveur;
  final List<EnvoiLocal> _file = [];
  final Map<String, ({String texte, DateTime le})> _brouillons = {};
  Future<void> _ecriture = Future<void>.value();

  /// Prévenu à chaque changement de la file (écrans des fils).
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  bool get ouvert => _compte != null;

  /// Messages non envoyés, dans l'ordre de saisie.
  List<EnvoiLocal> get file => List.unmodifiable(_file);

  /// Messages non envoyés vers [destinataire] (`u:<id>` / `g:<id>`).
  List<EnvoiLocal> pour(String destinataire) => [for (final e in _file) if (e.cle == destinataire) e];

  String brouillon(String destinataire) => _brouillons[destinataire]?.texte ?? '';

  /// Ouvre le stockage pour [compte] sur [serveur] : relit le coffre ; autre compte ou autre serveur → tout est
  /// effacé ; plus de 30 jours → effacé ; un envoi interrompu (application fermée pendant l'envoi) devient « Non
  /// envoyé » (jamais renvoyé tout seul en mode compatible).
  Future<void> ouvrir(String compte, String serveur) async {
    if (_compte == compte && _serveur == serveur) return;
    _file.clear();
    _brouillons.clear();
    _compte = compte;
    _serveur = serveur;
    Map? lu;
    try {
      final brut = await coffre.lire(cle).timeout(SecretMemorise.delai);
      if (brut != null && brut.isNotEmpty) {
        final d = jsonDecode(brut);
        if (d is Map) lu = d;
      }
    } catch (e) {
      JournalApp.debug('Messagerie : lecture du stockage impossible (${e.runtimeType})');
    }
    if (lu != null && lu['compte'] == compte && lu['serveur'] == serveur) {
      final limite = maintenant().subtract(conservation);
      for (final m in (lu['file'] is List ? lu['file'] as List : const [])) {
        final e = EnvoiLocal.lire(m);
        if (e == null || e.saisiLe.isBefore(limite)) continue;
        if (e.etat == EtatEnvoi.envoi) e.etat = EtatEnvoi.nonEnvoye;
        _file.add(e);
      }
      final b = lu['brouillons'];
      if (b is Map) {
        for (final x in b.entries) {
          final v = x.value;
          if (v is Map && v['t'] is String && v['le'] is int) {
            final le = DateTime.fromMillisecondsSinceEpoch(v['le'] as int);
            if (!le.isBefore(limite) && (v['t'] as String).isNotEmpty) _brouillons['${x.key}'] = (texte: v['t'] as String, le: le);
          }
        }
      }
    }
    // Autre compte, autre serveur, éléments périmés ou illisibles : le coffre est réécrit avec ce qui reste.
    await _enregistrer();
    revision.value++;
  }

  /// Au lancement de l'application (personne n'est connecté) : ce qui a plus de 30 jours est effacé du téléphone,
  /// même si personne ne se reconnecte. N'échoue jamais.
  Future<void> purger() async {
    if (ouvert) return;
    try {
      final brut = await coffre.lire(cle).timeout(SecretMemorise.delai);
      if (brut == null || brut.isEmpty) return;
      final d = jsonDecode(brut);
      if (d is! Map) return coffre.effacer(cle).timeout(SecretMemorise.delai);
      final limite = maintenant().subtract(conservation);
      final file = [
        for (final m in (d['file'] is List ? d['file'] as List : const []))
          if (EnvoiLocal.lire(m) case final e? when !e.saisiLe.isBefore(limite)) e.versJson()
      ];
      final b = d['brouillons'];
      final brouillons = {
        if (b is Map)
          for (final x in b.entries)
            if (x.value is Map && (x.value as Map)['le'] is int &&
                !DateTime.fromMillisecondsSinceEpoch((x.value as Map)['le'] as int).isBefore(limite))
              '${x.key}': x.value
      };
      if (file.isEmpty && brouillons.isEmpty) {
        await coffre.effacer(cle).timeout(SecretMemorise.delai);
      } else {
        await coffre.ecrire(cle, jsonEncode({...d, 'file': file, 'brouillons': brouillons})).timeout(SecretMemorise.delai);
      }
    } catch (e) {
      JournalApp.debug('Messagerie : purge du stockage impossible (${e.runtimeType})');
    }
  }

  Future<void> ajouter(EnvoiLocal e) async {
    _file.removeWhere((x) => x.ref == e.ref);
    _file.add(e);
    revision.value++;
    await _enregistrer();
  }

  Future<void> modifier(EnvoiLocal e, EtatEnvoi etat, {String? motif}) async {
    e.etat = etat;
    e.motif = motif;
    revision.value++;
    await _enregistrer();
  }

  Future<void> retirer(String ref) async {
    _file.removeWhere((x) => x.ref == ref);
    revision.value++;
    await _enregistrer();
  }

  Future<void> ecrireBrouillon(String destinataire, String texte) async {
    if (texte.trim().isEmpty) {
      if (_brouillons.remove(destinataire) == null) return;
    } else {
      _brouillons[destinataire] = (texte: texte, le: maintenant());
    }
    await _enregistrer();
  }

  /// Déconnexion, changement de compte : tout est oublié (mémoire et coffre). Une écriture de la session précédente
  /// pas encore commencée est abandonnée ; l'effacement n'attend pas les écritures précédentes.
  Future<void> effacer() async {
    _generation++;
    _compte = null;
    _serveur = null;
    _file.clear();
    _brouillons.clear();
    revision.value++;
    _ecriture = () async {
      try {
        await coffre.effacer(cle).timeout(SecretMemorise.delai);
      } catch (e) {
        JournalApp.debug('Messagerie : effacement du stockage impossible (${e.runtimeType})');
      }
    }();
    await _ecriture;
  }

  int _generation = 0;

  Future<void> _enregistrer() {
    if (_compte == null) return Future<void>.value();
    final contenu = jsonEncode({
      'v': 1,
      'compte': _compte,
      'serveur': _serveur,
      'file': [for (final e in _file) e.versJson()],
      'brouillons': {for (final b in _brouillons.entries) b.key: {'t': b.value.texte, 'le': b.value.le.millisecondsSinceEpoch}},
    });
    final vide = _file.isEmpty && _brouillons.isEmpty;
    final avant = _ecriture;
    final generation = _generation;
    // Écritures en série : la dernière gagne toujours ; jamais après un effacement (déconnexion).
    _ecriture = () async {
      await avant;
      if (generation != _generation) return;
      try {
        if (vide) {
          await coffre.effacer(cle).timeout(SecretMemorise.delai);
        } else {
          await coffre.ecrire(cle, contenu).timeout(SecretMemorise.delai);
        }
      } catch (e) {
        JournalApp.debug('Messagerie : enregistrement impossible (${e.runtimeType})');
      }
    }();
    return _ecriture;
  }

  /// Tests : attend la fin des écritures en cours.
  @visibleForTesting
  Future<void> attendre() => _ecriture;
}
