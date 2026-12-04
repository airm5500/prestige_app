// lib/presences/conges_modeles.dart
// 3.20.0 — « Congés et absences » du menu « Ressources humaines » : lecture de GET /rh/absences (route EXISTANTE,
// RhRessource.absences → RhServiceImpl.absences, la même que l'onglet « Congés et absences » du web, RhManager.js).
// Une ligne de `data` :
//   { id, employeId, employe, type: CONGE|PERMISSION|REPOS|MALADIE|AUTRE, debut: "AAAA-MM-JJ", fin: "AAAA-MM-JJ",
//     demiJournee: ""|MATIN|APRES_MIDI, motif, statut: DEMANDE|VALIDE|REFUSE, demandeLe: "AAAA-MM-JJ HH:MM",
//     demandePar, decidePar, decideLe, jours: nombre (0,5 pour une demi-journée) }
// Lecture TOLÉRANTE : champ absent ou de forme inattendue → valeur vide (jamais d'exception pour une ligne) ; une
// ligne sans identifiant n'est jamais proposée à la décision.
import 'package:intl/intl.dart';

/// Statut d'une demande (t_absence.statut).
enum StatutAbsence { demande, valide, refuse, autre }

StatutAbsence statutAbsence(String s) => switch (s.trim().toUpperCase()) {
      'DEMANDE' => StatutAbsence.demande,
      'VALIDE' => StatutAbsence.valide,
      'REFUSE' => StatutAbsence.refuse,
      _ => StatutAbsence.autre,
    };

extension StatutAbsenceInfo on StatutAbsence {
  /// Libellés du web (RhManager.STATUTS).
  String get libelle => switch (this) {
        StatutAbsence.demande => 'À valider',
        StatutAbsence.valide => 'Validée',
        StatutAbsence.refuse => 'Refusée',
        StatutAbsence.autre => 'Statut inconnu',
      };
}

/// Type d'absence en clair (libellés du web, RhManager.TYPES_ABSENCE).
String typeAbsenceLisible(String type) => switch (type.trim().toUpperCase()) {
      'CONGE' => 'Congé',
      'PERMISSION' => 'Permission',
      'REPOS' => 'Repos',
      'MALADIE' => 'Maladie',
      'AUTRE' => 'Autre',
      '' => 'Absence',
      final t => t[0] + t.substring(1).toLowerCase().replaceAll('_', ' '),
    };

/// Demi-journée en clair.
String demiJourneeLisible(String d) => switch (d.trim().toUpperCase()) {
      'MATIN' => 'matin',
      'APRES_MIDI' => 'après-midi',
      '' => '',
      final x => x.toLowerCase().replaceAll('_', ' '),
    };

class AbsenceRh {
  final String id;
  final String employeId;
  final String employe;
  final String type;
  final DateTime? debut;
  final DateTime? fin;
  final String demiJournee;
  final String motif;
  final String statutServeur;
  final String demandeLe;
  final String demandePar;
  final String decidePar;
  final String decideLe;
  final num? jours;

  const AbsenceRh({
    required this.id,
    this.employeId = '',
    this.employe = '',
    this.type = '',
    this.debut,
    this.fin,
    this.demiJournee = '',
    this.motif = '',
    this.statutServeur = '',
    this.demandeLe = '',
    this.demandePar = '',
    this.decidePar = '',
    this.decideLe = '',
    this.jours,
  });

  static String _t(Object? v) => v == null ? '' : '$v'.trim();
  static DateTime? _date(Object? v) {
    final s = _t(v);
    if (s.length < 10) return null;
    return DateTime.tryParse(s.substring(0, 10));
  }

  factory AbsenceRh.fromJson(Map<String, dynamic> j) {
    final n = j['jours'];
    return AbsenceRh(
      id: _t(j['id']),
      employeId: _t(j['employeId']),
      employe: _t(j['employe']),
      type: _t(j['type']),
      debut: _date(j['debut']),
      fin: _date(j['fin']),
      demiJournee: _t(j['demiJournee']),
      motif: _t(j['motif']),
      statutServeur: _t(j['statut']),
      demandeLe: _t(j['demandeLe']),
      demandePar: _t(j['demandePar']),
      decidePar: _t(j['decidePar']),
      decideLe: _t(j['decideLe']),
      jours: n is num ? n : num.tryParse(_t(n).replaceAll(',', '.')),
    );
  }

  StatutAbsence get statut => statutAbsence(statutServeur);
  bool get enAttente => statut == StatutAbsence.demande;

  /// Peut être proposée à la décision (demande en attente, avec un identifiant).
  bool get decidable => enAttente && id.isNotEmpty;

  String get nomAffiche => employe.isEmpty ? 'Employé sans nom' : employe;

  /// « du 08/12/2026 au 12/12/2026 », « le 08/12/2026 (matin) ».
  String get periodeLisible {
    final f = DateFormat('dd/MM/yyyy');
    if (debut == null && fin == null) return 'dates inconnues';
    final d = debut ?? fin!, a = fin ?? debut!;
    final demi = demiJourneeLisible(demiJournee);
    if (d == a) return 'le ${f.format(d)}${demi.isEmpty ? '' : ' ($demi)'}';
    return 'du ${f.format(d)} au ${f.format(a)}';
  }

  /// « 5 jours », « 1 jour », « ½ journée » (calcul du serveur : RegleRh.jours).
  String get dureeLisible {
    final j = jours;
    if (j == null) return '';
    if (j == 0.5) return '½ journée';
    final entier = j == j.roundToDouble();
    final texte = entier ? '${j.round()}' : NumberFormat('0.#', 'fr_FR').format(j);
    return '$texte jour${j >= 2 ? 's' : ''}';
  }

  /// En cours le [jour] (absence validée couvrant ce jour).
  bool couvre(DateTime jour) {
    if (debut == null || fin == null) return false;
    final j = DateTime(jour.year, jour.month, jour.day);
    return !j.isBefore(debut!) && !j.isAfter(fin!);
  }
}

/// Demandes en attente (les plus anciennes demandées d'abord : à traiter en premier) et demandes traitées / absences
/// (les plus récentes d'abord).
class CongesAbsences {
  final List<AbsenceRh> enAttente;
  final List<AbsenceRh> traitees;
  const CongesAbsences(this.enAttente, this.traitees);

  factory CongesAbsences.de(List<AbsenceRh> toutes) {
    final attente = [for (final a in toutes) if (a.enAttente) a]..sort((a, b) => a.demandeLe.compareTo(b.demandeLe));
    final autres = [for (final a in toutes) if (!a.enAttente) a];
    int cle(AbsenceRh a) => (a.debut ?? DateTime(1970)).millisecondsSinceEpoch;
    autres.sort((a, b) => cle(b).compareTo(cle(a)));
    return CongesAbsences(attente, autres);
  }

  int get validees => traitees.where((a) => a.statut == StatutAbsence.valide).length;
  int get refusees => traitees.where((a) => a.statut == StatutAbsence.refuse).length;

  /// Absences validées en cours le [jour].
  int absentsLe(DateTime jour) => traitees.where((a) => a.statut == StatutAbsence.valide && a.couvre(jour)).length;
}
