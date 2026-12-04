// 3.20.0 — « Ressources humaines » : lecture des congés et absences (format de RhServiceImpl.absences), libellés,
// périodes, durées, tri des demandes, droits appris pendant la session, données fictives du faux serveur.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_app/nouvelle_interface/icones_illustrees.dart';
import 'package:prestige_app/nouvelle_interface/menus.dart';
import 'package:prestige_app/nouvelle_interface/vague4/ressources_humaines_vague4.dart';
import 'package:prestige_app/presences/conges_modeles.dart';
import 'package:prestige_app/presences/droits_rh.dart';
import 'package:prestige_app/services/api_service.dart';

import '../support/donnees_3_20_0.dart';

Map<String, dynamic> ligne([Map<String, dynamic> autres = const {}]) => {
      'id': 'ABS-TEST-1', 'employeId': 'EMP-TEST-1', 'employe': 'EMPLOYE Fictif', 'type': 'CONGE', 'debut': '2026-12-08',
      'fin': '2026-12-12', 'demiJournee': '', 'motif': 'Congé annuel', 'statut': 'DEMANDE', 'demandeLe': '2026-12-01 09:14',
      'demandePar': 'RESPONSABLE Fictif', 'decidePar': '', 'decideLe': '', 'jours': 5, ...autres,
    };

void main() {
  tearDown(DroitsRh.reinitialiser);

  group('AbsenceRh : lecture tolérante du format du serveur', () {
    test('ligne complète', () {
      final a = AbsenceRh.fromJson(ligne());
      expect(a.id, 'ABS-TEST-1');
      expect(a.statut, StatutAbsence.demande);
      expect(a.enAttente, isTrue);
      expect(a.decidable, isTrue);
      expect(a.debut, DateTime(2026, 12, 8));
      expect(a.fin, DateTime(2026, 12, 12));
      expect(a.periodeLisible, 'du 08/12/2026 au 12/12/2026');
      expect(a.dureeLisible, '5 jours');
      expect(a.couvre(DateTime(2026, 12, 10, 15)), isTrue);
      expect(a.couvre(DateTime(2026, 12, 13)), isFalse);
    });

    test('demi-journée, jour seul, durées', () {
      final a = AbsenceRh.fromJson(ligne({'debut': '2026-12-08', 'fin': '2026-12-08', 'demiJournee': 'APRES_MIDI', 'jours': 0.5}));
      expect(a.periodeLisible, 'le 08/12/2026 (après-midi)');
      expect(a.dureeLisible, '½ journée');
      expect(AbsenceRh.fromJson(ligne({'jours': 1})).dureeLisible, '1 jour');
      expect(AbsenceRh.fromJson(ligne({'jours': '2'})).dureeLisible, '2 jours');
      expect(AbsenceRh.fromJson(ligne({'jours': 1.5})).dureeLisible, '1,5 jour');
      expect(AbsenceRh.fromJson(ligne({'jours': null})).dureeLisible, '');
    });

    test('champs absents ou de forme inattendue : jamais d\'exception, jamais décidable sans identifiant', () {
      final a = AbsenceRh.fromJson(<String, dynamic>{'statut': 'DEMANDE', 'debut': 12, 'fin': 'n/a', 'jours': 'x'});
      expect(a.id, '');
      expect(a.decidable, isFalse);
      expect(a.nomAffiche, 'Employé sans nom');
      expect(a.periodeLisible, 'dates inconnues');
      expect(a.dureeLisible, '');
      expect(a.couvre(DateTime(2026, 12, 8)), isFalse);
      expect(AbsenceRh.fromJson(<String, dynamic>{}).statut, StatutAbsence.autre);
      expect(AbsenceRh.fromJson(ligne({'statut': 'valide'})).statut, StatutAbsence.valide, reason: 'casse ignorée');
      expect(AbsenceRh.fromJson(ligne({'statut': 'VALIDE'})).decidable, isFalse);
    });

    test('libellés : types et statuts du web (RhManager.js)', () {
      expect([for (final t in ['CONGE', 'PERMISSION', 'REPOS', 'MALADIE', 'AUTRE']) typeAbsenceLisible(t)],
          ['Congé', 'Permission', 'Repos', 'Maladie', 'Autre']);
      expect(typeAbsenceLisible(''), 'Absence');
      expect(typeAbsenceLisible('FORMATION_X'), 'Formation x');
      expect([for (final s in StatutAbsence.values) s.libelle], ['À valider', 'Validée', 'Refusée', 'Statut inconnu']);
      expect(demiJourneeLisible('MATIN'), 'matin');
      expect(demiJourneeLisible('APRES_MIDI'), 'après-midi');
    });
  });

  group('CongesAbsences : tri et compteurs', () {
    test('en attente : les plus anciennes demandées d\'abord ; traitées : les plus récentes d\'abord', () {
      final c = CongesAbsences.de([
        AbsenceRh.fromJson(ligne({'id': 'B', 'demandeLe': '2026-12-02 08:00'})),
        AbsenceRh.fromJson(ligne({'id': 'A', 'demandeLe': '2026-11-30 08:00'})),
        AbsenceRh.fromJson(ligne({'id': 'V1', 'statut': 'VALIDE', 'debut': '2026-11-02', 'fin': '2026-11-03'})),
        AbsenceRh.fromJson(ligne({'id': 'V2', 'statut': 'VALIDE', 'debut': '2026-12-02', 'fin': '2026-12-10'})),
        AbsenceRh.fromJson(ligne({'id': 'R', 'statut': 'REFUSE', 'debut': '2026-11-20', 'fin': '2026-11-20'})),
      ]);
      expect(c.enAttente.map((a) => a.id), ['A', 'B']);
      expect(c.traitees.map((a) => a.id), ['V2', 'R', 'V1']);
      expect(c.validees, 2);
      expect(c.refusees, 1);
      expect(c.absentsLe(DateTime(2026, 12, 5)), 1);
    });
  });

  group('Droits RH de la session', () {
    test('appris, puis oubliés', () {
      expect(DroitsRh.gerer.value, isNull);
      DroitsRh.noterAcces(true);
      expect(DroitsRh.gerer.value, isTrue);
      DroitsRh.valider = true;
      DroitsRh.noterAcces(false);
      expect(DroitsRh.valider, isFalse, reason: 'sans P_SM_RH, aucune validation');
      DroitsRh.reinitialiser();
      expect(DroitsRh.gerer.value, isNull);
      expect(DroitsRh.valider, isNull);
    });

    test('route absente : 404 de Prestige seulement (pas un serveur non déployé)', () {
      expect(routeRhAbsente(const ApiLoadException('x', nature: NatureErreur.refus, code: 404)), isTrue);
      expect(routeRhAbsente(const ApiLoadException.nonDeploye(404)), isFalse);
      expect(routeRhAbsente(const ApiLoadException('x', nature: NatureErreur.serveur, code: 500)), isFalse);
      expect(routeRhAbsente(Exception('x')), isFalse);
    });

    test('menu « Ressources humaines » : famille Équipe, icône illustrée existante, aucun profil réservé', () {
      final m = menusModules.singleWhere((m) => m.titre == TextesRh.titreMenu);
      expect(m.droitRh, isTrue);
      expect(m.responsables, isFalse);
      expect(m.famille, Famille.equipe);
      expect(illustrationsMenus[TextesRh.titreMenu], 'equipe');
      expect(m.ecran(), isA<RessourcesHumainesScreen>());
    });
  });

  group('Données fictives (faux serveur, démonstration)', () {
    final maintenant = DateTime(2026, 12, 15, 10);

    test('filtres du serveur : chevauchement de la période et statut', () {
      final mois = Donnees3200.absences('2026-12-01', '2026-12-31', null, maintenant: maintenant);
      expect(mois['total'], 5);
      final attente = Donnees3200.absences('2025-12-15', '2027-12-15', 'DEMANDE', maintenant: maintenant);
      expect([for (final a in attente['data'] as List) (a as Map)['id']], Donnees3200.enAttente);
      expect(Donnees3200.absences('2026-10-01', '2026-10-31', null, maintenant: maintenant)['total'], 0);
    });

    test('décision : VALIDE / REFUSE, sinon refus « Décision inconnue. »', () {
      expect(Donnees3200.decision('VALIDE'), {'success': true, 'message': 'Absence validée.'});
      expect(Donnees3200.decision('refuse'), {'success': true, 'message': 'Absence refusée.'});
      expect(Donnees3200.decision('X')['success'], isFalse);
    });

    test('aucun nom réel : employés et responsables « fictifs »', () {
      for (final a in Donnees3200.toutes(maintenant)) {
        for (final k in ['employe', 'demandePar', 'decidePar']) {
          final v = '${a[k]}';
          if (v.isNotEmpty) expect(v.toUpperCase(), contains('FICTI'), reason: '$k : $v');
        }
      }
    });
  });
}
