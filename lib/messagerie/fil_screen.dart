// lib/messagerie/fil_screen.dart
// 3.21.0 — écran E2 « Fil » (et E4, états d'envoi, dans le fil) :
//  - bulles reçues à gauche, envoyées à droite ; nom du groupe sous une bulle venue d'un groupe ; heure du serveur ;
//    « Lu » sous mes messages lus, SEULEMENT pour un message à une personne ; texte brut (aucun lien, aucun HTML) ;
//  - `GET fil?avec=` : 500 derniers sur le serveur actuel ; serveur évolué : pages de 50, les plus anciennes
//    chargées en remontant (`avant`) ;
//  - les messages reçus AFFICHÉS passent lus (`POST lus {avec, ids}`, 500 au plus) ;
//  - zone de saisie en bas (au-dessus du clavier), compteur en points de code « n / 1000 », refus du serveur affiché
//    sous le champ (le texte reste dans la zone de saisie) ; la réponse part au collègue du fil (`u:<id>`), même si
//    le message reçu venait d'un groupe ;
//  - états : « Envoi… », « En attente d'envoi » (serveur évolué), « Non envoyé » avec « Renvoyer » (même clé
//    `X-Client-Ref`), « Modifier », « Supprimer » (confirmé dans le bouton) ;
//  - envoi à un groupe ([FilScreen.groupe]) : pas de fil de groupe sur le serveur (un fil est entre deux personnes),
//    seulement les envois de cet écran (« Envoyé à 4 personnes ») ;
//  - [FilScreen.lecture] (« Échanges de… ») : lecture seule, aucune saisie, aucun appel `lus`.
// Le texte d'un message n'est jamais journalisé.
import 'dart:async';

import 'package:flutter/material.dart';

import '../nouvelle_interface/charte.dart';
import '../nouvelle_interface/modules/commun.dart';
import 'conversations_screen.dart';
import 'messagerie.dart';
import 'messagerie_api.dart';
import 'messagerie_modeles.dart';
import 'messagerie_stockage.dart';

class FilScreen extends StatefulWidget {
  /// Destinataire de la saisie : `u:<id>` (collègue) ou `g:<id>` (groupe).
  final String cle;
  final String nom;

  /// « Échanges de… » : utilisateur dont on lit le fil (lecture seule) ; null = mon fil.
  final String? de;
  final String nomDe;

  /// Membres actifs d'un groupe (envoi à un groupe).
  final int membres;

  const FilScreen._({super.key, required this.cle, required this.nom, this.de, this.nomDe = '', this.membres = 0});

  /// Mon fil avec un collègue.
  factory FilScreen.collegue({Key? key, required String avec, required String nom}) => FilScreen._(key: key, cle: 'u:$avec', nom: nom);

  /// Envoi à un groupe (aucun fil de groupe sur le serveur).
  factory FilScreen.groupe({Key? key, required String id, required String nom, int membres = 0}) =>
      FilScreen._(key: key, cle: 'g:$id', nom: nom, membres: membres);

  /// Fil de [de] avec [avec], en lecture seule (« Échanges de… »).
  factory FilScreen.lecture({Key? key, required String avec, required String nom, required String de, required String nomDe}) =>
      FilScreen._(key: key, cle: 'u:$avec', nom: nom, de: de, nomDe: nomDe);

  bool get groupe => cle.startsWith('g:');
  String get avec => cle.substring(2);
  bool get lectureSeule => de != null;

  @override
  State<FilScreen> createState() => FilScreenState();
}

/// Envoi à un groupe accepté pendant cette visite de l'écran.
class _EnvoiGroupe {
  final String texte;
  final int personnes;
  final DateTime le;
  const _EnvoiGroupe(this.texte, this.personnes, this.le);
}

class FilScreenState extends State<FilScreen> {
  final _m = Messagerie.instance;
  final _stock = StockageMessagerie.instance;
  final _saisie = TextEditingController();
  final _focus = FocusNode();
  final _defilement = ScrollController();
  List<MessageFil>? _messages;
  bool _plusAnciens = false;
  bool _chargeAnciens = false;
  Object? _erreur;
  bool _chargement = false;
  bool _envoiEnCours = false;
  String? _erreurSaisie;
  String _nomAvec = '';
  String _nomDe = '';
  int _revision = 0;
  Timer? _brouillon;
  final _envoisGroupe = <_EnvoiGroupe>[];
  final _confirmerSuppression = <String>{};
  final _minuteriesConfirmation = <String, Timer>{};

  /// Messages affichés (tests).
  List<MessageFil> get messages => _messages ?? const [];

  @override
  void initState() {
    super.initState();
    _nomAvec = widget.nom;
    _nomDe = widget.nomDe;
    if (!widget.lectureSeule) {
      _saisie.text = _stock.brouillon(widget.cle);
      if (!widget.groupe) {
        _m.filOuvert = widget.avec;
        _m.retirerAlertesDe(widget.avec);
      }
      _stock.revision.addListener(_redessiner);
    }
    _revision = _m.revisionAvec[widget.avec] ?? 0;
    _m.revision.addListener(_surRevision);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.groupe) {
        setState(() => _messages = const []);
      } else {
        _charger();
      }
    });
  }

  @override
  void dispose() {
    if (_m.filOuvert == widget.avec && !widget.lectureSeule) _m.filOuvert = null;
    _m.revision.removeListener(_surRevision);
    _stock.revision.removeListener(_redessiner);
    if (_brouillon?.isActive ?? false) {
      _brouillon!.cancel();
      _stock.ecrireBrouillon(widget.cle, _saisie.text);
    }
    for (final t in _minuteriesConfirmation.values) {
      t.cancel();
    }
    _saisie.dispose();
    _focus.dispose();
    _defilement.dispose();
    super.dispose();
  }

  void _redessiner() {
    if (mounted) setState(() {});
  }

  /// Nouveau message ou envoi dans cette conversation : le fil est relu (et les messages affichés marqués lus).
  void _surRevision() {
    final r = _m.revisionAvec[widget.avec] ?? 0;
    if (r == _revision || widget.groupe) return;
    _revision = r;
    if (mounted && !_chargement) _charger(silencieux: true);
  }

  Future<void> _charger({bool silencieux = false}) async {
    if (!mounted || widget.groupe) return;
    setState(() {
      _chargement = true;
      if (!silencieux) _erreur = null;
    });
    try {
      final f = await MessagerieApi.fil(context, widget.avec, de: widget.de, evolue: _m.evolue);
      if (!mounted) return;
      setState(() {
        _erreur = null;
        // Serveur évolué : les pages plus anciennes déjà chargées sont gardées.
        final anciens = _m.evolue && _messages != null && _messages!.isNotEmpty && f.messages.isNotEmpty
            ? [for (final m in _messages!) if (_avant(m, f.messages.first)) m]
            : const <MessageFil>[];
        _messages = [...anciens, ...f.messages];
        if (_m.evolue && anciens.isEmpty) _plusAnciens = f.messages.length >= MessagerieApi.pageFil;
        if (f.nomAvec.trim().isNotEmpty) _nomAvec = f.nomAvec.trim();
        if (f.nomDe.trim().isNotEmpty) _nomDe = f.nomDe.trim();
      });
      await _marquerLus();
    } catch (e) {
      if (mounted && (!silencieux || _messages == null)) setState(() => _erreur = e);
    } finally {
      if (mounted) setState(() => _chargement = false);
    }
  }

  static bool _avant(MessageFil a, MessageFil b) {
    final c = a.creeLe.compareTo(b.creeLe);
    return c < 0 || (c == 0 && a.id.compareTo(b.id) < 0);
  }

  /// Serveur évolué : page plus ancienne (`avant` = premier message affiché), ajoutée en haut sans saut.
  Future<void> _chargerAnciens() async {
    final premiers = _messages;
    if (_chargeAnciens || premiers == null || premiers.isEmpty || !_plusAnciens) return;
    setState(() => _chargeAnciens = true);
    try {
      final f = await MessagerieApi.fil(context, widget.avec, de: widget.de, evolue: true, avant: premiers.first.id);
      if (!mounted) return;
      final connus = {for (final m in premiers) m.id};
      setState(() {
        _messages = [for (final m in f.messages) if (!connus.contains(m.id)) m, ...premiers];
        _plusAnciens = f.messages.length >= MessagerieApi.pageFil;
      });
      await _marquerLus();
    } catch (_) {
      // Rien de plus : le bouton reste, un nouvel essai le relance.
    } finally {
      if (mounted) setState(() => _chargeAnciens = false);
    }
  }

  /// Mes messages reçus AFFICHÉS et non lus passent lus. Jamais en lecture seule.
  Future<void> _marquerLus() async {
    if (widget.lectureSeule || widget.groupe) return;
    final ids = [for (final m in messages) if (!m.envoye && !m.lu && m.id.isNotEmpty) m.id];
    if (ids.isEmpty || !mounted) return;
    try {
      final n = await MessagerieApi.lus(context, widget.avec, ids.length > MessagerieApi.maxLus ? ids.sublist(ids.length - MessagerieApi.maxLus) : ids,
          evolue: _m.evolue);
      _m.noterNonLus(n, avec: widget.avec);
    } catch (_) {
      // Nouvel essai au prochain affichage du fil.
    }
  }

  void _surSaisie(String _) {
    setState(() => _erreurSaisie = null);
    _brouillon?.cancel();
    _brouillon = Timer(const Duration(milliseconds: 600), () => _stock.ecrireBrouillon(widget.cle, _saisie.text));
  }

  Future<void> _envoyer() async {
    final texte = TexteMessage.normaliser(_saisie.text);
    final refus = TexteMessage.refus(texte);
    if (refus != null) {
      setState(() => _erreurSaisie = refus);
      return;
    }
    if (_envoiEnCours) return;
    // Clé anti-doublon fixée à la saisie, gardée pour tout renvoi.
    final e = EnvoiLocal(ref: MessagerieApi.nouvelleCle(), cle: widget.cle, texte: texte, saisiLe: DateTime.now());
    setState(() {
      _envoiEnCours = true;
      _erreurSaisie = null;
    });
    _brouillon?.cancel();
    _saisie.clear();
    // Le message saisi apparaît en bas du fil, qui y revient s'il avait été remonté.
    if (_defilement.hasClients) _defilement.jumpTo(0);
    await _stock.ajouter(e);
    await _stock.ecrireBrouillon(widget.cle, '');
    if (!mounted) return;
    final r = await _m.envoyer(context, e);
    if (!mounted) return;
    setState(() => _envoiEnCours = false);
    _apres(e, r, depuisSaisie: true);
  }

  void _apres(EnvoiLocal e, ResultatEnvoi r, {bool depuisSaisie = false}) {
    switch (r.issue) {
      case IssueEnvoi.envoye:
        if (widget.groupe) {
          setState(() => _envoisGroupe.add(_EnvoiGroupe(e.texte, r.accepte?.destinataires ?? 0, DateTime.now())));
        } else {
          _charger(silencieux: true);
        }
      case IssueEnvoi.refuse when depuisSaisie:
        // Refus du serveur (texte, groupe supprimé…) : le message revient dans la zone de saisie, avec le message du
        // serveur sous le champ ; rien n'est gardé dans la file.
        _stock.retirer(e.ref);
        if (_saisie.text.trim().isEmpty) _saisie.text = e.texte;
        setState(() => _erreurSaisie = r.message);
      case IssueEnvoi.refuse:
      case IssueEnvoi.reseau:
        setState(() {});
    }
  }

  Future<void> _renvoyer(EnvoiLocal e) async {
    final r = await _m.envoyer(context, e);
    if (mounted) _apres(e, r);
  }

  void _modifier(EnvoiLocal e) {
    _stock.retirer(e.ref);
    setState(() {
      _saisie.text = e.texte;
      _erreurSaisie = null;
    });
    _focus.requestFocus();
  }

  void _supprimer(EnvoiLocal e) {
    _minuteriesConfirmation.remove(e.ref)?.cancel();
    if (_confirmerSuppression.remove(e.ref)) {
      _stock.retirer(e.ref);
      setState(() {});
      return;
    }
    setState(() => _confirmerSuppression.add(e.ref));
    // Confirmation abandonnée après 6 s.
    _minuteriesConfirmation[e.ref] = Timer(const Duration(seconds: 6), () {
      _minuteriesConfirmation.remove(e.ref);
      if (mounted && _confirmerSuppression.remove(e.ref)) setState(() {});
    });
  }

  String get _titre {
    if (widget.lectureSeule) return '${_nomDe.isEmpty ? '?' : _nomDe} ↔ $_nomAvec';
    return _nomAvec;
  }

  @override
  Widget build(BuildContext context) {
    final maintenant = horlogeMessagerie();
    final locaux = widget.lectureSeule ? const <EnvoiLocal>[] : _stock.pour(widget.cle);
    // Éléments du plus récent au plus ancien (liste inversée : le dernier message reste en bas, au-dessus du clavier).
    final elements = <Widget>[];
    for (final e in locaux.reversed) {
      elements.add(_BulleLocale(
        key: Key('fil_local_${e.ref}'),
        envoi: e,
        confirmer: _confirmerSuppression.contains(e.ref),
        renvoyer: () => _renvoyer(e),
        modifier: () => _modifier(e),
        supprimer: () => _supprimer(e),
      ));
    }
    for (final g in _envoisGroupe.reversed) {
      elements.add(_BulleGroupe(envoi: g));
    }
    final ms = messages;
    for (var i = ms.length - 1; i >= 0; i--) {
      final m = ms[i];
      elements.add(_Bulle(
          key: Key('fil_message_${m.id}'),
          message: m,
          nomAvec: _nomAvec,
          nomDe: _nomDe,
          lectureSeule: widget.lectureSeule));
      final d = m.date;
      final precedent = i > 0 ? ms[i - 1].date : null;
      if (d != null && (precedent == null || precedent.year != d.year || precedent.month != d.month || precedent.day != d.day)) {
        elements.add(_SeparateurJour(texte: jourFil(d, maintenant)));
      }
    }
    if (_plusAnciens) {
      elements.add(_PlusAnciens(enCours: _chargeAnciens, charger: _chargerAnciens));
    }

    Widget corps;
    if (_erreur != null && _messages == null) {
      corps = ListView(children: [ErreurMessagerie(erreur: _erreur!, reessayer: _charger)]);
    } else if (_messages == null) {
      corps = const Center(child: EtatChargement());
    } else if (elements.isEmpty) {
      corps = ListView(children: [
        EtatVide(
          titre: TextesMessagerie.aucunMessage,
          texte: widget.groupe ? 'Le message partira aux ${widget.membres} membres actifs du groupe.' : null,
          icone: Icons.forum_outlined,
        ),
      ]);
    } else {
      corps = ListView.builder(
        key: const Key('fil_liste'),
        controller: _defilement,
        reverse: true,
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        itemCount: elements.length,
        itemBuilder: (_, i) => elements[i],
      );
    }

    return Scaffold(
      backgroundColor: Charte.page,
      appBar: AppBar(
        title: Text(_titre, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (!widget.groupe)
            IconButton(
              key: const Key('fil_actualiser'),
              tooltip: 'Actualiser',
              onPressed: _chargement ? null : () => _charger(),
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (widget.lectureSeule) const BandeauLectureSeule(),
          if (widget.groupe)
            Container(
              key: const Key('fil_info_groupe'),
              color: Charte.bleuClair,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text('Message à ${widget.membres} membre${widget.membres > 1 ? 's' : ''} actif${widget.membres > 1 ? 's' : ''}. '
                  'Les réponses arrivent dans le fil de chaque personne.',
                  style: const TextStyle(color: Charte.encre, fontSize: 14)),
            ),
          if (_erreur != null && _messages != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(DiagnosticErreur.de(_erreur!).message, key: const Key('fil_erreur'), style: const TextStyle(color: Charte.rougeTexte)),
            ),
          Expanded(child: corps),
          if (!widget.lectureSeule) _zoneSaisie(),
        ]),
      ),
    );
  }

  Widget _zoneSaisie() {
    final n = TexteMessage.longueur(_saisie.text);
    final trop = n > TexteMessage.longueurMax;
    final erreur = _erreurSaisie ?? (trop ? TexteMessage.refusLong : null);
    final peutEnvoyer = n > 0 && !trop && !_envoiEnCours;
    return Material(
      color: Charte.blanc,
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 6),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: TextField(
                key: const Key('fil_saisie'),
                controller: _saisie,
                focusNode: _focus,
                minLines: 1,
                maxLines: 5,
                keyboardType: TextInputType.multiline,
                textCapitalization: TextCapitalization.sentences,
                onChanged: _surSaisie,
                style: const TextStyle(fontSize: 16),
                decoration: InputDecoration(
                  hintText: widget.groupe ? 'Message au groupe' : 'Votre message',
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                ),
              ),
            ),
            const SizedBox(width: 6),
            SizedBox(
              width: 52,
              height: 52,
              child: IconButton.filled(
                key: const Key('fil_envoyer'),
                tooltip: 'Envoyer',
                onPressed: peutEnvoyer ? _envoyer : null,
                icon: _envoiEnCours
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Charte.blanc))
                    : const Icon(Icons.send),
              ),
            ),
          ]),
          const SizedBox(height: 4),
          Row(children: [
            Expanded(
              child: erreur == null
                  ? const SizedBox.shrink()
                  : Text(erreur, key: const Key('fil_erreur_saisie'), style: const TextStyle(color: Charte.rougeTexte, fontSize: 14)),
            ),
            Text('$n / ${TexteMessage.longueurMax}',
                key: const Key('fil_compteur'),
                style: TextStyle(fontSize: 13, color: trop ? Charte.rougeTexte : Charte.gris, fontWeight: trop ? FontWeight.bold : null)),
          ]),
        ]),
      ),
    );
  }
}

class _SeparateurJour extends StatelessWidget {
  final String texte;
  const _SeparateurJour({required this.texte});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(color: Charte.grisClair, borderRadius: BorderRadius.circular(12)),
            child: Text(texte, style: const TextStyle(color: Charte.grisTexte, fontSize: 13, fontWeight: FontWeight.w600)),
          ),
        ),
      );
}

class _PlusAnciens extends StatefulWidget {
  final bool enCours;
  final Future<void> Function() charger;
  const _PlusAnciens({required this.enCours, required this.charger});

  @override
  State<_PlusAnciens> createState() => _PlusAnciensState();
}

class _PlusAnciensState extends State<_PlusAnciens> {
  @override
  void initState() {
    super.initState();
    // Visible en haut du fil (on a remonté) : la page plus ancienne se charge.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.charger();
    });
  }

  @override
  Widget build(BuildContext context) => Center(
        child: widget.enCours
            ? const Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator())
            : TextButton.icon(
                key: const Key('fil_plus_anciens'),
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: widget.charger,
                icon: const Icon(Icons.history),
                label: const Text('Messages plus anciens'),
              ),
      );
}

/// Largeur maximale d'une bulle : 80 % de l'écran (560 au plus sur tablette).
double _largeurBulle(BuildContext context) => (MediaQuery.sizeOf(context).width * 0.8).clamp(160, 560);

class _Bulle extends StatelessWidget {
  final MessageFil message;
  final String nomAvec;
  final String nomDe;
  final bool lectureSeule;
  const _Bulle({super.key, required this.message, required this.nomAvec, required this.nomDe, required this.lectureSeule});

  @override
  Widget build(BuildContext context) {
    final m = message;
    final droite = m.envoye;
    final heure = heureMessage(m.date);
    final etat = m.envoye ? (m.luAffiche ? 'Lu' : 'Envoyé') : '';
    final auteur = lectureSeule
        ? (m.nomExpediteur.isNotEmpty ? m.nomExpediteur : (m.envoye ? nomDe : nomAvec))
        : (m.envoye ? 'Vous' : (m.nomExpediteur.isNotEmpty ? m.nomExpediteur : nomAvec));
    final fond = droite ? Charte.navy : Charte.blanc;
    final encre = droite ? Charte.blanc : Charte.encre;
    final pied = droite ? Charte.enteteGris : Charte.gris;
    return Semantics(
      container: true,
      label: [auteur, heure, if (etat.isNotEmpty) etat, if (m.deGroupe) 'groupe ${m.groupe}'].join(', '),
      child: Align(
        alignment: droite ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: _largeurBulle(context)),
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 3),
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
            decoration: BoxDecoration(
              color: fond,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(14),
                topRight: const Radius.circular(14),
                bottomLeft: Radius.circular(droite ? 14 : 4),
                bottomRight: Radius.circular(droite ? 4 : 14),
              ),
              border: droite ? null : Border.all(color: Charte.ligne),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              if (lectureSeule)
                Text(auteur, style: TextStyle(color: pied, fontSize: 13, fontWeight: FontWeight.bold)),
              // Texte brut : aucun lien ouvert, aucune mise en forme interprétée ; les mots trop longs sont coupés.
              Text(m.texte, style: TextStyle(color: encre, fontSize: 16, height: 1.3)),
              const SizedBox(height: 4),
              Wrap(spacing: 8, alignment: WrapAlignment.end, children: [
                if (m.deGroupe) Text('Groupe ${m.groupe}', style: TextStyle(color: pied, fontSize: 13, fontStyle: FontStyle.italic)),
                Text([heure, if (etat.isNotEmpty) etat].join(' · '),
                    key: etat == 'Lu' ? Key('fil_lu_${m.id}') : null, style: TextStyle(color: pied, fontSize: 13)),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

class _BulleGroupe extends StatelessWidget {
  final _EnvoiGroupe envoi;
  const _BulleGroupe({required this.envoi});

  @override
  Widget build(BuildContext context) {
    final n = envoi.personnes;
    final etat = 'Envoyé à $n personne${n > 1 ? 's' : ''}';
    return Semantics(
      container: true,
      label: 'Vous, ${heureMessage(envoi.le)}, $etat',
      child: Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: _largeurBulle(context)),
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 3),
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
            decoration: BoxDecoration(color: Charte.navy, borderRadius: BorderRadius.circular(14)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(envoi.texte, style: const TextStyle(color: Charte.blanc, fontSize: 16, height: 1.3)),
              const SizedBox(height: 4),
              Text('${heureMessage(envoi.le)} · $etat', key: const Key('fil_envoye_groupe'), style: const TextStyle(color: Charte.enteteGris, fontSize: 13)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Message saisi sur le téléphone et pas encore accepté par le serveur (écran E4).
class _BulleLocale extends StatelessWidget {
  final EnvoiLocal envoi;
  final bool confirmer;
  final VoidCallback renvoyer;
  final VoidCallback modifier;
  final VoidCallback supprimer;
  const _BulleLocale(
      {super.key, required this.envoi, required this.confirmer, required this.renvoyer, required this.modifier, required this.supprimer});

  @override
  Widget build(BuildContext context) {
    final e = envoi;
    final etat = switch (e.etat) {
      EtatEnvoi.envoi => 'Envoi…',
      EtatEnvoi.attente => 'En attente d\'envoi',
      EtatEnvoi.nonEnvoye => 'Non envoyé',
    };
    final echec = e.etat == EtatEnvoi.nonEnvoye;
    return Semantics(
      container: true,
      label: 'Vous, $etat',
      child: Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: _largeurBulle(context)),
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 3),
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
            decoration: BoxDecoration(
              color: echec ? Charte.rougeClair : Charte.bleuClair,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: echec ? Charte.rougeBord : Charte.bordure),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(e.texte, style: const TextStyle(color: Charte.encre, fontSize: 16, height: 1.3)),
              const SizedBox(height: 4),
              Row(mainAxisSize: MainAxisSize.min, children: [
                if (e.etat == EtatEnvoi.envoi) ...[
                  const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2)),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(etat,
                      key: Key('fil_etat_${e.ref}'),
                      style: TextStyle(color: echec ? Charte.rougeTexte : Charte.grisTexte, fontSize: 13, fontWeight: FontWeight.w600)),
                ),
              ]),
              if (echec && (e.motif ?? '').isNotEmpty)
                Text(e.motif!, key: Key('fil_motif_${e.ref}'), style: const TextStyle(color: Charte.rougeTexte, fontSize: 13)),
              if (echec)
                Wrap(spacing: 4, children: [
                  _BoutonBulle(cle: 'fil_renvoyer_${e.ref}', texte: 'Renvoyer', onPressed: renvoyer),
                  _BoutonBulle(cle: 'fil_modifier_${e.ref}', texte: 'Modifier', onPressed: modifier),
                  _BoutonBulle(cle: 'fil_supprimer_${e.ref}', texte: confirmer ? 'Confirmer ?' : 'Supprimer', onPressed: supprimer, danger: true),
                ]),
            ]),
          ),
        ),
      ),
    );
  }
}

class _BoutonBulle extends StatelessWidget {
  final String cle;
  final String texte;
  final VoidCallback onPressed;
  final bool danger;
  const _BoutonBulle({required this.cle, required this.texte, required this.onPressed, this.danger = false});

  @override
  Widget build(BuildContext context) => TextButton(
        key: Key(cle),
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: danger ? Charte.rougeTexte : Charte.navy,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
        onPressed: onPressed,
        child: Text(texte),
      );
}
