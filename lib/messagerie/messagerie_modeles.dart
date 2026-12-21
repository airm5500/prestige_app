// lib/messagerie/messagerie_modeles.dart
// 3.21.0 — messagerie entre collègues (docs/serveur/CAHIER_MESSAGERIE_MOBILE_2026-12-21.md) : lecture tolérante des
// réponses de l'API REST `v1/messages-internes` du serveur (MessagesInternesRessource.java, MessageInterneService.java,
// MessagesInternes.java, branche integration/recette-2026-10-29) et règles du texte, recopiées des règles du serveur
// pour prévenir AVANT l'envoi (le serveur reste seul juge) :
//  - texte enregistré = « \r\n » remplacés par « \n », bords retirés ; vide refusé ;
//  - longueur comptée en POINTS DE CODE (un emoji = 1), 1000 au plus ;
//  - mêmes messages de refus que le serveur.
// Dates : « yyyy-MM-dd HH:mm:ss », heure du serveur, sans fuseau (affichées telles quelles : heure du serveur).
// Le texte d'un message n'est JAMAIS journalisé : aucune méthode d'ici ne l'écrit ailleurs que dans sa valeur de retour.

/// Règles du texte d'un message (MessagesInternes.texte / refusTexte du serveur).
class TexteMessage {
  TexteMessage._();

  /// Longueur maximale (colonne texte du serveur), en points de code.
  static const longueurMax = 1000;

  static const refusVide = 'Le message est vide : rien n\'est envoyé.';
  static const refusLong = 'Le message dépasse $longueurMax caractères : rien n\'est envoyé.';

  /// Texte tel que le serveur l'enregistre : fins de ligne « \r\n » → « \n », bords retirés.
  static String normaliser(String brut) => brut.replaceAll('\r\n', '\n').trim();

  /// Nombre de caractères comptés par le serveur (points de code du texte normalisé).
  static int longueur(String brut) => normaliser(brut).runes.length;

  /// Refus (même message que le serveur) ou null si le texte convient.
  static String? refus(String brut) {
    final n = longueur(brut);
    if (n == 0) return refusVide;
    if (n > longueurMax) return refusLong;
    return null;
  }
}

String _txt(Object? v) => v == null ? '' : '$v';

int _int(Object? v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is bool) return v ? 1 : 0;
  return int.tryParse('${v ?? ''}') ?? 0;
}

bool _bool(Object? v) => v == true || v == 1 || '$v'.toLowerCase() == 'true';

/// Date du serveur « yyyy-MM-dd HH:mm:ss » (heure du serveur, lue telle quelle) ; null si vide ou illisible.
DateTime? dateServeur(Object? v) {
  final t = _txt(v).trim();
  if (t.isEmpty) return null;
  return DateTime.tryParse(t.replaceFirst(' ', 'T'));
}

/// GET profil : `moi`, `nom`, `voitTout`, `tachesDroit`, `duree` ; `version` (cahier § 6.2) absent des serveurs
/// actuels = 0 (mode compatible).
class ProfilMessagerie {
  final String moi;
  final String nom;
  final bool voitTout;
  final int duree;
  final int version;
  const ProfilMessagerie({required this.moi, required this.nom, required this.voitTout, required this.duree, this.version = 0});

  /// null si la réponse n'est pas un profil de messagerie (serveur sans la route, liste vide d'un autre service…).
  static ProfilMessagerie? lire(Object? r) {
    if (r is! Map || r['success'] != true) return null;
    final moi = _txt(r['moi']).trim();
    if (moi.isEmpty) return null;
    final d = _int(r['duree']);
    return ProfilMessagerie(
      moi: moi,
      nom: _txt(r['nom']),
      voitTout: _bool(r['voitTout']),
      // Bornes du serveur (MessagesInternes.duree) : 0 à 600 s, 45 par défaut.
      duree: r['duree'] == null || d < 0 || d > 600 ? 45 : d,
      version: _int(r['version']),
    );
  }

  /// Le serveur annonce les évolutions du cahier (§ 6.2, `version >= 1`).
  bool get evolue => version >= 1;
}

/// GET conversations : `avec`, `nom`, `dernier`, `total`, `nonLus` ; `extrait` (cahier, question 7) s'il est donné.
class Conversation {
  final String avec;
  final String nom;
  final String dernier;
  final int total;
  final int nonLus;
  final String? extrait;
  const Conversation({required this.avec, required this.nom, required this.dernier, required this.total, required this.nonLus, this.extrait});

  factory Conversation.lire(Map m) {
    final e = _txt(m['extrait']);
    return Conversation(
      avec: _txt(m['avec']),
      nom: _txt(m['nom']).trim().isEmpty ? 'Collègue' : _txt(m['nom']).trim(),
      dernier: _txt(m['dernier']),
      total: _int(m['total']),
      nonLus: _int(m['nonLus']).clamp(0, 1 << 30),
      extrait: e.isEmpty ? null : e,
    );
  }

  DateTime? get date => dateServeur(dernier);
}

/// Un message d'un fil (GET fil) : `id`, `expediteur`, `destinataire`, `de`, `a`, `groupe`, `texte`, `creeLe`,
/// `luLe`, `lu`, `sens` (`envoye` / `recu`, relatif à l'utilisateur « de » du fil).
class MessageFil {
  final String id;
  final String expediteur;
  final String destinataire;
  final String nomExpediteur;
  final String nomDestinataire;
  final String groupe;
  final String texte;
  final String creeLe;
  final String luLe;
  final bool lu;
  final bool envoye;
  const MessageFil({
    required this.id,
    required this.expediteur,
    required this.destinataire,
    required this.nomExpediteur,
    required this.nomDestinataire,
    required this.groupe,
    required this.texte,
    required this.creeLe,
    required this.luLe,
    required this.lu,
    required this.envoye,
  });

  factory MessageFil.lire(Map m) => MessageFil(
        id: _txt(m['id']),
        expediteur: _txt(m['expediteur']),
        destinataire: _txt(m['destinataire']),
        nomExpediteur: _txt(m['de']),
        nomDestinataire: _txt(m['a']),
        groupe: _txt(m['groupe']),
        texte: _txt(m['texte']),
        creeLe: _txt(m['creeLe']),
        luLe: _txt(m['luLe']),
        lu: _bool(m['lu']),
        envoye: _txt(m['sens']) == 'envoye',
      );

  DateTime? get date => dateServeur(creeLe);

  /// Venu d'un envoi à un groupe (nom du groupe à l'envoi).
  bool get deGroupe => groupe.trim().isNotEmpty;

  /// « Lu » montré sous un message envoyé : seulement pour un message à UNE personne (cahier, question 8).
  bool get luAffiche => envoye && lu && !deGroupe;
}

/// Fil lu : messages (du plus ancien au plus récent) et noms des deux personnes.
class FilMessages {
  final List<MessageFil> messages;
  final String nomAvec;
  final String nomDe;
  const FilMessages(this.messages, {this.nomAvec = '', this.nomDe = ''});
}

/// GET destinataires : `cle` (`u:<id>` ou `g:<id>`), `nom`, `type` (`collegue` / `groupe`), `membres`.
class Destinataire {
  final String cle;
  final String nom;
  final bool groupe;
  final int membres;
  const Destinataire({required this.cle, required this.nom, required this.groupe, this.membres = 0});

  factory Destinataire.lire(Map m) {
    final cle = _txt(m['cle']);
    return Destinataire(
      cle: cle,
      nom: _txt(m['nom']).trim().isEmpty ? cle : _txt(m['nom']).trim(),
      groupe: _txt(m['type']) == 'groupe' || cle.startsWith('g:'),
      membres: _int(m['membres']),
    );
  }

  /// Identifiant après « u: » / « g: ».
  String get id => cle.length > 2 ? cle.substring(2) : '';
}

/// GET utilisateurs : `id`, `nom`.
class UtilisateurMessagerie {
  final String id;
  final String nom;
  const UtilisateurMessagerie(this.id, this.nom);
  factory UtilisateurMessagerie.lire(Map m) => UtilisateurMessagerie(_txt(m['id']), _txt(m['nom']).trim().isEmpty ? _txt(m['id']) : _txt(m['nom']).trim());
}

/// Réponse de POST envoyer : `id`, `destinataires` (nombre), `groupe`.
class EnvoiAccepte {
  final String id;
  final int destinataires;
  final String groupe;
  const EnvoiAccepte(this.id, this.destinataires, this.groupe);
  factory EnvoiAccepte.lire(Map m) => EnvoiAccepte(_txt(m['id']), _int(m['destinataires']), _txt(m['groupe']));
}

/// Message signalé par GET a-signaler (serveur `version >= 1`, `canal=mobile`) : `id`, `de`, `deNom`, `groupe`,
/// `texte` (extrait de 200 caractères), `creeLe`.
class MessageSignale {
  final String id;
  final String de;
  final String deNom;
  final String extrait;
  const MessageSignale(this.id, this.de, this.deNom, this.extrait);
  factory MessageSignale.lire(Map m) => MessageSignale(_txt(m['id']), _txt(m['de']), _txt(m['deNom']), _txt(m['texte']));
}

/// Refus du serveur (200 `{success:false, message}`) ; [interdit] : droit manquant (`interdit:true`, « Échanges de »
/// sans `voitTout`) — jamais une déconnexion.
class RefusMessagerie implements Exception {
  final String message;
  final bool interdit;
  const RefusMessagerie(this.message, {this.interdit = false});

  @override
  String toString() => 'RefusMessagerie(interdit: $interdit)'; // jamais le texte d'un message
}

/// « 10:12 » (heure du serveur) ; vide si la date est illisible.
String heureMessage(DateTime? d) =>
    d == null ? '' : '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// Libellé court d'une date de conversation : l'heure si c'est aujourd'hui, « Hier », sinon « jj/mm ».
String dateCourte(DateTime? d, DateTime maintenant) {
  if (d == null) return '';
  final jour = DateTime(d.year, d.month, d.day);
  final auj = DateTime(maintenant.year, maintenant.month, maintenant.day);
  final ecart = auj.difference(jour).inDays;
  if (ecart == 0) return heureMessage(d);
  if (ecart == 1) return 'Hier';
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}${d.year == maintenant.year ? '' : '/${d.year}'}';
}

/// Séparateur de jour d'un fil : « Aujourd'hui », « Hier », sinon « lundi 14 décembre 2026 ».
String jourFil(DateTime d, DateTime maintenant) {
  const jours = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
  const mois = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];
  final jour = DateTime(d.year, d.month, d.day);
  final auj = DateTime(maintenant.year, maintenant.month, maintenant.day);
  final ecart = auj.difference(jour).inDays;
  if (ecart == 0) return 'Aujourd\'hui';
  if (ecart == 1) return 'Hier';
  return '${jours[d.weekday - 1]} ${d.day} ${mois[d.month - 1]} ${d.year}';
}
