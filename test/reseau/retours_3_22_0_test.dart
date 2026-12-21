// RÉSEAU — point de caisse (3.22.0) en arrière-plan, faux serveur en HTTP RÉEL (données FICTIVES ; notifications et
// réveils simulés) :
//  - serveur lent mais dans le délai : chiffres ; trop lent, sans réponse, réponse tronquée, connexion coupée, serveur
//    arrêté, adresse injoignable : annonce SANS montant, en un temps borné (délai de la lecture), réveil suivant
//    programmé quand même, réveil du téléphone relâché ;
//  - le délai de la lecture est borné (20 s par défaut, réveil gardé 30 s au plus).
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_app/point_caisse/point_caisse.dart';
import 'package:prestige_app/point_caisse/recuperation_point_caisse.dart';
import 'package:prestige_app/point_caisse/reglages_point_caisse.dart';

import '../support/application.dart';
import '../support/faux_serveur_prestige.dart';
import '../support/point_caisse_tests.dart';

final serveur = FauxServeurPrestige();

const actif = ReglagesPointCaisse(actif: true, heures: [HeurePoint(12, 0)]);

Future<void> reveil() => PointCaisse.executer(PointCaisse.idBase, PointCaisse.parametres(const HeurePoint(12, 0), DateTime(2026, 12, 21, 12)));

void main() {
  setUp(() async {
    await serveur.demarrer();
    serveur
      ..installerRoutesParDefaut()
      ..controlerSession = true
      ..oublierRequetes();
    utiliserReseauReel();
    simulerTelephone();
    PointCaisse.horloge = () => DateTime(2026, 12, 21, 12, 0, 4);
    RecuperationPointCaisse.delai = const Duration(milliseconds: 600);
  });
  tearDown(() async {
    restaurerClient();
    await serveur.arreter();
    oublierSimulation();
  });

  void annonceSansMontant() {
    final n = plateforme.affichees.single;
    expect((n.titre, n.texte, n.prive), ('Point de caisse de 12 h', 'Touchez pour voir', false));
    expect(alarmes.programmes[PointCaisse.idBase]!.quand, DateTime(2026, 12, 22, 12), reason: 'réveil suivant quand même');
    expect(plateforme.relachements, 1, reason: 'réveil du téléphone relâché');
  }

  test('délais bornés : lecture 20 s, réveil gardé 30 s (greffon : 60 s au plus)', () {
    oublierSimulation();
    expect(RecuperationPointCaisse.delai, const Duration(seconds: 20));
    expect(PointCaisse.dureeEveil, const Duration(seconds: 30));
  });

  test('serveur lent mais dans le délai : chiffres', () async {
    RecuperationPointCaisse.delai = const Duration(seconds: 5);
    serveur.quand('/caisse/fetch-tickez', ReponseFausse.json(ticketZFictif()).apres(const Duration(milliseconds: 300)), methode: 'POST');
    telephonePointCaisse(serveur, reglages: actif);
    await reveil();
    expect(plateforme.affichees.single.texte, '1 234 500 F');
  });

  for (final (nom, reponse) in [
    ('serveur trop lent', ReponseFausse.json(ticketZFictif()).apres(const Duration(seconds: 3))),
    ('aucune réponse', ReponseFausse.sansReponse()),
    ('réponse tronquée', ReponseFausse.tronquee('{"success":true,"data":{"datas":[],"totaux":[{"modeLibelle":"TOTAL (VNO/VO)","montant":"1 2')),
    ('connexion coupée', ReponseFausse.coupee()),
  ]) {
    test('$nom : annonce sans montant, en un temps borné', () async {
      serveur.quand('/caisse/fetch-tickez', reponse, methode: 'POST');
      telephonePointCaisse(serveur, reglages: actif);
      final sw = Stopwatch()..start();
      await reveil();
      sw.stop();
      annonceSansMontant();
      expect(sw.elapsed, lessThan(const Duration(seconds: 3)));
    });
  }

  test('serveur arrêté (connexion refusée) : annonce sans montant', () async {
    telephonePointCaisse(serveur, reglages: actif);
    await serveur.arreter();
    await reveil();
    annonceSansMontant();
  });

  test('adresse injoignable (aucune machine ne répond) : annonce sans montant après le délai', () async {
    telephonePointCaisse(serveur, reglages: actif, autres: {'local_ip': '192.0.2.1'});
    final sw = Stopwatch()..start();
    await reveil();
    sw.stop();
    annonceSansMontant();
    expect(sw.elapsed, lessThan(const Duration(seconds: 3)));
  });

  test('session refusée pendant la nuit (sessions du serveur expirées) : annonce sans montant, aucune reconnexion', () async {
    serveur.quand('/caisse/fetch-tickez', ReponseFausse.json(ticketZFictif()), methode: 'POST');
    telephonePointCaisse(serveur, reglages: actif);
    serveur.expirerSessions();
    await reveil();
    annonceSansMontant();
    expect(serveur.recues('/user/auth'), isEmpty);
  });
}
