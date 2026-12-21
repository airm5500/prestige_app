// 3.21.0 — outils des tests de la messagerie : application réelle (thème, providers) avec un écran hôte, faux
// serveur Prestige + messagerie fictive (faux_messagerie.dart), client HTTP en mémoire (horloge simulée), veille de
// la messagerie démarrée comme après une connexion.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_app/messagerie/messagerie.dart';
import 'package:prestige_app/messagerie/veille_messagerie.dart';
import 'package:prestige_app/models/user_model.dart';
import 'package:prestige_app/nouvelle_interface/vague1/profil_acces.dart';
import 'package:prestige_app/providers/ip_config_provider.dart';
import 'package:prestige_app/services/api_service.dart';
import 'package:prestige_app/services/journal_app.dart';
import 'package:prestige_app/utils/constants.dart';
import 'package:provider/provider.dart';

import 'application.dart';
import 'cas_affichage.dart';
import 'donnees_fictives.dart';
import 'faux_messagerie.dart';
import 'faux_serveur_prestige.dart';

Finder cle(String k) => find.byKey(Key(k));

Future<void> pomper(WidgetTester tester, [int fois = 10]) async {
  for (var i = 0; i < fois; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Téléphone de [largeur] × [hauteur] dp ([echelle] : taille du texte).
void ecran(WidgetTester tester, {double largeur = 411, double hauteur = 891, double echelle = 1.0}) {
  tester.view.devicePixelRatio = 2.625;
  tester.view.physicalSize = Size(largeur * 2.625, hauteur * 2.625);
  tester.platformDispatcher.textScaleFactorTestValue = echelle;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// Monte l'application (écran hôte vide) contre [serveur], puis démarre la veille de la messagerie (profil,
/// première interrogation). Renvoie quand le profil a répondu.
Future<void> monterMessagerie(WidgetTester tester, FauxServeurPrestige serveur, {bool demarrer = true, bool journal = false}) async {
  preparerTelephone(serveur, nouvelle: true, autres: {
    AppConstants.userDataKey: jsonEncode({...DonneesFictives.utilisateur(), 'role': {'code': 'PHARMACIEN', 'libelle': 'Pharmacien'}}),
  });
  JournalApp.actif = journal;
  ApiService.client = serveur.clientMemoire();
  ProfilAcces.utilisateur.value = AppUser.fromJson({...DonneesFictives.utilisateur()});
  Messagerie.instance.oublier();
  await pomper(tester, 2);
  await ecranConnecte(() => const Scaffold(body: SizedBox(key: Key('hote'))))(tester, serveur);
  final ip = Provider.of<IpConfigProvider>(tester.element(cle('hote')), listen: false);
  await tester.runAsync(ip.loadSettings);
  serveur.oublierRequetes();
  if (!demarrer) return;
  ouvrir(tester, (_) => const VeilleMessagerie(child: Scaffold(body: Center(child: Text('Accueil fictif', key: Key('accueil_fictif'))))));
  await pomper(tester, 5);
  for (var i = 0; i < 30 && Messagerie.instance.disponible.value == null; i++) {
    await pomper(tester, 1);
  }
  await pomper(tester, 3);
}

/// Ouvre [ecran] par-dessus l'écran affiché.
void ouvrir(WidgetTester tester, WidgetBuilder ecran) {
  final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
  nav.push(MaterialPageRoute(builder: ecran));
}

/// Fin de test : démonte (minuteries arrêtées), oublie la session.
Future<void> demonter(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 7));
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(minutes: 2));
  ProfilAcces.utilisateur.value = null;
  Messagerie.instance.oublier();
  await pomper(tester, 2);
}

/// Conversation fictive chargée : [n] messages alternés entre moi et [avec] (dont [nonLus] reçus non lus à la fin).
void remplirFil(FauxMessagerie fm, String avec, int n, {int nonLus = 0, DateTime? debut}) {
  final t0 = debut ?? DateTime(2026, 12, 20, 8);
  for (var i = 0; i < n; i++) {
    final recu = i.isEven;
    final le = t0.add(Duration(minutes: i));
    final r = fm.envoyerComme(recu ? avec : fm.moi, recu ? 'u:${fm.moi}' : 'u:$avec', 'Message fictif numéro $i', le: le);
    expect(r['success'], isTrue);
  }
  // Tout lu, sauf les [nonLus] derniers reçus.
  final recus = [for (final d in fm.dests) if (d.dest == fm.moi && fm.message(d.message).expediteur == avec) d];
  for (var i = 0; i < recus.length - nonLus; i++) {
    recus[i].lu = t0;
  }
}
