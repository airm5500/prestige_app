// lib/point_caisse/reglages_point_caisse_screen.dart
// 3.22.0 — Réglages du « point de caisse » (ouverts depuis les Réglages de la nouvelle interface et depuis la
// Configuration de l'ancienne) : activer / désactiver (désactivé par défaut), heures (ajout, retrait), « Afficher le
// montant sur l'écran verrouillé » (désactivé par défaut, Android), état des autorisations (notifications ; Android 12+ :
// « Alarmes et rappels » pour l'heure exacte, avec le lien vers le réglage du téléphone), essai immédiat.
// Chaque changement est enregistré et appliqué tout de suite (point_caisse.dart). Démonstration : lecture seule.
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../demo/mode_demo.dart';
import '../interface_version.dart';
import '../nouvelle_interface/charte.dart';
import '../nouvelle_interface/composants.dart';
import '../notifications/notifications_telephone.dart';
import '../plateforme/capacites.dart';
import 'point_caisse.dart';
import 'reglages_point_caisse.dart';

class TextesReglagesPointCaisse {
  TextesReglagesPointCaisse._();
  static const titre = 'Point de caisse';
  static const sousTitreMenu = 'Notification aux heures choisies';
  static const intro = 'Recevez sur ce téléphone, aux heures choisies, le point de la caisse du jour.';
  static const actif = 'Recevoir le point de caisse';
  static const verrouille = 'Afficher le montant sur l\'écran verrouillé';
  static const verrouilleNon = 'Écran verrouillé : « Point de caisse de 12 h : touchez pour voir » (montant masqué).';
  static const verrouilleOui = 'Le montant est visible sans déverrouiller le téléphone.';
  static const ajouter = 'Ajouter une heure';
  static const aucuneHeure = 'Aucune heure : ajoutez-en une.';
  static const maxAtteint = '12 heures au plus.';
  static const doublon = 'Cette heure est déjà dans la liste.';
  static const bloquees = 'Les notifications de Prestige Pharmacien sont bloquées sur ce téléphone : rien ne s\'affichera.';
  static const autoriser = 'Autoriser les notifications';
  static const exacte = 'Heure exacte : la notification arrive à l\'heure choisie.';
  static const inexacte = 'Heure approximative : la notification peut être décalée de quelques minutes.';
  static const explicationExacte =
      'Pour la recevoir à l\'heure pile, autorisez « Alarmes et rappels » pour Prestige Pharmacien dans les réglages du téléphone.';
  static const ouvrirReglage = 'Ouvrir le réglage';
  static const iphone =
      'Sur iPhone, la notification annonce le point de caisse sans montant (iOS ne permet pas de lire les chiffres à heure fixe) : touchez-la pour voir le récap de caisse, après connexion si besoin.';
  static const session =
      'Les chiffres sont lus avec la session ouverte sur ce téléphone. Si elle a expiré, après une déconnexion, ou si le serveur ne répond pas, la notification annonce le point de caisse sans montant. Toucher la notification ouvre le récap de caisse (après connexion si besoin).';
  static const essai = 'Recevoir un essai maintenant';
  static const essaiEnvoye = 'Essai envoyé : regardez les notifications du téléphone.';
  static const essaiEchec = 'Essai impossible : vérifiez que les notifications sont autorisées.';
}

class ReglagesPointCaisseScreen extends StatefulWidget {
  const ReglagesPointCaisseScreen({super.key});

  @override
  State<ReglagesPointCaisseScreen> createState() => _ReglagesPointCaisseScreenState();
}

class _ReglagesPointCaisseScreenState extends State<ReglagesPointCaisseScreen> with WidgetsBindingObserver {
  ReglagesPointCaisse? _r;
  EtatPointCaisse? _etat;
  bool _essaiEnCours = false;

  bool get _ios => Capacites.actuelles.ios;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _charger();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Retour du réglage du téléphone (notifications, « Alarmes et rappels ») : état relu et réveils replanifiés.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _r != null) _rafraichir();
  }

  Future<void> _charger() async {
    final r = await ReglagesPointCaisse.charger();
    if (!mounted) return;
    setState(() => _r = r);
    await _etatSeul();
  }

  Future<void> _etatSeul() async {
    final p = NotificationsTelephone.plateforme;
    final e = EtatPointCaisse(notificationsAutorisees: await p.autorisees(), exactes: await p.alarmesExactes(), planifiees: 0);
    if (mounted) setState(() => _etat = e);
  }

  Future<void> _rafraichir() async {
    final r = _r;
    if (r == null) return;
    if (!r.actif) return _etatSeul();
    final e = await PointCaisse.synchroniser(reglages: r);
    if (mounted) setState(() => _etat = e);
  }

  bool _refuserDemo() {
    if (!ModeDemo.estActif) return false;
    ModeDemo.refuser();
    return true;
  }

  Future<void> _appliquer(ReglagesPointCaisse nouveaux) async {
    if (_refuserDemo()) return;
    setState(() => _r = nouveaux);
    try {
      await nouveaux.enregistrer();
    } catch (_) {}
    final e = await PointCaisse.synchroniser(reglages: nouveaux);
    if (mounted) setState(() => _etat = e);
  }

  Future<void> _activer(bool actif) async {
    if (_refuserDemo()) return;
    if (actif) await NotificationsTelephone.plateforme.autoriser();
    await _appliquer(_r!.copie(actif: actif));
  }

  void _message(String texte, {Key? key}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(key: key, content: Text(texte), behavior: SnackBarBehavior.floating));
  }

  Future<void> _ajouter() async {
    if (_refuserDemo()) return;
    final r = _r!;
    final choisie = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 12, minute: 0),
      helpText: 'Heure du point de caisse',
      cancelText: 'Annuler',
      confirmText: 'Ajouter',
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    if (choisie == null || !mounted) return;
    final h = HeurePoint(choisie.hour, choisie.minute);
    if (r.heures.contains(h)) {
      _message(TextesReglagesPointCaisse.doublon, key: const Key('point_caisse_doublon'));
      return;
    }
    await _appliquer(r.copie(heures: [...r.heures, h]));
  }

  Future<void> _retirer(HeurePoint h) => _appliquer(_r!.copie(heures: [for (final x in _r!.heures) if (x != h) x]));

  Future<void> _autoriser() async {
    if (_refuserDemo()) return;
    final ok = await NotificationsTelephone.plateforme.autoriser();
    if (!ok) {
      try {
        await openAppSettings();
      } catch (_) {}
    }
    await _rafraichir();
  }

  Future<void> _essai() async {
    if (_refuserDemo() || _essaiEnCours) return;
    setState(() => _essaiEnCours = true);
    final ok = await PointCaisse.essai(_r!);
    if (!mounted) return;
    setState(() => _essaiEnCours = false);
    _message(ok ? TextesReglagesPointCaisse.essaiEnvoye : TextesReglagesPointCaisse.essaiEchec, key: const Key('point_caisse_essai_message'));
  }

  Widget _section(bool nouvelle, String titre, IconData icone, List<Widget> enfants) => nouvelle
      ? CarteSection(titre: titre, icone: icone, padding: const EdgeInsets.fromLTRB(0, 14, 0, 8), enfants: enfants)
      : Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                child: Semantics(header: true, child: Text(titre, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
              ),
              ...enfants,
            ]),
          ),
        );

  Widget _note(String texte, {IconData icone = Icons.info_outline, Color? couleur, Key? key}) => Padding(
        key: key,
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icone, size: 20, color: couleur ?? Charte.grisTexte),
          const SizedBox(width: 8),
          Expanded(child: Text(texte, style: TextStyle(color: couleur ?? Charte.grisTexte, fontSize: 13.5))),
        ]),
      );

  Widget _bouton(String libelle, IconData icone, VoidCallback? action, Key key) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            key: key,
            style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: action,
            icon: Icon(icone),
            label: Text(libelle),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final nouvelle = InterfaceVersion.nouvelle(context);
    final r = _r;
    final e = _etat;
    return Scaffold(
      appBar: AppBar(title: const Text(TextesReglagesPointCaisse.titre)),
      body: r == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 32), children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                      child: Text(TextesReglagesPointCaisse.intro, style: TextStyle(color: nouvelle ? Charte.gris : null, fontSize: 15)),
                    ),
                    _section(nouvelle, 'Notification', Icons.notifications_outlined, [
                      SwitchListTile(
                        key: const Key('point_caisse_actif'),
                        title: const Text(TextesReglagesPointCaisse.actif),
                        subtitle: Text(r.actif ? 'Activé sur ce téléphone' : 'Désactivé'),
                        value: r.actif,
                        onChanged: _activer,
                      ),
                      if (!_ios) ...[
                        const Divider(height: 1),
                        SwitchListTile(
                          key: const Key('point_caisse_verrouille'),
                          title: const Text(TextesReglagesPointCaisse.verrouille),
                          subtitle: Text(r.montantVerrouille ? TextesReglagesPointCaisse.verrouilleOui : TextesReglagesPointCaisse.verrouilleNon),
                          value: r.montantVerrouille,
                          onChanged: (v) => _appliquer(r.copie(montantVerrouille: v)),
                        ),
                      ],
                      if (r.actif && e != null && !e.notificationsAutorisees) ...[
                        _note(TextesReglagesPointCaisse.bloquees, icone: Icons.notifications_off_outlined, couleur: Charte.rougeTexte, key: const Key('point_caisse_bloquees')),
                        _bouton(TextesReglagesPointCaisse.autoriser, Icons.notifications_active_outlined, _autoriser, const Key('point_caisse_autoriser')),
                      ],
                    ]),
                    _section(nouvelle, 'Heures', Icons.schedule, [
                      if (r.heures.isEmpty) _note(TextesReglagesPointCaisse.aucuneHeure, key: const Key('point_caisse_aucune_heure')),
                      for (final h in r.heures)
                        ListTile(
                          key: Key('point_caisse_heure_${h.code}'),
                          leading: const Icon(Icons.access_time),
                          title: Text(h.libelle),
                          trailing: IconButton(
                            key: Key('point_caisse_retirer_${h.code}'),
                            tooltip: 'Retirer ${h.libelle}',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => _retirer(h),
                          ),
                        ),
                      if (r.heures.length >= ReglagesPointCaisse.maxHeures) _note(TextesReglagesPointCaisse.maxAtteint),
                      _bouton(TextesReglagesPointCaisse.ajouter, Icons.add_alarm,
                          r.heures.length >= ReglagesPointCaisse.maxHeures ? null : _ajouter, const Key('point_caisse_ajouter')),
                      if (!_ios && e != null) ...[
                        e.exactes
                            ? _note(TextesReglagesPointCaisse.exacte, icone: Icons.check_circle_outline, key: const Key('point_caisse_exacte'))
                            : _note(TextesReglagesPointCaisse.inexacte, icone: Icons.timelapse, key: const Key('point_caisse_inexacte')),
                        if (!e.exactes) ...[
                          _note(TextesReglagesPointCaisse.explicationExacte),
                          _bouton(TextesReglagesPointCaisse.ouvrirReglage, Icons.alarm_on_outlined, () async {
                            if (_refuserDemo()) return;
                            await NotificationsTelephone.plateforme.ouvrirReglageAlarmes();
                          }, const Key('point_caisse_reglage_alarmes')),
                        ],
                      ],
                    ]),
                    _section(nouvelle, 'Bon à savoir', Icons.lightbulb_outline, [
                      if (_ios) _note(TextesReglagesPointCaisse.iphone, key: const Key('point_caisse_iphone')),
                      if (!_ios) _note(TextesReglagesPointCaisse.session, key: const Key('point_caisse_session')),
                      if (r.actif)
                        _bouton(TextesReglagesPointCaisse.essai, Icons.send_outlined, _essaiEnCours ? null : _essai, const Key('point_caisse_essai')),
                    ]),
                  ]),
                ),
              ),
            ]),
    );
  }
}

/// Entrée « Point de caisse » des réglages (deux interfaces).
class EntreePointCaisse extends StatelessWidget {
  const EntreePointCaisse({super.key});

  @override
  Widget build(BuildContext context) => ListTile(
        key: const Key('reglages_point_caisse'),
        leading: const Icon(Icons.notifications_active_outlined),
        title: const Text(TextesReglagesPointCaisse.titre),
        subtitle: const Text(TextesReglagesPointCaisse.sousTitreMenu),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ReglagesPointCaisseScreen())),
      );
}
