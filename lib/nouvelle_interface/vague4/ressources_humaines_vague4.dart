// lib/nouvelle_interface/vague4/ressources_humaines_vague4.dart
// 3.20.0 (demande du pharmacien) — menu « Ressources humaines », deux onglets (menu_deux_onglets.dart) :
//  - « Présence du jour » : la vue « Jour » du module Présences (presence_jour_view.dart, RÉUTILISÉE telle quelle :
//    compteurs, Aujourd'hui / Hier / calendrier, statut présent / en retard / absent / congé…, arrivée, départ,
//    recherche, tirer pour actualiser, fiche de l'employé) sur GET /rh/presence?jour= ;
//  - « Congés et absences » : demandes en attente (Valider / Refuser si le serveur dit que le compte en a le droit,
//    confirmation DANS le bouton, aucune fenêtre) et demandes traitées / absences du mois, sur les routes du web
//    (onglet « Congés et absences » de RhManager.js) : GET /rh/droits, GET /rh/absences?du=&au=[&statut=], POST
//    /rh/absences/{id}/decision?statut=VALIDE|REFUSE.
// Droits : P_SM_RH pour tout (sinon « Droit manquant ») ; valider / refuser : P_RH_VALIDER_CONGE, annoncé par
// /rh/droits (`valider`), relu à chaque actualisation ; sans lui, Prestige ne rend que les demandes du compte.
// Serveur sans ces routes (404) : « Disponible avec une version plus récente du serveur. » ; le reste de
// l'application ne change pas.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../presences/conges_modeles.dart';
import '../../presences/droits_rh.dart';
import '../../presences/presence_jour_view.dart';
import '../../presences/presences_api.dart';
import '../../presences/presences_modeles.dart' show HorlogePresences, jourSeul;
import '../../presences/presences_reglages.dart';
import '../../presences/presences_reglages_screen.dart';
import '../../presences/presences_widgets.dart' show RangeeTuiles, TuileCompteur, enColonnes, estTablette;
import '../../services/api_service.dart';
import '../charte.dart';
import '../composants.dart';
import '../modules/commun.dart';
import '../modules/menu_deux_onglets.dart';

/// Textes communs.
class TextesRh {
  TextesRh._();
  static const titreMenu = 'Ressources humaines';
  static const ongletPresence = 'Présence du jour';
  static const ongletConges = 'Congés et absences';
  static const titreAbsente = 'Indisponible sur ce serveur';
  static const routeAbsente = 'Disponible avec une version plus récente du serveur.';
}

/// Route absente du serveur (404 confirmé, Prestige répond).
bool routeRhAbsente(Object e) => e is ApiLoadException && e.code == 404 && e.nature == NatureErreur.refus && !e.serveurIndisponible;

/// Menu « Ressources humaines » : Présence du jour | Congés et absences.
class RessourcesHumainesScreen extends StatelessWidget {
  final int initial;
  const RessourcesHumainesScreen({super.key, this.initial = 0});

  @override
  Widget build(BuildContext context) => MenuDeuxOnglets(initial: initial, onglets: [
        OngletMenu(TextesRh.ongletPresence, Icons.today_outlined, () => const PresenceDuJourRh()),
        OngletMenu(TextesRh.ongletConges, Icons.event_note_outlined, () => const CongesAbsencesScreen()),
      ]);
}

// ---------------------------------------------------------------------------------------------------------------
// Onglet « Présence du jour »
// ---------------------------------------------------------------------------------------------------------------

class PresenceDuJourRh extends StatefulWidget {
  const PresenceDuJourRh({super.key});

  @override
  State<PresenceDuJourRh> createState() => _PresenceDuJourRhState();
}

class _PresenceDuJourRhState extends State<PresenceDuJourRh> {
  final _cle = GlobalKey<PresenceJourViewState>();
  bool _reglagesCharges = false;

  @override
  void initState() {
    super.initState();
    // Le seuil de retard du pharmacien est lu avant la première liste (comme le menu Présences).
    ReglagesPresences.charger().then((_) {
      if (mounted) setState(() => _reglagesCharges = true);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Charte.page,
        appBar: AppBar(
          title: const Text(TextesRh.ongletPresence),
          actions: [
            IconButton(
              key: const Key('rh_presence_actualiser'),
              tooltip: 'Actualiser',
              icon: const Icon(Icons.refresh),
              onPressed: () => _cle.currentState?.actualiser(),
            ),
            IconButton(
              key: const Key('rh_presence_reglages'),
              tooltip: 'Seuil de retard',
              icon: const Icon(Icons.tune),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReglagesPresencesScreen())),
            ),
          ],
        ),
        body: !_reglagesCharges
            ? const Center(child: CircularProgressIndicator())
            : PresenceJourView(
                key: _cle,
                messageRouteAbsente: TextesRh.routeAbsente,
                // Puces de la nouvelle interface (contraste vérifié) à la place de la bascule d'origine.
                bascule: (selection, choisir) => PucesChoix<int>(
                  key: const Key('rh_bascule_jour'),
                  choix: const [(0, 'Aujourd\'hui'), (1, 'Hier')],
                  valeur: selection,
                  cle: (v, _) => Key('rh_jour_$v'),
                  onChanged: choisir,
                ),
              ),
      );
}

// ---------------------------------------------------------------------------------------------------------------
// Onglet « Congés et absences »
// ---------------------------------------------------------------------------------------------------------------

/// Fenêtre des demandes en attente : un an en arrière, un an en avant (comme « mes demandes » du serveur).
const fenetreAttenteMois = 12;

class CongesAbsencesScreen extends StatefulWidget {
  /// Mois affiché au départ (mois en cours par défaut).
  final DateTime? mois;
  const CongesAbsencesScreen({super.key, this.mois});

  @override
  State<CongesAbsencesScreen> createState() => CongesAbsencesScreenState();
}

class CongesAbsencesScreenState extends State<CongesAbsencesScreen> {
  late DateTime _mois = _debutMois(widget.mois ?? HorlogePresences.maintenant());
  List<AbsenceRh>? _attente;
  List<AbsenceRh>? _duMois;
  Object? _erreur;
  bool _chargement = false;
  int _demande = 0;

  /// Confirmation en cours : (id, valider) ; un second toucher du même bouton envoie la décision.
  (String, bool)? _confirmation;
  Timer? _finConfirmation;

  /// Décision en cours d'envoi (id).
  String? _envoi;

  /// Refus d'une décision, affiché sous la demande (id → message).
  final _refus = <String, String>{};

  static DateTime _debutMois(DateTime d) => DateTime(d.year, d.month);
  static DateTime _finMois(DateTime d) => DateTime(d.year, d.month + 1, 0);

  bool get _peutValider => DroitsRh.valider == true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => actualiser());
  }

  @override
  void dispose() {
    _finConfirmation?.cancel();
    super.dispose();
  }

  /// Relit le droit de valider, les demandes en attente et le mois affiché.
  Future<void> actualiser() async {
    if (!mounted) return;
    final n = ++_demande;
    setState(() {
      _chargement = true;
      _erreur = null;
      _annulerConfirmation();
    });
    const api = PresencesApi();
    final aujourdhui = jourSeul(HorlogePresences.maintenant());
    // Droit de valider : relu à chaque chargement (un droit accordé ou retiré en cours de session compte). Un échec de
    // cette lecture n'empêche pas les listes : les boutons restent cachés.
    final droits = api.droits(context).then<void>((_) {}, onError: (Object e) {
      DroitsRh.valider ??= false;
    });
    try {
      final attente = api.absences(context, DateTime(aujourdhui.year, aujourdhui.month - fenetreAttenteMois, aujourdhui.day),
          DateTime(aujourdhui.year, aujourdhui.month + fenetreAttenteMois, aujourdhui.day),
          statut: 'DEMANDE');
      final mois = api.absences(context, _mois, _finMois(_mois));
      final r = await Future.wait([attente, mois]);
      await droits;
      if (!mounted || n != _demande) return;
      setState(() {
        _attente = r[0];
        _duMois = r[1];
        _chargement = false;
        _refus.clear();
      });
    } catch (e) {
      await droits;
      if (!mounted || n != _demande) return;
      setState(() {
        _erreur = e;
        _chargement = false;
      });
    }
  }

  void _changerMois(int delta) {
    setState(() {
      _mois = DateTime(_mois.year, _mois.month + delta);
      _duMois = null; // jamais les absences d'un autre mois sous le nouveau titre
    });
    actualiser();
  }

  void _annulerConfirmation() {
    _finConfirmation?.cancel();
    _confirmation = null;
  }

  Future<void> _toucher(AbsenceRh a, bool valider) async {
    if (_envoi != null) return;
    final c = _confirmation;
    if (c == null || c.$1 != a.id || c.$2 != valider) {
      // Premier toucher : le bouton demande confirmation (6 s), rien n'est envoyé.
      setState(() {
        _annulerConfirmation();
        _confirmation = (a.id, valider);
        _refus.remove(a.id);
      });
      _finConfirmation = Timer(const Duration(seconds: 6), () {
        if (mounted) setState(_annulerConfirmation);
      });
      return;
    }
    setState(() {
      _annulerConfirmation();
      _envoi = a.id;
    });
    try {
      final message = await const PresencesApi().decider(context, a.id, valider: valider);
      if (!mounted) return;
      setState(() => _envoi = null);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${a.nomAffiche} : $message')));
      await actualiser();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _envoi = null;
        _refus[a.id] = DiagnosticErreur.de(e).message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tablette = estTablette(context);
    final attente = _attente;
    final duMois = _duMois;
    final traitees = duMois == null ? null : CongesAbsences.de(duMois).traitees;
    final libelleMois = toBeginningOfSentenceCase(DateFormat('MMMM yyyy', 'fr_FR').format(_mois));

    final contenu = <Widget>[];
    if (_erreur != null && (attente == null || traitees == null || routeRhAbsente(_erreur!))) {
      contenu.add(routeRhAbsente(_erreur!) ? _RouteAbsente(reessayer: actualiser) : EtatErreur(erreur: _erreur!, reessayer: actualiser));
    } else if (attente == null || traitees == null) {
      contenu.add(const EtatChargement(texte: 'Lecture des congés et absences…'));
    } else {
      if (_erreur != null) {
        // Les dernières listes lues restent affichées sous le message.
        contenu.add(Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Encadre(
              titre: 'Actualisation impossible',
              texte: DiagnosticErreur.de(_erreur!).message,
              cleTitre: const Key('rh_conges_erreur_actualisation')),
        ));
      }
      contenu.addAll([
        RangeeTuiles([
          TuileCompteur(libelle: 'À valider', valeur: '${attente.length}', couleur: Charte.ambreTexte),
          TuileCompteur(libelle: 'Validées', valeur: '${traitees.where((a) => a.statut == StatutAbsence.valide).length}', couleur: Charte.vertTexte, detail: libelleMois),
          TuileCompteur(libelle: 'Refusées', valeur: '${traitees.where((a) => a.statut == StatutAbsence.refuse).length}', couleur: Charte.rougeTexte, detail: libelleMois),
        ]),
        TitreSection('Demandes en attente (${attente.length})'),
        if (!_peutValider)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Encadre(
              texte: 'Lecture seule : ce compte n\'a pas le droit de valider les congés (P_RH_VALIDER_CONGE). '
                  'Prestige ne montre alors que les demandes de ce compte.',
              icone: Icons.lock_outline,
              avertissement: true,
              key: Key('rh_conges_lecture_seule'),
            ),
          ),
        if (attente.isEmpty)
          const EtatVide(key: Key('rh_attente_vide'), titre: 'Aucune demande en attente', icone: Icons.event_available_outlined)
        else
          ...enColonnes([for (final a in attente) _carteAttente(a)], tablette),
        TitreSection('Traitées et absences · $libelleMois'),
        _barreMois(libelleMois),
        const SizedBox(height: 8),
        if (traitees.isEmpty)
          EtatVide(key: const Key('rh_traitees_vide'), titre: 'Aucune absence en ${libelleMois.toLowerCase()}', icone: Icons.event_busy_outlined)
        else
          ...enColonnes([for (final a in traitees) _carteTraitee(a)], tablette),
      ]);
    }

    return Scaffold(
      backgroundColor: Charte.page,
      appBar: AppBar(
        title: const Text(TextesRh.ongletConges),
        actions: [
          IconButton(
            key: const Key('rh_conges_actualiser'),
            tooltip: 'Actualiser',
            icon: const Icon(Icons.refresh),
            onPressed: _chargement ? null : actualiser,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: actualiser,
        child: ListView(
          key: const Key('rh_conges_liste'),
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
          children: [
            if (_chargement && attente != null) const LinearProgressIndicator(),
            ...contenu,
          ],
        ),
      ),
    );
  }

  Widget _barreMois(String libelle) => Row(children: [
        IconButton(
          key: const Key('rh_mois_precedent'),
          tooltip: 'Mois précédent',
          onPressed: _chargement ? null : () => _changerMois(-1),
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: Text(libelle,
              key: const Key('rh_mois'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Charte.encre)),
        ),
        IconButton(
          key: const Key('rh_mois_suivant'),
          tooltip: 'Mois suivant',
          onPressed: _chargement ? null : () => _changerMois(1),
          icon: const Icon(Icons.chevron_right),
        ),
      ]);

  List<Widget> _lignesCommunes(AbsenceRh a) => [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(a.nomAffiche, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Charte.encre))),
          const SizedBox(width: 6),
          Etiquette(typeAbsenceLisible(a.type), ton: Ton.bleu),
        ]),
        const SizedBox(height: 2),
        Text([a.periodeLisible, if (a.dureeLisible.isNotEmpty) a.dureeLisible].join(' · '),
            style: const TextStyle(fontSize: 13.5, color: Charte.encre, fontWeight: FontWeight.w600)),
        if (a.motif.isNotEmpty) Text('Motif : ${a.motif}', style: const TextStyle(fontSize: 13, color: Charte.gris)),
      ];

  Widget _carteAttente(AbsenceRh a) {
    final envoi = _envoi == a.id;
    final refus = _refus[a.id];
    final demande = [
      if (a.demandeLe.isNotEmpty) 'Demandée le ${_dateHeure(a.demandeLe)}',
      if (a.demandePar.isNotEmpty) 'par ${a.demandePar}',
    ].join(' ');
    return CarteBande(
      key: Key('rh_attente_${a.id}'),
      bande: Charte.ambre,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ..._lignesCommunes(a),
        if (demande.isNotEmpty) Text(demande, style: const TextStyle(fontSize: 12.5, color: Charte.gris)),
        if (_peutValider && a.decidable) ...[
          const SizedBox(height: 8),
          if (envoi)
            const Center(child: Padding(padding: EdgeInsets.all(6), child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))))
          else
            Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.end, children: [
              _bouton(a, valider: false),
              _bouton(a, valider: true),
            ]),
        ],
        if (refus != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Non enregistré : $refus',
                key: Key('rh_refus_${a.id}'), style: const TextStyle(color: Charte.rougeTexte, fontSize: 13, fontWeight: FontWeight.w600)),
          ),
      ]),
    );
  }

  /// Bouton Valider / Refuser ; au premier toucher il devient « Confirmer … » (rien n'est envoyé avant le second).
  Widget _bouton(AbsenceRh a, {required bool valider}) {
    final c = _confirmation;
    final confirmer = c != null && c.$1 == a.id && c.$2 == valider;
    final couleur = valider ? Charte.vertTexte : Charte.rougeTexte;
    final texte = confirmer ? (valider ? 'Confirmer la validation' : 'Confirmer le refus') : (valider ? 'Valider' : 'Refuser');
    final icone = Icon(valider ? Icons.check : Icons.close, size: 18);
    final cle = Key('rh_${valider ? 'valider' : 'refuser'}_${a.id}');
    final style = ButtonStyle(minimumSize: WidgetStateProperty.all(const Size(0, 48)));
    return confirmer
        ? FilledButton.icon(
            key: cle,
            style: style.copyWith(backgroundColor: WidgetStateProperty.all(couleur)),
            onPressed: () => _toucher(a, valider),
            icon: icone,
            label: Text(texte))
        : OutlinedButton.icon(
            key: cle,
            style: style.copyWith(
                foregroundColor: WidgetStateProperty.all(couleur), side: WidgetStateProperty.all(BorderSide(color: couleur))),
            onPressed: () => _toucher(a, valider),
            icon: icone,
            label: Text(texte));
  }

  Widget _carteTraitee(AbsenceRh a) {
    final (ton, bande) = switch (a.statut) {
      StatutAbsence.valide => (Ton.vert, Charte.vert),
      StatutAbsence.refuse => (Ton.rouge, Charte.rouge),
      _ => (Ton.gris, Charte.gris),
    };
    final decision = [
      if (a.decideLe.isNotEmpty) 'le ${_dateHeure(a.decideLe)}',
      if (a.decidePar.isNotEmpty) 'par ${a.decidePar}',
    ].join(' ');
    return CarteBande(
      key: Key('rh_traitee_${a.id}'),
      bande: bande,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ..._lignesCommunes(a),
        const SizedBox(height: 4),
        Row(children: [
          Etiquette(a.statut.libelle, ton: ton),
          const SizedBox(width: 8),
          if (decision.isNotEmpty) Expanded(child: Text(decision, style: const TextStyle(fontSize: 12.5, color: Charte.gris))),
        ]),
      ]),
    );
  }

  /// « 2026-12-01 09:14 » → « 01/12/2026 à 09:14 » (texte du serveur gardé s'il est d'une autre forme).
  static String _dateHeure(String s) {
    final d = DateTime.tryParse(s.replaceFirst(' ', 'T'));
    if (d == null) return s;
    return s.length > 10 ? DateFormat("dd/MM/yyyy 'à' HH:mm").format(d) : DateFormat('dd/MM/yyyy').format(d);
  }
}

class _RouteAbsente extends StatelessWidget {
  final VoidCallback reessayer;
  const _RouteAbsente({required this.reessayer});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          const Encadre(
            titre: TextesRh.titreAbsente,
            texte: TextesRh.routeAbsente,
            icone: Icons.update,
            avertissement: true,
            cleTitre: Key('rh_route_absente'),
          ),
          const SizedBox(height: 12),
          Center(
            child: OutlinedButton.icon(
              key: const Key('bouton_reessayer'),
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: reessayer,
              icon: const Icon(Icons.refresh),
              label: const Text('Réessayer'),
            ),
          ),
        ]),
      );
}
