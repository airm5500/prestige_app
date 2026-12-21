// 3.22.0 — outils des tests du point de caisse : notifications et réveils SIMULÉS (aucun greffon natif dans
// `flutter test`), données de caisse FICTIVES, téléphone configuré pour viser le faux serveur avec une session.
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:prestige_app/notifications/alarmes_arriere_plan.dart';
import 'package:prestige_app/notifications/notifications_telephone.dart';
import 'package:prestige_app/notifications/ouverture_notifications.dart';
import 'package:prestige_app/plateforme/capacites.dart';
import 'package:prestige_app/point_caisse/point_caisse.dart';
import 'package:prestige_app/point_caisse/recuperation_point_caisse.dart';
import 'package:prestige_app/point_caisse/reglages_point_caisse.dart';
import 'package:prestige_app/services/stockage_securise.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'faux_serveur_prestige.dart';

/// Notifications du téléphone simulées (tout est noté).
class FaussePlateformeNotifications implements PlateformeNotifications {
  final affichees = <NotificationLocale>[];
  final planifiees = <String, Map<String, Object>>{};
  final prefixesAnnules = <String>[];
  final annulees = <int>[];
  final journal = <String>[];
  bool autorise = true;
  bool accorderALaDemande = true;
  bool exactes = true;
  bool afficherReussit = true;
  int demandesAutorisation = 0;
  int ouverturesReglageAlarmes = 0;
  int eveils = 0;
  int relachements = 0;
  String? lancement;
  void Function(String)? toucher;

  @override
  Future<bool> afficher(NotificationLocale n) async {
    journal.add('afficher');
    if (!afficherReussit) return false;
    affichees.add(n);
    return true;
  }

  @override
  Future<void> annuler(int id) async => annulees.add(id);

  @override
  Future<bool> planifierQuotidienne(
      {required String id, required int heure, required int minute, required String titre, required String texte, required String charge}) async {
    planifiees[id] = {'heure': heure, 'minute': minute, 'titre': titre, 'texte': texte, 'charge': charge};
    return true;
  }

  @override
  Future<void> annulerPlanifiees(String prefixe) async {
    prefixesAnnules.add(prefixe);
    planifiees.removeWhere((k, _) => k.startsWith(prefixe));
  }

  @override
  Future<bool> autoriser() async {
    demandesAutorisation++;
    if (accorderALaDemande) autorise = true;
    return autorise;
  }

  @override
  Future<bool> autorisees() async => autorise;

  @override
  Future<bool> alarmesExactes() async => exactes;

  @override
  Future<bool> ouvrirReglageAlarmes() async {
    ouverturesReglageAlarmes++;
    return true;
  }

  @override
  Future<void> garderEveille(Duration duree) async {
    journal.add('eveil');
    eveils++;
  }

  @override
  Future<void> relacher() async {
    journal.add('relacher');
    relachements++;
  }

  @override
  Future<String?> chargeLancement() async {
    final c = lancement;
    lancement = null;
    return c;
  }

  @override
  set surToucher(void Function(String charge)? f) => toucher = f;

  int get appels => affichees.length + planifiees.length + prefixesAnnules.length + annulees.length + demandesAutorisation + eveils;
}

/// Un réveil programmé.
class ReveilProgramme {
  final DateTime quand;
  final bool exacte;
  final Map<String, dynamic> parametres;
  final ReveilArrierePlan reveil;
  const ReveilProgramme(this.quand, this.exacte, this.parametres, this.reveil);
}

/// Réveils Android simulés.
class FaussesAlarmes implements AlarmesArrierePlan {
  final programmes = <int, ReveilProgramme>{};
  final annulees = <int>[];
  final journal = <String>[];
  int initialisations = 0;

  @override
  Future<bool> initialiser() async {
    initialisations++;
    return true;
  }

  @override
  Future<bool> programmer(int id, DateTime quand, ReveilArrierePlan reveil, {required bool exacte, Map<String, dynamic> parametres = const {}}) async {
    journal.add('programmer $id');
    programmes[id] = ReveilProgramme(quand, exacte, parametres, reveil);
    return true;
  }

  @override
  Future<bool> annuler(int id) async {
    annulees.add(id);
    programmes.remove(id);
    return true;
  }

  int get appels => initialisations + programmes.length + annulees.length;
}

late FaussePlateformeNotifications plateforme;
late FaussesAlarmes alarmes;

/// Branche les simulations ; [systeme] : Android (défaut) ou iOS.
void simulerTelephone({SystemeAppareil systeme = SystemeAppareil.android}) {
  plateforme = FaussePlateformeNotifications();
  alarmes = FaussesAlarmes();
  NotificationsTelephone.plateforme = plateforme;
  AlarmesArrierePlan.instance = alarmes;
  Capacites.forcees = Capacites(systeme);
  OuvertureNotifications.reinitialiser();
  PointCaisse.reinitialiser();
}

/// Remet tout en place (tearDown).
void oublierSimulation() {
  NotificationsTelephone.reinitialiser();
  AlarmesArrierePlan.reinitialiser();
  Capacites.forcees = null;
  OuvertureNotifications.reinitialiser();
  PointCaisse.reinitialiser();
  PointCaisse.horloge = DateTime.now;
  RecuperationPointCaisse.delai = const Duration(seconds: 20);
  CookieSecurise.instance = CookieSecurise.creer();
}

/// Cookie de session fictif.
const cookieFictif = 'JSESSIONID=session-fictive-point-caisse';

/// Téléphone configuré pour [serveur] (préférences), avec ou sans session, et des réglages du point de caisse.
void telephonePointCaisse(FauxServeurPrestige serveur,
    {String? cookie = cookieFictif, ReglagesPointCaisse? reglages, bool accepterSession = true, Map<String, Object> autres = const {}}) {
  SharedPreferences.setMockInitialValues(serveur.preferencesApp(autres: {
    if (reglages != null) ReglagesPointCaisse.cle: jsonEncode(reglages.versJson()),
    ...autres,
  }));
  FlutterSecureStorage.setMockInitialValues({if (cookie != null) CookieSecurise.cleSure: cookie});
  CookieSecurise.instance = CookieSecurise.creer();
  if (cookie != null && accepterSession) serveur.accepterSession(cookie);
}

/// Récap de caisse fictif (montants formatés par le serveur), avec ou sans ligne « Nombre de ventes ».
Map<String, Object?> ticketZFictif({String vnoVo = '1 234 500', String esp = '980 000', int? ventes, bool sansVnoVo = false}) => {
      'success': true,
      'data': {
        'datas': [
          {
            'user': 'CAISSIER FICTIF 1',
            'modePaymentAmounts': [
              {'modeLibelle': 'Espèces', 'montant': esp},
            ],
            'totaux': [
              {'modeLibelle': 'Total encaissé', 'montant': esp},
            ],
          },
        ],
        'totaux': [
          {'modeLibelle': 'TOTAL ESP', 'montant': esp},
          {'modeLibelle': 'TOTAL OM', 'montant': '254 500'},
          if (!sansVnoVo) {'modeLibelle': 'TOTAL (VNO/VO)', 'montant': vnoVo},
          if (ventes != null) {'modeLibelle': 'Nombre de ventes', 'montant': '$ventes'},
        ],
      },
    };

/// Chiffres fictifs reconnaissables (pour vérifier qu'ils n'apparaissent dans aucun journal).
const montantsFictifs = ['1 234 500', '980 000', '254 500', '1234500', '980000'];
