// Données FICTIVES de la 3.19.0 — « Évolution du CA par mois » : GET /tableau-bord/evolution?annee=A, au format du
// serveur (TableauBordRessource.evolution / TableauBordServiceImpl.evolution) :
//   { success: true, annee: A, mois: [12 montants de A], precedente: [12 montants de A-1] }
// « annee » hors de [année en cours - 2, année en cours] → année en cours (comme le serveur) ; année en cours : mois à
// venir à 0, mois en cours partiel (jour du mois / nombre de jours). Montants DÉTERMINISTES (aucun hasard) : une
// saisonnalité fixe, une croissance de 6 % par an et une petite variation propre à chaque mois.
import '../serveur_fictif.dart';

class Donnees3190 {
  Donnees3190._();

  /// Horloge du faux serveur (« année en cours », mois en cours) ; remplaçable dans les tests.
  static DateTime Function() horloge = DateTime.now;

  /// Saisonnalité fixe (janvier → décembre).
  static const _saison = [0.92, 0.88, 1.00, 0.97, 1.03, 0.95, 0.90, 0.86, 1.02, 1.08, 1.05, 1.18];

  /// CA fictif du mois [m] (0 à 11) de l'année [a], mois entier.
  static int caMois(int a, int m) {
    final croissance = 1 + 0.06 * (a - 2023);
    final variation = ((a * 31 + m * 17) % 9 - 4) * 120000;
    return ((18500000 * _saison[m] * croissance + variation) / 100).round() * 100;
  }

  /// Douze mois de [a] vus le jour [maintenant] : mois à venir à 0, mois en cours au prorata du jour.
  static List<int> annee(int a, DateTime maintenant) => [
        for (var m = 0; m < 12; m++)
          if (a < maintenant.year || (a == maintenant.year && m < maintenant.month - 1))
            caMois(a, m)
          else if (a == maintenant.year && m == maintenant.month - 1)
            (caMois(a, m) * maintenant.day / DateTime(a, m + 2, 0).day / 100).round() * 100
          else
            0,
      ];

  /// Réponse de GET /tableau-bord/evolution?annee=[demandee] (même contrôle de l'année que le serveur).
  static Map<String, Object?> evolution(String? demandee, {DateTime? maintenant}) {
    final now = maintenant ?? horloge();
    final courante = now.year;
    final d = int.tryParse(demandee ?? '');
    final a = d == null || d > courante || d < courante - 2 ? courante : d;
    return {'annee': a, 'mois': annee(a, now), 'precedente': annee(a - 1, now), 'success': true};
  }

  /// Route par défaut du faux serveur.
  static void installer(ServeurFictif s) =>
      s.route('/tableau-bord/evolution', (r) => ReponseFausse.json(evolution(r.parametres['annee'])), methode: 'GET');
}
