// lib/nouvelle_interface/vague4/donnees_ca_mensuel.dart
// 3.19.0 (demande du pharmacien) — « Évolution du CA par mois » : chiffre d'affaires de l'année en cours, mois par mois,
// comparé à l'année précédente (par défaut) ou aux 3 dernières années (à la demande), comme la carte « Évolution du
// chiffre d'affaires (Net TTC) » du tableau de bord web (view/tableaubord/TableauBord.js, dessinerEvolution).
//
// Route EXISTANTE du serveur, la même que le web (TableauBordRessource.evolution, TableauBordServiceImpl.evolution) :
//   GET v1/tableau-bord/evolution?annee=A&frais=0|1 → { success, annee: A, mois: [12 montants de A],
//   precedente: [12 montants de A-1] } ; « annee » hors de [année du serveur - 2, année du serveur] → année du serveur ;
//   en cas d'échec du calcul : { success: false, erreur: true }. Session exigée, aucun droit particulier (comme le web).
//   Cache du serveur : 3 min pour l'année en cours, 6 h pour une année passée ; frais=1 relit la base (⟳).
// Calcul du serveur (identique au web, aucun calcul de CA dans l'application) : par mois de dt_UPDATED,
// SUM(int_PRICE - int_PRICE_REMISE) des ventes clôturées (is_Closed), de prix positif, hors dépôts (type de vente 5) :
// CA NET TTC (remises déduites), ventes annulées comprises (« pas de différence avec l'ancien tableau de bord »), avoirs
// non déduits, toutes les caisses de l'officine.
//
// Années : N (année en cours du téléphone) → GET ?annee=N (N et N-1) ; « 3 dernières années » → en plus GET
// ?annee=N-2 (N-2 et N-3), lancé en parallèle ; l'appel de N est partagé (cache court de 5 min en mémoire), la bascule
// N-1 ↔ 3 ans ne relit donc que N-2. Réponse : 24 nombres, décodée sur le fil de l'interface (bien en dessous du seuil
// de décodage isolé d'ApiService.getLourd).
// Comme le web : pour l'année en cours, seuls les mois CLOS sont tracés et comparés (le mois en cours, incomplet, est
// donné à part, « en cours ») ; les mois à venir ne sont pas affichés. Écarts : (N / référence - 1) × 100, mois par
// mois et sur le cumul des mois clos (même période des années comparées).
// Serveur sans cette route (404 confirmé, Prestige répond) : « Disponible avec une version plus récente du serveur »,
// retenu 24 h pour ce serveur (RoutesServeur) : les ouvertures suivantes ne relisent rien avant ⟳.
import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../donnees/cache_court.dart';
import '../../donnees/routes_serveur.dart';
import '../../services/api_service.dart';
import '../vague2/donnees_vague2.dart' show entierTolerant, lireReponseVague2;

/// Comparaison choisie.
enum ComparaisonCa {
  anneePrecedente('N-1', 1),
  troisAns('3 dernières années', 3);

  final String libelle;

  /// Nombre d'années comparées à l'année en cours.
  final int annees;
  const ComparaisonCa(this.libelle, this.annees);
}

const moisLongs = ['Janvier', 'Février', 'Mars', 'Avril', 'Mai', 'Juin', 'Juillet', 'Août', 'Septembre', 'Octobre', 'Novembre', 'Décembre'];
const moisCourts = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];

/// Réponse de GET /tableau-bord/evolution?annee=A.
@immutable
class EvolutionCaServeur {
  final int annee;
  final List<int> mois;
  final List<int> precedente;
  const EvolutionCaServeur(this.annee, this.mois, this.precedente);

  static List<int> _douze(Object? v) {
    if (v is! List) throw const FormatException('mois');
    return [for (var i = 0; i < 12; i++) i < v.length ? entierTolerant(v[i]) : 0];
  }

  /// Lecture tolérante (nombres en texte, liste courte complétée de 0) ; [anneeDemandee] si « annee » manque.
  /// Réponse sans « mois » : [FormatException].
  factory EvolutionCaServeur.depuis(Map<String, dynamic> j, int anneeDemandee) {
    final a = entierTolerant(j['annee']);
    return EvolutionCaServeur(a > 0 ? a : anneeDemandee, _douze(j['mois']), j['precedente'] == null ? List.filled(12, 0) : _douze(j['precedente']));
  }
}

/// CA mensuel d'une année : 12 montants (null : mois à venir de l'année en cours).
@immutable
class CaAnnee {
  final int annee;
  final List<int?> mois;
  const CaAnnee(this.annee, this.mois);

  /// Somme des [n] premiers mois.
  int cumul(int n) {
    var s = 0;
    for (var i = 0; i < n && i < mois.length; i++) {
      s += mois[i] ?? 0;
    }
    return s;
  }

  int get total => cumul(12);
}

/// Écart en % de [valeur] par rapport à [reference] ; null sans référence positive.
double? ecartPourcent(int? valeur, int? reference) {
  if (valeur == null || reference == null || reference <= 0) return null;
  return (valeur / reference - 1) * 100;
}

/// Évolution mensuelle de l'année en cours et des années comparées.
@immutable
class CaMensuel {
  /// Années, la plus récente d'abord : [0] = année en cours (N).
  final List<CaAnnee> annees;

  /// Mois en cours de N (1 à 12) ; 0 : N est terminée (tous ses mois sont clos).
  final int moisCourant;
  final ComparaisonCa comparaison;
  const CaMensuel(this.annees, this.moisCourant, this.comparaison);

  CaAnnee get courante => annees.first;
  List<CaAnnee> get comparees => annees.skip(1).toList();

  /// Nombre de mois clos de N (tracés et comparés).
  int get moisClos => moisCourant == 0 ? 12 : moisCourant - 1;
  bool clos(int i) => i < moisClos;
  bool enCours(int i) => moisCourant != 0 && i == moisCourant - 1;
  bool aVenir(int i) => moisCourant != 0 && i >= moisCourant;

  /// Cumul des mois clos (même période pour chaque année).
  int cumul(CaAnnee a) => a.cumul(moisClos);

  /// Écart du mois [i] de N par rapport à [ref] (mois clos seulement).
  double? ecartMois(int i, CaAnnee ref) => clos(i) ? ecartPourcent(courante.mois[i], ref.mois[i]) : null;

  /// Écart du cumul des mois clos de N par rapport à la même période de [ref].
  double? ecartCumul(CaAnnee ref) => moisClos == 0 ? null : ecartPourcent(cumul(courante), cumul(ref));

  /// Aucune vente sur toutes les années lues.
  bool get vide => annees.every((a) => a.mois.every((v) => (v ?? 0) == 0));

  /// Assemble les réponses du serveur. [anneeDemandee] : année en cours du téléphone ; l'année en cours est celle que
  /// le serveur a retenue (la sienne si elle diffère). Années comparées : N-1, et N-2, N-3 pour [ComparaisonCa.troisAns]
  /// quand elles ont été lues.
  factory CaMensuel.assembler(List<EvolutionCaServeur> reponses, {required DateTime maintenant, required ComparaisonCa comparaison}) {
    final parAnnee = <int, List<int>>{};
    for (final r in reponses) {
      parAnnee.putIfAbsent(r.annee, () => r.mois);
      parAnnee.putIfAbsent(r.annee - 1, () => r.precedente);
    }
    final n = reponses.isEmpty ? maintenant.year : reponses.first.annee;
    final courant = n == maintenant.year ? maintenant.month : (n < maintenant.year ? 0 : 1);
    final mN = parAnnee[n] ?? List.filled(12, 0);
    final annees = <CaAnnee>[
      CaAnnee(n, [for (var i = 0; i < 12; i++) courant != 0 && i >= courant ? null : mN[i]]),
      for (var k = 1; k <= comparaison.annees; k++)
        if (parAnnee[n - k] != null) CaAnnee(n - k, List<int?>.of(parAnnee[n - k]!)),
    ];
    return CaMensuel(annees, courant, comparaison);
  }
}

/// La route manque sur ce serveur (404 confirmé).
class RouteCaMensuelAbsente implements Exception {
  const RouteCaMensuelAbsente();
  static const titre = 'Indisponible sur ce serveur';
  static const message = 'Disponible avec une version plus récente du serveur.';
  @override
  String toString() => message;
}

class ApiCaMensuel {
  ApiCaMensuel._();

  static const route = '/tableau-bord/evolution';

  /// Nom retenu par RoutesServeur quand la route manque.
  static const nomRoute = 'evolution';
  static const quoi = 'le chiffre d\'affaires mensuel';

  /// Réponses récentes (5 min), par source (serveur, session) et année demandée.
  static final cache = CacheCourt<EvolutionCaServeur>(duree: const Duration(minutes: 5), maxEntrees: 12);

  static bool _absente(Object e) => e is ApiLoadException && e.code == 404 && !e.serveurIndisponible;

  /// Lecture de l'année [annee] (et de la précédente).
  static Future<EvolutionCaServeur> annee(BuildContext context, int annee, {bool frais = false, Future<void>? annulation}) {
    final api = ApiService();
    return cache.lire('${CacheCourt.source(context)}|$annee', () async {
      final r = await api.get(context, route, queryParams: {'annee': '$annee', 'frais': frais ? '1' : '0'}, annulation: annulation);
      final m = lireReponseVague2(r, quoi);
      try {
        return EvolutionCaServeur.depuis(m, annee);
      } on FormatException {
        throw const ApiLoadException('Réponse inattendue du serveur pour $quoi.', nature: NatureErreur.reponse);
      }
    }, frais: frais);
  }

  /// Années demandées au serveur pour [c] : N, et N-2 pour les 3 dernières années.
  static List<int> anneesDemandees(ComparaisonCa c, DateTime maintenant) => [maintenant.year, if (c == ComparaisonCa.troisAns) maintenant.year - 2];

  /// Évolution mensuelle de l'année en cours comparée selon [c]. [frais] (⟳) : relecture, absence retenue oubliée.
  static Future<CaMensuel> lire(BuildContext context, ComparaisonCa c, DateTime maintenant, {bool frais = false, Future<void>? annulation}) async {
    final serveur = RoutesServeur.serveur(context);
    final etat = await RoutesServeur.etat(serveur);
    if (!frais && etat.absenteRecente(nomRoute, RoutesServeur.horloge())) throw const RouteCaMensuelAbsente();
    if (!context.mounted) throw const ApiLoadException(ApiLoadException.messageAnnulee);
    try {
      final lectures = [for (final a in anneesDemandees(c, maintenant)) annee(context, a, frais: frais, annulation: annulation)];
      final reponses = await Future.wait(lectures);
      if (etat.absenteLe(nomRoute) != null) unawaited(RoutesServeur.oublierAbsente(serveur, nomRoute));
      return CaMensuel.assembler(reponses, maintenant: maintenant, comparaison: c);
    } on ApiLoadException catch (e) {
      if (_absente(e)) {
        await RoutesServeur.noterAbsente(serveur, nomRoute);
        throw const RouteCaMensuelAbsente();
      }
      rethrow;
    }
  }
}
