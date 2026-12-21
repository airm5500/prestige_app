// 3.21.0 — messagerie FICTIVE du faux serveur Prestige (données fictives uniquement), fidèle au code du serveur
// (branche integration/recette-2026-10-29, relu le 21/12/2026) :
//  - MessagesInternesRessource.java : routes, session absente = 200 {success:false, deconnecte:true, message:
//    "Veuillez vous connecter"} (pas 401), droit manquant = 200 {success:false, interdit:true, message}, corps
//    illisible = « Demande illisible. », `lus` refuse plus de 500 ids, `fil` sans `avec` = « Choisissez un collègue. » ;
//  - MessageInterneService.java : destinataires (50 groupes « Groupe <nom> » + 100 collègues actifs, sans soi ni
//    « 00 »), utilisateurs (300), conversations (agrégat envoyés + reçus, nonLus des reçus, du plus récent, 500),
//    fil (500 derniers, du plus ancien au plus récent, `sens` relatif à « de »), envoi (refus du texte, clé, groupe
//    supprimé, membres actifs sans l'expéditeur, une ligne par destinataire), lus (ids affichés seulement, `signale_le`
//    rempli s'il était vide), lu, a-signaler (marque `signale_le` : vole le toast du poste), dates « yyyy-MM-dd
//    HH:mm:ss » ;
//  - MessagesInternes.java : texte (\r\n → \n, bords retirés, points de code, 1000), clé `u:`/`g:`, peutVoir.
// Avec [version] >= 1 : SERVEUR ÉVOLUÉ du cahier (§ 6.2) : `version` dans le profil, `X-Appareil` → 401 sans session,
// `a-signaler?canal=mobile` (signalement mobile distinct du poste), `fil?limite=&avant=`, anti-doublon `X-Client-Ref`.
import 'dart:convert';

import 'faux_serveur_prestige.dart';

class FauxUtilisateur {
  final String id;
  final String nom;
  final String login;
  bool actif;
  FauxUtilisateur(this.id, this.nom, {String? login, this.actif = true}) : login = login ?? id.toLowerCase();
}

class FauxMessage {
  final String id;
  final String expediteur;
  final String? groupeId;
  final String? groupeNom;
  final String texte;
  final DateTime creeLe;
  FauxMessage(this.id, this.expediteur, this.groupeId, this.groupeNom, this.texte, this.creeLe);
}

class FauxDest {
  final String message;
  final String dest;
  DateTime? signale;
  DateTime? signaleMobile;
  DateTime? lu;
  FauxDest(this.message, this.dest);
}

class FauxGroupe {
  final String id;
  String nom;
  final String creePar;
  final List<String> membres;
  FauxGroupe(this.id, this.nom, this.creePar, this.membres);
}

class FauxMessagerie {
  final FauxServeurPrestige serveur;

  /// Utilisateur de la session (le serveur ne lit jamais l'expéditeur dans le corps).
  String moi = 'USR-TEST-0001';
  bool voitTout = true;
  int duree = 45;

  /// 0 : serveur actuel (mode compatible) ; 1 : serveur évolué du cahier.
  int version = 0;

  final utilisateurs = <String, FauxUtilisateur>{};
  final groupes = <String, FauxGroupe>{};
  final messages = <FauxMessage>[];
  final dests = <FauxDest>[];

  /// Anti-doublon (serveur évolué) : clé → réponse.
  final clesClient = <String, Map<String, Object?>>{};

  /// Horloge du serveur (dates des messages).
  DateTime Function() horloge = DateTime.now;
  int _numero = 0;
  int _seconde = 0;

  FauxMessagerie(this.serveur) {
    for (final u in [
      FauxUtilisateur('USR-TEST-0001', 'Pharmacien Fictif', login: 'pharmacien.test'),
      FauxUtilisateur('U-AWA', 'Awa Fictive'),
      FauxUtilisateur('U-KOFFI', 'Koffi Fictif'),
      FauxUtilisateur('U-INES', 'Inès Fictive'),
      FauxUtilisateur('U-PARTI', 'Ancien Fictif', actif: false),
      FauxUtilisateur('00', 'Système'),
    ]) {
      utilisateurs[u.id] = u;
    }
    groupes['G-CAISSE'] = FauxGroupe('G-CAISSE', 'Caisse', 'U-AWA', ['U-AWA', 'USR-TEST-0001', 'U-KOFFI', 'U-PARTI']);
    installer();
  }

  static const prefixe = '/messages-internes';

  void installer() {
    serveur.routesPubliques.add('$prefixe/');
    for (final r in ['profil', 'destinataires', 'utilisateurs', 'conversations', 'fil', 'envoyer', 'lus', 'a-signaler', 'groupes']) {
      serveur.route('$prefixe/$r', (q) => _session(q) ?? _router(r, q));
    }
  }

  /// Chemin « /messages-internes/<id>/lu » (route paramétrée) : ajouté pour un identifiant connu.
  void installerLu(String id) => serveur.route('$prefixe/$id/lu', (q) => _session(q) ?? _json(_lu(id)), methode: 'POST');

  ReponseFausse? _session(RequeteRecue q) {
    if (serveur.sessionValide(q)) return null;
    if (version >= 1 && q.entetes.containsKey('x-appareil')) return ReponseFausse.texte('Veuillez vous connecter', statut: 401);
    return ReponseFausse.json({'success': false, 'deconnecte': true, 'message': 'Veuillez vous connecter'});
  }

  ReponseFausse _json(Map<String, Object?> m) => ReponseFausse.json(m);

  ReponseFausse _router(String r, RequeteRecue q) => switch (r) {
        'profil' => _json({
            'success': true,
            'moi': moi,
            'nom': nomDe(moi),
            'voitTout': voitTout,
            'tachesDroit': false,
            'duree': duree,
            if (version >= 1) 'version': version,
          }),
        'destinataires' => _json(_destinataires(q.parametres['query'])),
        'utilisateurs' => _json(_utilisateurs(q.parametres['query'])),
        'conversations' => _json(_conversations(q.parametres['de'])),
        'fil' => _json(_fil(q)),
        'envoyer' => _json(_envoyer(q)),
        'lus' => _json(_lus(q)),
        'a-signaler' => _json(_aSignaler(q)),
        _ => _json({'success': true, 'data': <Object>[], 'total': 0}),
      };

  // ---------------------------------------------------------------- règles (MessagesInternes.java)

  static String? texte(String? brut) {
    if (brut == null) return null;
    final t = brut.replaceAll('\r\n', '\n').trim();
    return t.isEmpty ? null : t;
  }

  static String? refusTexte(String? brut) {
    final t = texte(brut);
    if (t == null) return 'Le message est vide : rien n\'est envoyé.';
    if (t.runes.length > 1000) return 'Le message dépasse 1000 caractères : rien n\'est envoyé.';
    return null;
  }

  static List<String>? clef(String? brut) {
    if (brut == null || brut.length < 3 || brut[1] != ':') return null;
    final t = brut[0];
    final id = brut.substring(2).trim();
    if ((t != 'u' && t != 'g') || id.isEmpty || id.length > 40) return null;
    return [t, id];
  }

  bool peutVoir(String? de) => de == null || de.isEmpty || de == moi || voitTout;

  static Map<String, Object?> echec(String m) => {'success': false, 'message': m};

  static String date(DateTime? d) {
    if (d == null) return '';
    String n(int v) => v.toString().padLeft(2, '0');
    return '${d.year}-${n(d.month)}-${n(d.day)} ${n(d.hour)}:${n(d.minute)}:${n(d.second)}';
  }

  String nomDe(String id) => utilisateurs[id]?.nom ?? '';

  bool _like(String? valeur, String? recherche) => (valeur ?? '').toLowerCase().contains((recherche ?? '').trim().toLowerCase());

  // ---------------------------------------------------------------- scénario

  /// Un message ARRIVE (écrit sur le web par [de], par exemple). Renvoie son identifiant.
  String recevoir(String de, String texteBrut, {String? groupe, DateTime? le}) {
    final r = envoyerComme(de, groupe != null ? 'g:$groupe' : 'u:$moi', texteBrut, le: le);
    return r['id'] as String;
  }

  /// Envoi au nom de [expediteur] (MessageInterneService.envoyer).
  Map<String, Object?> envoyerComme(String expediteur, String? cle, String? brut, {DateTime? le}) {
    final refus = refusTexte(brut);
    if (refus != null) return echec(refus);
    final c = clef(cle);
    if (c == null) return echec('Choisissez un destinataire dans la liste.');
    final actifs = <String>{};
    final membres = <String>[];
    String? groupeId;
    String? groupeNom;
    if (c[0] == 'g') {
      final g = groupes[c[1]];
      if (g == null) return echec('Ce groupe n\'existe plus.');
      groupeId = g.id;
      groupeNom = g.nom;
      for (final m in [...g.membres]..sort()) {
        final u = utilisateurs[m];
        if (u == null) continue;
        membres.add(m);
        if (u.actif) actifs.add(m);
      }
    } else {
      membres.add(c[1]);
      final u = utilisateurs[c[1]];
      if (u != null && u.actif && c[1] != '00') actifs.add(c[1]);
    }
    final dest = <String>[];
    for (final m in membres) {
      if (m != expediteur && actifs.contains(m) && !dest.contains(m)) dest.add(m);
    }
    if (dest.isEmpty) {
      return echec(groupeId != null
          ? 'Ce groupe n\'a aucun autre membre actif : rien n\'est envoyé.'
          : 'Ce destinataire n\'est pas un collègue actif : rien n\'est envoyé.');
    }
    final id = 'M-${(++_numero).toString().padLeft(5, '0')}';
    // Horloge : une seconde de plus à chaque message (ordre stable, comme la date à la milliseconde du serveur).
    final quand = le ?? horloge().add(Duration(seconds: _seconde++));
    messages.add(FauxMessage(id, expediteur, groupeId, groupeNom, texte(brut)!, quand));
    for (final d in dest) {
      dests.add(FauxDest(id, d));
    }
    return {'success': true, 'id': id, 'destinataires': dest.length, 'groupe': groupeNom ?? ''};
  }

  int nonLus(String u) => dests.where((d) => d.dest == u && d.lu == null).length;

  FauxMessage message(String id) => messages.firstWhere((m) => m.id == id);

  // ---------------------------------------------------------------- routes (MessageInterneService.java)

  Map<String, Object?> _destinataires(String? q) {
    final data = <Map<String, Object?>>[];
    final gs = groupes.values.where((g) => _like(g.nom, q)).toList()..sort((a, b) => a.nom.compareTo(b.nom));
    for (final g in gs.take(50)) {
      data.add({
        'cle': 'g:${g.id}',
        'nom': 'Groupe ${g.nom}',
        'type': 'groupe',
        'membres': g.membres.where((m) => utilisateurs[m]?.actif ?? false).length,
      });
    }
    final us = utilisateurs.values.where((u) => u.actif && u.id != moi && u.id != '00' && (_like(u.nom, q) || _like(u.login, q))).toList()
      ..sort((a, b) => a.nom.compareTo(b.nom));
    for (final u in us.take(100)) {
      data.add({'cle': 'u:${u.id}', 'nom': u.nom, 'type': 'collegue'});
    }
    return {'success': true, 'data': data, 'total': data.length};
  }

  Map<String, Object?> _utilisateurs(String? q) {
    final us = utilisateurs.values.where((u) => u.actif && u.id != '00' && (_like(u.nom, q) || _like(u.login, q))).toList()
      ..sort((a, b) => a.nom.compareTo(b.nom));
    final data = [for (final u in us.take(300)) {'id': u.id, 'nom': u.nom}];
    return {'success': true, 'data': data, 'total': data.length};
  }

  static const _interdit = 'Seuls le pharmacien et l\'administrateur voient les échanges des autres.';

  Map<String, Object?> _conversations(String? deParam) {
    if (!peutVoir(deParam)) return {'success': false, 'interdit': true, 'message': _interdit};
    final de = deParam == null || deParam.isEmpty ? moi : deParam;
    final par = <String, ({DateTime dernier, int total, int nonLus})>{};
    void ajouter(String autre, DateTime le, int nonLu) {
      final p = par[autre];
      par[autre] = (
        dernier: p == null || le.isAfter(p.dernier) ? le : p.dernier,
        total: (p?.total ?? 0) + 1,
        nonLus: (p?.nonLus ?? 0) + nonLu,
      );
    }

    for (final d in dests) {
      final m = message(d.message);
      if (m.expediteur == de) ajouter(d.dest, m.creeLe, 0);
      if (d.dest == de) ajouter(m.expediteur, m.creeLe, d.lu == null ? 1 : 0);
    }
    final liste = par.entries.toList()..sort((a, b) => b.value.dernier.compareTo(a.value.dernier));
    final data = [
      for (final e in liste.take(500))
        {'avec': e.key, 'nom': nomDe(e.key), 'dernier': date(e.value.dernier), 'total': e.value.total, 'nonLus': e.value.nonLus}
    ];
    return {'success': true, 'data': data, 'total': data.length};
  }

  Map<String, Object?> _fil(RequeteRecue q) {
    final deParam = q.parametres['de'];
    final avec = q.parametres['avec'];
    if (!peutVoir(deParam)) return {'success': false, 'interdit': true, 'message': _interdit};
    if (avec == null || avec.isEmpty) return echec('Choisissez un collègue.');
    final de = deParam == null || deParam.isEmpty ? moi : deParam;
    final lignes = <(FauxMessage, FauxDest)>[];
    for (final d in dests) {
      final m = message(d.message);
      if ((m.expediteur == de && d.dest == avec) || (m.expediteur == avec && d.dest == de)) lignes.add((m, d));
    }
    int ordre((FauxMessage, FauxDest) a, (FauxMessage, FauxDest) b) {
      final c = a.$1.creeLe.compareTo(b.$1.creeLe);
      return c != 0 ? c : a.$1.id.compareTo(b.$1.id);
    }

    lignes.sort(ordre);
    var choisies = lignes;
    if (version >= 1 && q.parametres.containsKey('limite')) {
      final limite = (int.tryParse(q.parametres['limite']!) ?? 50).clamp(1, 200);
      final avant = q.parametres['avant'];
      if (avant != null && avant.isNotEmpty) {
        final i = choisies.indexWhere((x) => x.$1.id == avant);
        choisies = i < 0 ? choisies : choisies.sublist(0, i);
      }
      choisies = choisies.length > limite ? choisies.sublist(choisies.length - limite) : choisies;
    } else {
      choisies = choisies.length > 500 ? choisies.sublist(choisies.length - 500) : choisies;
    }
    final data = [
      for (final (m, d) in choisies)
        {
          'id': m.id,
          'expediteur': m.expediteur,
          'destinataire': d.dest,
          'de': nomDe(m.expediteur),
          'a': nomDe(d.dest),
          'groupe': m.groupeNom ?? '',
          'texte': m.texte,
          'creeLe': date(m.creeLe),
          'luLe': date(d.lu),
          'lu': d.lu != null,
          'sens': m.expediteur == de ? 'envoye' : 'recu',
        }
    ];
    return {'success': true, 'data': data, 'total': data.length, 'nomAvec': nomDe(avec), 'nomDe': nomDe(de)};
  }

  Map<String, Object?> _envoyer(RequeteRecue q) {
    Object? corps;
    try {
      corps = q.corps.trim().isEmpty ? <String, Object?>{} : jsonDecode(q.corps);
    } catch (_) {
      return echec('Demande illisible.');
    }
    if (corps is! Map) return echec('Demande illisible.');
    final cle = q.entetes['x-client-ref'];
    if (version >= 1 && cle != null && clesClient.containsKey(cle)) return clesClient[cle]!;
    final r = envoyerComme(moi, corps['destinataire'] as String?, corps['texte'] as String?);
    // Un refus ne garde pas la clé (cahier § 6.2).
    if (version >= 1 && cle != null && r['success'] == true) clesClient[cle] = r;
    return r;
  }

  Map<String, Object?> _lus(RequeteRecue q) {
    Object? corps;
    try {
      corps = q.corps.trim().isEmpty ? <String, Object?>{} : jsonDecode(q.corps);
    } catch (_) {
      corps = null;
    }
    if (corps is! Map || '${corps['avec'] ?? ''}'.isEmpty) return echec('Demande illisible.');
    List<String>? ids;
    final a = corps['ids'];
    if (a is List) {
      if (a.length > 500) return echec('Demande illisible.');
      ids = [for (final i in a) if ('$i'.isNotEmpty) '$i'];
    }
    final avec = '${corps['avec']}';
    if (ids != null && ids.isEmpty) return {'success': true, 'marques': 0, 'nonLus': nonLus(moi)};
    var n = 0;
    final maintenant = horloge();
    for (final d in dests) {
      final m = message(d.message);
      if (d.dest == moi && m.expediteur == avec && d.lu == null && (ids == null || ids.contains(m.id))) {
        d.lu = maintenant;
        d.signale ??= maintenant;
        n++;
      }
    }
    return {'success': true, 'marques': n, 'nonLus': nonLus(moi)};
  }

  Map<String, Object?> _lu(String id) {
    var n = 0;
    FauxDest? ligne;
    for (final d in dests) {
      if (d.message == id && d.dest == moi) {
        ligne = d;
        if (d.lu == null) {
          d.lu = horloge();
          d.signale ??= d.lu;
          n++;
        }
      }
    }
    if (ligne == null) return echec('Message introuvable.');
    return {'success': true, 'marques': n, 'avec': message(id).expediteur, 'nonLus': nonLus(moi)};
  }

  Map<String, Object?> _aSignaler(RequeteRecue q) {
    final mobile = version >= 1 && q.parametres['canal'] == 'mobile';
    final data = <Map<String, Object?>>[];
    final lignes = dests.where((d) => d.dest == moi && d.lu == null && (mobile ? d.signaleMobile == null : d.signale == null)).toList()
      ..sort((a, b) => message(a.message).creeLe.compareTo(message(b.message).creeLe));
    for (final d in lignes.take(20)) {
      if (mobile) {
        d.signaleMobile = horloge();
      } else {
        d.signale = horloge();
      }
      final m = message(d.message);
      final t = m.texte;
      data.add({
        'id': m.id,
        'de': m.expediteur,
        'deNom': nomDe(m.expediteur),
        'groupe': m.groupeNom ?? '',
        'texte': t.runes.length <= 200 ? t : '${String.fromCharCodes(t.runes.take(199))}…',
        'creeLe': date(m.creeLe),
      });
    }
    return {'success': true, 'duree': duree, 'messages': data, 'taches': <Object>[], 'tachesDroit': false, 'nonLus': nonLus(moi)};
  }

  /// Requêtes de la messagerie reçues (dans l'ordre).
  Iterable<RequeteRecue> recues([String? route]) =>
      serveur.requetes.where((r) => r.chemin.startsWith('$prefixe/') && (route == null || r.chemin == '$prefixe/$route'));

  /// Écritures reçues (POST : envoyer, lus, lu, groupes).
  Iterable<RequeteRecue> get ecritures => recues().where((r) => r.methode != 'GET');
}
