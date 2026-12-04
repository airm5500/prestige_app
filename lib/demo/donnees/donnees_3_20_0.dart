// Données FICTIVES de la 3.20.0 — « Ressources humaines › Congés et absences » : GET /rh/absences?du=&au=[&statut=]
// et POST /rh/absences/{id}/decision?statut=VALIDE|REFUSE, au format du serveur (RhRessource.absences /
// RhServiceImpl.absences, RhServiceImpl.deciderAbsence). Employés fictifs (ceux de la présence de l'équipe fictive),
// dates calées sur la date du faux serveur ([horloge]) : deux demandes en attente, une absence validée en cours, une
// refusée, une validée la semaine précédente. Aucun nom réel.
import 'donnees_fictives.dart';
import '../serveur_fictif.dart';

class Donnees3200 {
  Donnees3200._();

  /// Horloge du faux serveur (dates des absences) ; remplaçable dans les tests.
  static DateTime Function() horloge = DateTime.now;

  /// Identifiants des demandes en attente (décision possible).
  static const enAttente = ['ABS-TEST-0001', 'ABS-TEST-0002'];

  static String _j(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static Map<String, Object?> _absence(String id, String employeId, String employe, String type, DateTime debut, DateTime fin,
          {String demi = '', String motif = '', String statut = 'DEMANDE', required DateTime demandeLe, DateTime? decideLe}) =>
      {
        'id': id, 'employeId': employeId, 'employe': employe, 'type': type, 'debut': _j(debut), 'fin': _j(fin),
        'demiJournee': demi, 'motif': motif, 'statut': statut, 'demandeLe': '${_j(demandeLe)} 09:14',
        'demandePar': 'RESPONSABLE Fictif', 'decidePar': decideLe == null ? '' : 'PHARMACIEN Fictif',
        'decideLe': decideLe == null ? '' : '${_j(decideLe)} 17:40',
        'jours': demi.isNotEmpty ? 0.5 : fin.difference(debut).inDays + 1,
      };

  /// Toutes les absences fictives, vues le jour [maintenant].
  static List<Map<String, Object?>> toutes(DateTime maintenant) {
    final j = DateTime(maintenant.year, maintenant.month, maintenant.day);
    DateTime d(int n) => j.add(Duration(days: n));
    return [
      _absence(enAttente[0], 'EMP-TEST-0002', 'EMPLOYEE Fictive Deux', 'CONGE', d(10), d(14), motif: 'Congé annuel', demandeLe: d(-2)),
      _absence(enAttente[1], 'EMP-TEST-0003', 'EMPLOYE Fictif Trois', 'PERMISSION', d(3), d(3), demi: 'APRES_MIDI', motif: 'Rendez-vous', demandeLe: d(-1)),
      _absence('ABS-TEST-0003', 'EMP-TEST-0004', 'EMPLOYEE Fictive Quatre', 'MALADIE', d(-1), d(1),
          motif: 'Arrêt fictif', statut: 'VALIDE', demandeLe: d(-1), decideLe: d(-1)),
      _absence('ABS-TEST-0004', DonneesFictives.employeId, DonneesFictives.employe, 'REPOS', d(-3), d(-3),
          statut: 'REFUSE', demandeLe: d(-6), decideLe: d(-5)),
      _absence('ABS-TEST-0005', 'EMP-TEST-0003', 'EMPLOYE Fictif Trois', 'CONGE', d(-9), d(-8),
          statut: 'VALIDE', demandeLe: d(-20), decideLe: d(-18)),
    ];
  }

  /// Réponse de GET /rh/absences (mêmes filtres que le serveur : chevauchement de [du, au], statut).
  static Map<String, Object?> absences(String? du, String? au, String? statut, {DateTime? maintenant}) {
    final now = maintenant ?? horloge();
    final debut = DateTime.tryParse(du ?? '') ?? DateTime(now.year, now.month);
    final fin = DateTime.tryParse(au ?? '') ?? DateTime(debut.year, debut.month + 1, 0);
    final s = (statut ?? '').trim().toUpperCase();
    final data = [
      for (final a in toutes(now))
        if ('${a['debut']}'.compareTo(_j(fin)) <= 0 && '${a['fin']}'.compareTo(_j(debut)) >= 0 && (s.isEmpty || a['statut'] == s)) a,
    ];
    return {'success': true, 'data': data, 'total': data.length};
  }

  /// Réponse de POST /rh/absences/{id}/decision?statut= (RhServiceImpl.deciderAbsence).
  static Map<String, Object?> decision(String? statut) {
    final s = (statut ?? '').trim().toUpperCase();
    if (s != 'VALIDE' && s != 'REFUSE') return {'success': false, 'msg': 'Décision inconnue.', 'message': 'Décision inconnue.'};
    return {'success': true, 'message': s == 'VALIDE' ? 'Absence validée.' : 'Absence refusée.'};
  }

  /// Routes par défaut du faux serveur.
  /// [maintenant] : date du serveur (démonstration : sa journée de référence) ; sinon [horloge].
  static void installer(ServeurFictif s, {DateTime Function()? maintenant}) {
    s.route('/rh/absences',
        (r) => ReponseFausse.json(absences(r.parametres['du'], r.parametres['au'], r.parametres['statut'], maintenant: (maintenant ?? horloge)())),
        methode: 'GET');
    for (final id in enAttente) {
      s.route('/rh/absences/$id/decision', (r) => ReponseFausse.json(decision(r.parametres['statut'])), methode: 'POST');
    }
  }
}
