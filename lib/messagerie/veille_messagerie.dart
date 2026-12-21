// lib/messagerie/veille_messagerie.dart
// 3.21.0 — veille de la messagerie pendant la session (autour de l'accueil, AuthWrapper) :
//  - lit le profil après la connexion, puis interroge toutes les 15 s tant que l'application est au PREMIER PLAN, et
//    tout de suite au retour au premier plan ; rien en arrière-plan (alerte application fermée : hors de ce lot) ;
//  - montre les bandeaux des nouveaux messages par-dessus tous les écrans (couche du navigateur), sans prendre le
//    focus : une saisie (recherche, code-barres) continue ; 3 bandeaux au plus, puis « + n nouveaux messages » ;
//    chacun dure `duree` secondes (0 = jusqu'à sa fermeture) ; touché, il ouvre le fil du collègue.
// Les minuteries appartiennent à ce widget : elles s'arrêtent avec lui (déconnexion).
import 'dart:async';

import 'package:flutter/material.dart';

import '../nouvelle_interface/charte.dart';
import 'conversations_screen.dart';
import 'fil_screen.dart';
import 'messagerie.dart';

class VeilleMessagerie extends StatefulWidget {
  final Widget child;
  const VeilleMessagerie({super.key, required this.child});

  @override
  State<VeilleMessagerie> createState() => _VeilleMessagerieState();
}

class _VeilleMessagerieState extends State<VeilleMessagerie> with WidgetsBindingObserver {
  final _m = Messagerie.instance;
  Timer? _minuterie;
  OverlayEntry? _couche;
  bool _premierPlan = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final etat = WidgetsBinding.instance.lifecycleState;
    _premierPlan = etat == null || etat == AppLifecycleState.resumed || etat == AppLifecycleState.inactive;
    _m.disponible.addListener(_planifier);
    _m.alertes.addListener(_surAlertes);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_premierPlan) _m.demarrer(context);
      _planifier();
      _surAlertes();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _m.disponible.removeListener(_planifier);
    _m.alertes.removeListener(_surAlertes);
    _minuterie?.cancel();
    _couche?.remove();
    _couche = null;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final avant = _premierPlan;
    _premierPlan = state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;
    if (_premierPlan && !avant && mounted) {
      // Retour au premier plan : interrogation immédiate (ou profil, s'il n'avait pas pu être lu).
      _m.interroger(context);
    }
    _planifier();
  }

  void _planifier() {
    final actif = _premierPlan && _m.disponible.value == true && mounted;
    if (!actif) {
      _minuterie?.cancel();
      _minuterie = null;
      return;
    }
    _minuterie ??= Timer.periodic(Messagerie.intervalle, (_) {
      if (mounted) _m.interroger(context);
    });
  }

  void _surAlertes() {
    if (!mounted) return;
    final vide = _m.alertes.value.isEmpty;
    if (vide) {
      _couche?.remove();
      _couche = null;
    } else if (_couche == null) {
      final overlay = Overlay.maybeOf(context);
      if (overlay == null) return;
      _couche = OverlayEntry(builder: (_) => const BandeauxMessages());
      overlay.insert(_couche!);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Bandeaux des nouveaux messages (haut de l'écran).
class BandeauxMessages extends StatelessWidget {
  const BandeauxMessages({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<List<AlerteMessage>>(
        valueListenable: Messagerie.instance.alertes,
        builder: (context, alertes, _) {
          if (alertes.isEmpty) return const SizedBox.shrink();
          final vues = alertes.take(Messagerie.bandeauxMax).toList();
          final enPlus = alertes.skip(Messagerie.bandeauxMax).fold<int>(0, (n, a) => n + a.nombre);
          return Positioned(
            top: 0,
            left: 0,
            right: 0,
            // Ne prend jamais le focus : la saisie en cours (recherche, code-barres) continue.
            child: ExcludeFocus(
              child: SafeArea(
                bottom: false,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        for (final a in vues) _Bandeau(key: ValueKey('bandeau_${a.id}'), alerte: a),
                        if (enPlus > 0) _BandeauEnPlus(nombre: enPlus),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
}

/// Ouvre le fil de [avec] depuis un bandeau.
void ouvrirFilDepuisBandeau(BuildContext context, AlerteMessage a) {
  Messagerie.instance.retirerAlertesDe(a.avec);
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => FilScreen.collegue(avec: a.avec, nom: a.nom)));
}

class _Bandeau extends StatefulWidget {
  final AlerteMessage alerte;
  const _Bandeau({super.key, required this.alerte});

  @override
  State<_Bandeau> createState() => _BandeauState();
}

class _BandeauState extends State<_Bandeau> {
  Timer? _fin;

  @override
  void initState() {
    super.initState();
    final d = Messagerie.instance.duree;
    // 0 : le bandeau reste jusqu'à ce qu'on le ferme (ou le touche).
    if (d > 0) _fin = Timer(Duration(seconds: d), () => Messagerie.instance.retirerAlerte(widget.alerte.id));
  }

  @override
  void dispose() {
    _fin?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.alerte;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Semantics(
        container: true,
        liveRegion: true,
        label: 'Nouveau message de ${a.nom}',
        child: Material(
          color: Charte.navy,
          elevation: 6,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: Key('bandeau_message_${a.avec}'),
            canRequestFocus: false,
            onTap: () => ouvrirFilDepuisBandeau(context, a),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Row(children: [
                const SizedBox(width: 12),
                const Icon(Icons.chat_bubble_outline, color: Charte.blanc),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(a.nom,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Charte.blanc, fontWeight: FontWeight.bold, fontSize: 15)),
                      Text(a.ligne,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Charte.enteteGris, fontSize: 14)),
                    ]),
                  ),
                ),
                IconButton(
                  key: Key('bandeau_fermer_${a.avec}'),
                  tooltip: 'Fermer',
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  icon: const Icon(Icons.close, color: Charte.blanc),
                  onPressed: () => Messagerie.instance.retirerAlerte(a.id),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _BandeauEnPlus extends StatelessWidget {
  final int nombre;
  const _BandeauEnPlus({required this.nombre});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Material(
          color: Charte.navy2,
          elevation: 6,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: const Key('bandeau_en_plus'),
            canRequestFocus: false,
            onTap: () {
              Messagerie.instance.viderAlertes();
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ConversationsScreen()));
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Center(
                child: Text('+ $nombre nouveau${nombre > 1 ? 'x' : ''} message${nombre > 1 ? 's' : ''}',
                    style: const TextStyle(color: Charte.blanc, fontWeight: FontWeight.w600, fontSize: 14)),
              ),
            ),
          ),
        ),
      );
}
