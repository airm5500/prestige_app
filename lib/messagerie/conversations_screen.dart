// lib/messagerie/conversations_screen.dart
// 3.21.0 — écran E1 « Messages » (une ligne par collègue : nom, extrait s'il est donné, heure, pastille des non-lus ;
// du plus récent au plus ancien ; recherche ; « Nouveau message » ; « Aucun message ») et, avec [de], l'écran E5
// « Échanges de… » en LECTURE SEULE (pharmacien, administrateur : `voitTout`), qui ne marque rien lu et n'écrit rien.
import 'package:flutter/material.dart';

import '../nouvelle_interface/charte.dart';
import '../nouvelle_interface/composants.dart';
import '../nouvelle_interface/modules/commun.dart';
import 'echanges_de_screen.dart';
import 'fil_screen.dart';
import 'messagerie.dart';
import 'messagerie_api.dart';
import 'messagerie_modeles.dart';
import 'nouveau_message_screen.dart';

/// Textes communs aux écrans de la messagerie (mêmes libellés que le cahier et que Prestige Vente).
class TextesMessagerie {
  TextesMessagerie._();
  static const titreMenu = 'Messages';
  static const sousTitreMenu = 'Écrire aux collègues, lire leurs messages';
  static const aucunMessage = 'Aucun message';
  static const nouveauMessage = 'Nouveau message';
  static const echangesDe = 'Échanges de…';
  static const lectureSeule = 'Lecture seule : rien n\'est marqué lu';
  static const droitManquant = 'Droit manquant';
}

/// Horloge des écrans (tests).
DateTime Function() horlogeMessagerie = DateTime.now;

/// Bandeau « Lecture seule : rien n'est marqué lu » (« Échanges de… »).
class BandeauLectureSeule extends StatelessWidget {
  const BandeauLectureSeule({super.key = const Key('messages_lecture_seule')});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        color: Charte.ambreClair,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: const Row(children: [
          Icon(Icons.visibility_outlined, color: Charte.ambreTexte),
          SizedBox(width: 10),
          Expanded(
            child: Text(TextesMessagerie.lectureSeule, style: TextStyle(color: Charte.ambreTexte, fontWeight: FontWeight.w600, fontSize: 15)),
          ),
        ]),
      );
}

/// Échec d'un écran de la messagerie : droit manquant (message du serveur, sans déconnexion), refus, panne.
class ErreurMessagerie extends StatelessWidget {
  final Object erreur;
  final VoidCallback? reessayer;
  const ErreurMessagerie({super.key, required this.erreur, this.reessayer});

  @override
  Widget build(BuildContext context) {
    final e = erreur;
    if (e is RefusMessagerie) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Encadre(
          titre: e.interdit ? TextesMessagerie.droitManquant : 'Refusé par le serveur',
          texte: e.message,
          icone: e.interdit ? Icons.lock_outline : Icons.info_outline,
          avertissement: true,
          cleTitre: Key(e.interdit ? 'messages_interdit' : 'messages_refus'),
        ),
      );
    }
    return Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: EtatErreur(erreur: e, reessayer: reessayer));
  }
}

/// Initiale d'un nom (avatar).
String initiale(String nom) {
  final t = nom.trim();
  return t.isEmpty ? '?' : String.fromCharCode(t.runes.first).toUpperCase();
}

class ConversationsScreen extends StatefulWidget {
  /// « Échanges de… » : conversations de cet utilisateur, en lecture seule ; null = les miennes.
  final String? de;
  final String? nomDe;
  const ConversationsScreen({super.key, this.de, this.nomDe});

  bool get lectureSeule => de != null;

  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen> {
  final _m = Messagerie.instance;
  final _recherche = TextEditingController();
  List<Conversation>? _liste;
  Object? _erreur;
  bool _chargement = false;
  int _revision = -1;

  @override
  void initState() {
    super.initState();
    if (!widget.lectureSeule) {
      _liste = _m.conversations.value;
      _m.conversations.addListener(_surReleve);
      _m.revision.addListener(_surRevision);
      _revision = _m.revision.value;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _charger());
  }

  @override
  void dispose() {
    _m.conversations.removeListener(_surReleve);
    _m.revision.removeListener(_surRevision);
    _recherche.dispose();
    super.dispose();
  }

  /// Mode compatible : chaque interrogation (15 s) met la liste à jour.
  void _surReleve() {
    if (mounted && _m.conversations.value != null) setState(() => _liste = _m.conversations.value);
  }

  /// Serveur évolué : une conversation a changé → liste relue.
  void _surRevision() {
    if (_revision == _m.revision.value) return;
    _revision = _m.revision.value;
    if (_m.evolue && mounted && !_chargement) _charger(silencieux: true);
  }

  Future<void> _charger({bool silencieux = false}) async {
    if (!mounted) return;
    setState(() {
      _chargement = true;
      if (!silencieux) _erreur = null;
    });
    try {
      final l = await MessagerieApi.conversations(context, de: widget.de, evolue: _m.evolue);
      if (!mounted) return;
      if (!widget.lectureSeule && !_m.evolue) _m.appliquerConversations(l);
      setState(() {
        _liste = l;
        _erreur = null;
      });
    } catch (e) {
      if (mounted && (!silencieux || _liste == null)) setState(() => _erreur = e);
    } finally {
      if (mounted) setState(() => _chargement = false);
    }
  }

  void _ouvrir(Conversation c) {
    final ecran = widget.lectureSeule
        ? FilScreen.lecture(avec: c.avec, nom: c.nom, de: widget.de!, nomDe: widget.nomDe ?? '')
        : FilScreen.collegue(avec: c.avec, nom: c.nom);
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => ecran)).then((_) {
      if (mounted && widget.lectureSeule) return;
      if (mounted) _charger(silencieux: true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final voitTout = !widget.lectureSeule && (_m.profil?.voitTout ?? false);
    final q = _recherche.text.trim().toLowerCase();
    final liste = [for (final c in _liste ?? const <Conversation>[]) if (q.isEmpty || c.nom.toLowerCase().contains(q)) c];
    final maintenant = horlogeMessagerie();
    return Scaffold(
      backgroundColor: Charte.page,
      appBar: AppBar(
        title: Text(widget.lectureSeule ? 'Échanges de ${widget.nomDe ?? ''}'.trim() : TextesMessagerie.titreMenu),
        actions: [
          IconButton(
            key: const Key('messages_actualiser'),
            tooltip: 'Actualiser',
            onPressed: _chargement ? null : () => _charger(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: widget.lectureSeule
          ? null
          : FloatingActionButton.extended(
              key: const Key('messages_nouveau'),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NouveauMessageScreen())),
              icon: const Icon(Icons.edit_outlined),
              label: const Text(TextesMessagerie.nouveauMessage),
            ),
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.lectureSeule) const BandeauLectureSeule(),
        if (voitTout)
          Material(
            color: Charte.blanc,
            child: LigneMenu(
              key: const Key('messages_echanges_de'),
              icone: Icons.manage_search,
              titre: TextesMessagerie.echangesDe,
              sousTitre: 'Lire les échanges d\'un collègue (lecture seule)',
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EchangesDeScreen())),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            key: const Key('messages_recherche'),
            controller: _recherche,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Rechercher un collègue',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _recherche.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Effacer',
                      icon: const Icon(Icons.clear),
                      onPressed: () => setState(_recherche.clear),
                    ),
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _charger,
            child: ListView(
              key: const Key('messages_liste'),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                if (_erreur != null)
                  ErreurMessagerie(erreur: _erreur!, reessayer: _charger)
                else if (_liste == null)
                  const EtatChargement()
                else if (liste.isEmpty)
                  EtatVide(titre: q.isEmpty ? TextesMessagerie.aucunMessage : 'Aucun collègue trouvé', icone: Icons.forum_outlined)
                else
                  for (final c in liste) _LigneConversation(conversation: c, maintenant: maintenant, onTap: () => _ouvrir(c)),
              ],
            ),
          ),
        ),
      ]),
    );
  }
}

class _LigneConversation extends StatelessWidget {
  final Conversation conversation;
  final DateTime maintenant;
  final VoidCallback onTap;
  const _LigneConversation({required this.conversation, required this.maintenant, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = conversation;
    final nonLu = c.nonLus > 0;
    final quand = dateCourte(c.date, maintenant);
    final detail = c.extrait ?? '${c.total} message${c.total > 1 ? 's' : ''}';
    return Semantics(
      button: true,
      label: '${c.nom}${nonLu ? ', ${c.nonLus} non lu${c.nonLus > 1 ? 's' : ''}' : ''}${quand.isEmpty ? '' : ', dernier message $quand'}',
      excludeSemantics: true,
      child: Material(
        color: Charte.blanc,
        child: InkWell(
          key: Key('conversation_${c.avec}'),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 64),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Charte.grisClair))),
            child: Row(children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: Charte.bleuClair,
                child: Text(initiale(c.nom), style: const TextStyle(color: Charte.navy, fontWeight: FontWeight.bold, fontSize: 17)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(c.nom,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 16, fontWeight: nonLu ? FontWeight.w800 : FontWeight.w600, color: Charte.encre)),
                  const SizedBox(height: 2),
                  Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, color: Charte.gris)),
                ]),
              ),
              const SizedBox(width: 8),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(quand, style: TextStyle(fontSize: 13, color: nonLu ? Charte.navy : Charte.gris, fontWeight: nonLu ? FontWeight.bold : null)),
                if (nonLu) ...[
                  const SizedBox(height: 4),
                  Container(
                    key: Key('conversation_non_lus_${c.avec}'),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(color: Charte.rouge, borderRadius: BorderRadius.circular(12)),
                    child: Text('${c.nonLus}', style: const TextStyle(color: Charte.blanc, fontWeight: FontWeight.bold, fontSize: 13)),
                  ),
                ],
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}
