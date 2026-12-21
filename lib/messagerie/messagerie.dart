// lib/messagerie/messagerie.dart
// 3.21.0 — état de la messagerie pendant la session (aucun stockage ici, sauf la file et les brouillons de
// messagerie_stockage.dart) :
//  - `GET profil` une fois après la connexion : 404 ou réponse qui n'est pas un profil → messagerie absente, le menu
//    « Messages » est masqué et rien d'autre n'est appelé ; `version >= 1` → serveur évolué (cahier § 6.2) ;
//  - interrogation au PREMIER PLAN toutes les 15 s, et tout de suite au retour au premier plan (VeilleMessagerie) :
//      · MODE COMPATIBLE (serveur actuel, `version` absente) : `GET conversations`, qui ne marque rien ; la somme
//        des `nonLus` donne la pastille, un `nonLus` qui augmente donne un bandeau. `a-signaler` n'est JAMAIS appelé :
//        sur le serveur actuel il marquerait les messages « signalés » et volerait les toasts du poste web ;
//      · SERVEUR ÉVOLUÉ (`version >= 1`) : `GET a-signaler?canal=mobile` (signalement propre au téléphone, extrait du
//        texte pour le bandeau), puis la file des messages « En attente d'envoi » repart toute seule (même clé
//        `X-Client-Ref`, le serveur ne crée jamais deux messages) ;
//  - bandeaux : 3 au plus, puis « + n nouveaux messages » ; durée `duree` du profil (0 = jusqu'à la fermeture) ; pas
//    de bandeau pour le fil ouvert à l'écran (il se relit et marque lus les messages affichés) ;
//  - déconnexion ([oublier]) : tout est oublié, la file et les brouillons sont effacés du téléphone.
// Le texte d'un message n'est jamais journalisé.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../providers/ip_config_provider.dart';
import '../services/api_service.dart';
import '../services/journal_app.dart';
import 'messagerie_api.dart';
import 'messagerie_modeles.dart';
import 'messagerie_stockage.dart';

/// Bandeau d'un nouveau message (dans l'application, au premier plan).
class AlerteMessage {
  final int id;

  /// Collègue (identifiant) : le bandeau touché ouvre son fil.
  final String avec;
  final String nom;

  /// Extrait du texte, si le serveur le donne (serveur évolué, ou `extrait` de `conversations`).
  final String? extrait;

  /// Nombre de nouveaux messages de ce collègue.
  final int nombre;
  const AlerteMessage({required this.id, required this.avec, required this.nom, this.extrait, this.nombre = 1});

  /// « Nouveau message », « 3 nouveaux messages » ou l'extrait.
  String get ligne => extrait ?? (nombre > 1 ? '$nombre nouveaux messages' : 'Nouveau message');
}

/// Issue d'un envoi.
enum IssueEnvoi { envoye, refuse, reseau }

class ResultatEnvoi {
  final IssueEnvoi issue;
  final EnvoiAccepte? accepte;
  final String? message;
  const ResultatEnvoi(this.issue, {this.accepte, this.message});
}

class Messagerie {
  Messagerie._();
  static final Messagerie instance = Messagerie._();

  /// Intervalle de l'interrogation au premier plan (cahier § 7.1).
  static Duration intervalle = const Duration(seconds: 15);

  /// Bandeaux affichés à la fois ; au-delà, « + n nouveaux messages ».
  static const bandeauxMax = 3;

  /// Motif d'un envoi parti sans réseau.
  static const motifReseau = 'Pas de réseau : message non envoyé.';

  /// Messagerie présente sur le serveur : null tant que `profil` n'a pas répondu, faux si absente (menu masqué).
  final ValueNotifier<bool?> disponible = ValueNotifier<bool?>(null);

  /// Nombre de messages reçus non lus (pastille).
  final ValueNotifier<int> nonLus = ValueNotifier<int>(0);

  /// Bandeaux en cours.
  final ValueNotifier<List<AlerteMessage>> alertes = ValueNotifier<List<AlerteMessage>>(const []);

  /// Dernier relevé des conversations (mode compatible : chaque interrogation ; serveur évolué : écran E1).
  final ValueNotifier<List<Conversation>?> conversations = ValueNotifier<List<Conversation>?>(null);

  /// Augmente quand une conversation a changé (nouveau message, envoi) ; [revisionAvec] dit laquelle.
  final ValueNotifier<int> revision = ValueNotifier<int>(0);
  final Map<String, int> revisionAvec = {};

  ProfilMessagerie? profil;

  /// Collègue dont le fil est ouvert à l'écran (pas de bandeau pour lui).
  String? filOuvert;

  /// Durée des bandeaux en secondes (0 = jusqu'à la fermeture).
  int get duree => _duree ?? profil?.duree ?? 45;
  int? _duree;

  bool get evolue => profil?.evolue ?? false;

  Map<String, Conversation>? _releve;
  int _session = 0;
  int _numeroAlerte = 0;
  bool _interrogation = false;
  bool _demarrage = false;

  /// Déconnexion : rien n'est connu, rien n'est gardé (la file et les brouillons sont effacés du téléphone).
  void oublier() => nouvelleSession(effacer: true);

  /// Connexion : le profil sera relu (le serveur a pu changer) ; la file et les brouillons restent sur le téléphone
  /// (liés au compte et au serveur : un autre compte les efface à l'ouverture) sauf avec [effacer].
  void nouvelleSession({bool effacer = false}) {
    _session++;
    profil = null;
    _duree = null;
    _releve = null;
    filOuvert = null;
    _interrogation = false;
    _demarrage = false;
    disponible.value = null;
    nonLus.value = 0;
    alertes.value = const [];
    conversations.value = null;
    revisionAvec.clear();
    revision.value++;
    if (effacer) unawaited(StockageMessagerie.instance.effacer());
  }

  /// Lit le profil (une fois par session) puis interroge. N'échoue jamais.
  Future<void> demarrer(BuildContext context) async {
    if (profil != null || _demarrage || disponible.value == false) return;
    _demarrage = true;
    final s = _session;
    final serveur = Provider.of<IpConfigProvider>(context, listen: false).racineServeur;
    try {
      final p = await MessagerieApi.profil(context);
      if (s != _session) return;
      if (p == null) {
        disponible.value = false;
        return;
      }
      await StockageMessagerie.instance.ouvrir(p.moi, serveur);
      if (s != _session) return;
      profil = p;
      disponible.value = true;
      if (context.mounted) await interroger(context);
    } on ApiLoadException catch (e) {
      // 404 : serveur sans messagerie. Réseau, délai : rien n'est conclu (nouvel essai au retour au premier plan).
      if (s == _session && e.code == 404 && e.nature == NatureErreur.refus) disponible.value = false;
      JournalApp.debug('Messagerie : profil non lu (${e.nature.name})');
    } catch (e) {
      JournalApp.debug('Messagerie : profil non lu (${e.runtimeType})');
    } finally {
      if (s == _session) _demarrage = false;
    }
  }

  /// Une interrogation (au premier plan). N'échoue jamais ; une session absente passe par le traitement habituel.
  Future<void> interroger(BuildContext context) async {
    if (profil == null) return demarrer(context);
    if (_interrogation) return;
    _interrogation = true;
    final s = _session;
    try {
      if (evolue) {
        final r = await MessagerieApi.aSignalerMobile(context);
        if (s != _session) return;
        if (r.duree != null && r.duree! >= 0 && r.duree! <= 600) _duree = r.duree;
        nonLus.value = r.nonLus;
        for (final m in r.messages) {
          _changement(m.de);
          if (m.de != filOuvert) _alerter(m.de, m.deNom, extrait: m.extrait, ajout: 1);
        }
        if (context.mounted) await envoyerFile(context);
      } else {
        final liste = await MessagerieApi.conversations(context);
        if (s != _session) return;
        appliquerConversations(liste);
      }
    } on RefusMessagerie {
      JournalApp.debug('Messagerie : interrogation refusée par le serveur');
    } on ApiLoadException catch (e) {
      JournalApp.debug('Messagerie : interrogation impossible (${e.nature.name})');
    } finally {
      if (s == _session) _interrogation = false;
    }
  }

  /// Relevé des conversations (mode compatible, ou écran E1) : pastille, changements, bandeaux des nouveaux messages.
  /// Le premier relevé de la session ne fait aucun bandeau (les non-lus déjà là sont comptés par la pastille).
  void appliquerConversations(List<Conversation> liste) {
    final avant = _releve;
    final maintenant = {for (final c in liste) c.avec: c};
    var total = 0;
    // Du plus ancien au plus récent : le bandeau le plus récent finit en tête.
    for (final c in liste.reversed) {
      total += c.nonLus;
      final p = avant?[c.avec];
      if (avant == null) continue;
      if (p == null || p.dernier != c.dernier || p.total != c.total || p.nonLus != c.nonLus) _changement(c.avec, notifier: false);
      final ajout = c.nonLus - (p?.nonLus ?? 0);
      if (ajout > 0 && c.avec != filOuvert) _alerter(c.avec, c.nom, extrait: c.extrait, ajout: ajout);
    }
    _releve = maintenant;
    nonLus.value = total;
    conversations.value = liste;
    revision.value++;
  }

  void _changement(String avec, {bool notifier = true}) {
    revisionAvec[avec] = (revisionAvec[avec] ?? 0) + 1;
    if (notifier) revision.value++;
  }

  void _alerter(String avec, String nom, {String? extrait, required int ajout}) {
    final liste = [...alertes.value];
    final i = liste.indexWhere((a) => a.avec == avec);
    final nombre = (i >= 0 ? liste[i].nombre : 0) + ajout;
    final nouvelle = AlerteMessage(id: ++_numeroAlerte, avec: avec, nom: nom.trim().isEmpty ? 'Collègue' : nom.trim(), extrait: extrait, nombre: nombre);
    if (i >= 0) liste.removeAt(i);
    liste.insert(0, nouvelle);
    alertes.value = liste;
  }

  void retirerAlerte(int id) => alertes.value = [for (final a in alertes.value) if (a.id != id) a];

  /// Le fil de [avec] s'ouvre : ses bandeaux disparaissent.
  void retirerAlertesDe(String avec) {
    if (alertes.value.any((a) => a.avec == avec)) alertes.value = [for (final a in alertes.value) if (a.avec != avec) a];
  }

  void viderAlertes() => alertes.value = const [];

  /// Nombre de non-lus donné par le serveur (réponse de `lus`).
  void noterNonLus(int? n, {String? avec}) {
    if (n == null || n < 0) return;
    nonLus.value = n;
    // Le relevé suivant ne doit pas prendre les messages lus pour de nouveaux messages.
    final r = _releve;
    final c = avec == null ? null : r?[avec];
    if (r != null && c != null) {
      r[avec!] = Conversation(avec: c.avec, nom: c.nom, dernier: c.dernier, total: c.total, nonLus: 0, extrait: c.extrait);
      final liste = conversations.value;
      if (liste != null) {
        conversations.value = [for (final x in liste) x.avec == avec ? r[avec]! : x];
      }
    }
  }

  /// Envoie [e] (même clé `X-Client-Ref` à chaque essai). Succès : retiré de la file. Refus du serveur : « Non
  /// envoyé » avec son message. Réseau : « Non envoyé » (mode compatible, renvoi à la main) ou « En attente d'envoi »
  /// (serveur évolué, renvoi automatique).
  Future<ResultatEnvoi> envoyer(BuildContext context, EnvoiLocal e) async {
    final s = _session;
    final stock = StockageMessagerie.instance;
    await stock.modifier(e, EtatEnvoi.envoi);
    if (!context.mounted) {
      await stock.modifier(e, evolue ? EtatEnvoi.attente : EtatEnvoi.nonEnvoye, motif: motifReseau);
      return const ResultatEnvoi(IssueEnvoi.reseau);
    }
    try {
      final r = await MessagerieApi.envoyer(context, destinataire: e.cle, texte: e.texte, cle: e.ref, evolue: evolue);
      if (s != _session) return ResultatEnvoi(IssueEnvoi.envoye, accepte: r);
      await stock.retirer(e.ref);
      if (e.cle.startsWith('u:')) _changement(e.cle.substring(2));
      return ResultatEnvoi(IssueEnvoi.envoye, accepte: r);
    } on RefusMessagerie catch (r) {
      if (s == _session) await stock.modifier(e, EtatEnvoi.nonEnvoye, motif: r.message);
      return ResultatEnvoi(IssueEnvoi.refuse, message: r.message);
    } on ApiLoadException catch (x) {
      // Session absente : déconnexion par le traitement habituel (la file est alors effacée).
      if (s == _session && x.nature != NatureErreur.session) {
        final motif = x.nature == NatureErreur.reseau || x.nature == NatureErreur.delai ? motifReseau : x.message;
        await stock.modifier(e, evolue ? EtatEnvoi.attente : EtatEnvoi.nonEnvoye, motif: motif);
      }
      return ResultatEnvoi(IssueEnvoi.reseau, message: x.message);
    }
  }

  bool _fileEnCours = false;

  /// SERVEUR ÉVOLUÉ SEULEMENT : les messages « En attente d'envoi » repartent, dans l'ordre de saisie ; arrêt au
  /// premier échec réseau. Jamais en mode compatible (le serveur actuel ne connaît pas `X-Client-Ref` : un renvoi
  /// automatique après une réponse perdue créerait un doublon).
  Future<void> envoyerFile(BuildContext context) async {
    if (!evolue || _fileEnCours) return;
    _fileEnCours = true;
    try {
      for (final e in StockageMessagerie.instance.file.where((e) => e.etat == EtatEnvoi.attente).toList()) {
        if (!context.mounted) return;
        final r = await envoyer(context, e);
        if (r.issue == IssueEnvoi.reseau) return;
      }
    } finally {
      _fileEnCours = false;
    }
  }
}
