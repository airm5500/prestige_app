// lib/notifications/ouverture_notifications.dart
// 3.22.0 — OUVERTURE AU TOUCHER d'une notification (Android comme iOS) : la notification porte une « charge » (ex.
// « recap_caisse ») ; toucher la notification ouvre l'écran correspondant, APRÈS CONNEXION si besoin :
//  - application fermée : la charge est lue au lancement ([OuvertureNotifications.initialiser]) ;
//  - application ouverte : le greffon la transmet (« touchee ») ;
//  - la destination reste EN ATTENTE ([OuvertureNotifications.enAttente]) tant que personne n'est connecté (écran de
//    connexion, configuration, licence, démonstration) ; [OuvreurNotifications], posé autour de l'accueil d'une vraie
//    session (main.dart), l'ouvre dès que possible, une seule fois.
// Brique commune : d'autres destinations (messagerie) s'ajouteront à [OuvertureNotifications.destinations].
import 'package:flutter/material.dart';

import '../interface_version.dart';
import '../nouvelle_interface/modules/recap_caisse_nouveau.dart';
import '../screens/recap_caisse_screen.dart';
import 'notifications_telephone.dart';

class OuvertureNotifications {
  OuvertureNotifications._();

  /// Charge du point de caisse : ouvre le récap de caisse.
  static const recapCaisse = 'recap_caisse';

  /// Destinations connues : charge → écran (selon l'interface choisie).
  static final destinations = <String, Widget Function(bool nouvelle)>{
    recapCaisse: (nouvelle) => nouvelle ? const RecapCaisseNouveau() : const RecapCaisseScreen(),
  };

  /// Destination demandée par un toucher, pas encore ouverte.
  static final enAttente = ValueNotifier<String?>(null);

  static bool _initialise = false;

  /// Au lancement : écoute les touchers et lit la notification qui a ouvert l'application. N'échoue jamais.
  static Future<void> initialiser() async {
    if (_initialise) return;
    _initialise = true;
    try {
      final p = NotificationsTelephone.plateforme;
      p.surToucher = demander;
      final charge = await p.chargeLancement();
      if (charge != null) demander(charge);
    } catch (_) {}
  }

  /// Toucher reçu : la destination (si elle est connue) attend d'être ouverte.
  static void demander(String charge) {
    if (destinations.containsKey(charge)) enAttente.value = charge;
  }

  @visibleForTesting
  static void reinitialiser() {
    _initialise = false;
    enAttente.value = null;
  }
}

/// Ouvre la destination en attente par-dessus l'accueil d'une session ouverte (une seule fois).
class OuvreurNotifications extends StatefulWidget {
  final Widget child;
  const OuvreurNotifications({super.key, required this.child});

  @override
  State<OuvreurNotifications> createState() => _OuvreurNotificationsState();
}

class _OuvreurNotificationsState extends State<OuvreurNotifications> {
  @override
  void initState() {
    super.initState();
    OuvertureNotifications.enAttente.addListener(_planifier);
    _planifier();
  }

  @override
  void dispose() {
    OuvertureNotifications.enAttente.removeListener(_planifier);
    super.dispose();
  }

  void _planifier() {
    if (OuvertureNotifications.enAttente.value == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _ouvrir());
  }

  void _ouvrir() {
    final charge = OuvertureNotifications.enAttente.value;
    if (!mounted || charge == null) return;
    final ecran = OuvertureNotifications.destinations[charge];
    OuvertureNotifications.enAttente.value = null;
    if (ecran == null) return;
    final nouvelle = InterfaceVersion.nouvelle(context);
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => ecran(nouvelle)));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
