// lib/nouvelle_interface/vague4/ca_mensuel_vague4.dart
// 3.19.0 (demande du pharmacien) — écran « Évolution du CA par mois » (menu de l'onglet Analyses et de « Tous les
// menus », bouton de l'onglet Pilotage ; administrateur et pharmacien), LECTURE SEULE. Données et calcul :
// donnees_ca_mensuel.dart (route du tableau de bord web GET /tableau-bord/evolution).
//  - par défaut, comme le web : l'année en cours comparée à l'année précédente (puce « N-1 ») ; puce « 3 dernières
//    années » : N, N-1, N-2 et N-3 superposées ;
//  - cumul des mois clos de N et écart avec la même période de chaque année comparée ; mois en cours donné à part ;
//  - courbes (une couleur ET un trait par année : N trait plein bleu nuit, années comparées en pointillés brique,
//    vert, indigo), puis une carte par mois : CA de N et, pour chaque année comparée, son CA et l'écart de N en % ;
//    mois à venir de N : « à venir » ;
//  - ⟳ relit le serveur (frais=1) ; route absente : « Disponible avec une version plus récente du serveur ».
import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../charte.dart';
import '../composants.dart';
import '../modules/commun.dart';
import '../modules/commun_lot3.dart' show CadreGraphique, LegendeGraphique, SerieGraphique, graduationVisible, montantCourt;
import '../vague2/commun_vague2.dart' show Variation;
import 'donnees_ca_mensuel.dart';

/// Couleurs des années, de la plus récente à la plus ancienne (contraste ≥ 3:1 sur blanc, toutes distinctes).
const couleursAnneesCa = <Color>[Charte.navy, Charte.familleCredits, Charte.familleVentes, Charte.familleAnalyses];

/// Série de la k-ième année (0 = année en cours : trait plein ; les autres en pointillés, marqueurs alternés).
SerieGraphique serieAnneeCa(int k, int annee) =>
    SerieGraphique('$annee', couleursAnneesCa[k % couleursAnneesCa.length], pointilles: k > 0, carre: k.isOdd);

class CaMensuelScreen extends StatefulWidget {
  final DateTime Function() maintenant;
  final ComparaisonCa comparaisonInitiale;
  const CaMensuelScreen({super.key, this.maintenant = DateTime.now, this.comparaisonInitiale = ComparaisonCa.anneePrecedente});

  static const titre = 'Évolution du CA par mois';

  @override
  State<CaMensuelScreen> createState() => _CaMensuelScreenState();
}

class _CaMensuelScreenState extends State<CaMensuelScreen> {
  late ComparaisonCa _comparaison = widget.comparaisonInitiale;
  final _donnees = <ComparaisonCa, CaMensuel>{};
  bool _enCours = false;
  Object? _erreur;
  int _generation = 0;

  /// Fin de l'écran : les lectures en cours sont abandonnées (connexion fermée).
  final _fin = Completer<void>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _charger());
  }

  @override
  void dispose() {
    if (!_fin.isCompleted) _fin.complete();
    super.dispose();
  }

  Future<void> _charger({bool frais = false}) async {
    if (!mounted) return;
    final g = ++_generation;
    final c = _comparaison;
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    try {
      final d = await ApiCaMensuel.lire(context, c, widget.maintenant(), frais: frais, annulation: _fin.future);
      if (!mounted || g != _generation) return;
      setState(() {
        _donnees[c] = d;
        _enCours = false;
      });
    } catch (e) {
      if (!mounted || g != _generation) return;
      setState(() {
        _erreur = e;
        _enCours = false;
      });
    }
  }

  void _choisir(ComparaisonCa c) {
    if (c == _comparaison) return;
    setState(() => _comparaison = c);
    if (!_donnees.containsKey(c)) {
      _charger();
    } else {
      _generation++;
      setState(() {
        _enCours = false;
        _erreur = null;
      });
    }
  }

  void _actualiser() {
    _donnees.clear();
    _charger(frais: true);
  }

  @override
  Widget build(BuildContext context) {
    final d = _donnees[_comparaison];
    final n = widget.maintenant().year;
    final comparees = [for (var k = 1; k <= _comparaison.annees; k++) n - k];
    return Scaffold(
      appBar: AppBar(
        title: const Text(CaMensuelScreen.titre),
        actions: [
          IconButton(
            key: const Key('ca_mensuel_actualiser'),
            tooltip: 'Actualiser',
            icon: const Icon(Icons.refresh),
            onPressed: _enCours ? null : _actualiser,
          ),
        ],
      ),
      body: ListView(key: const Key('defilement_module'), padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
        const Text('Chiffre d\'affaires net TTC de chaque mois, comme le tableau de bord de Prestige.',
            style: TextStyle(color: Charte.gris, fontSize: 13.5, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        PucesChoix<ComparaisonCa>(
          key: const Key('ca_mensuel_comparaison'),
          choix: [for (final c in ComparaisonCa.values) (c, c.libelle)],
          valeur: _comparaison,
          cle: (c, _) => Key('ca_mensuel_${c.name}'),
          onChanged: _choisir,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 2, 4, 0),
          child: Text('$n comparé à ${comparees.join(', ')}',
              key: const Key('ca_mensuel_reference'), style: const TextStyle(color: Charte.gris, fontSize: 13, fontWeight: FontWeight.w600)),
        ),
        const SizedBox(height: 8),
        if (_enCours) const EtatChargement(texte: 'Calcul du chiffre d\'affaires mensuel…'),
        if (_erreur != null && !_enCours) _Erreur(_erreur!, reessayer: _actualiser),
        if (d != null && !_enCours && _erreur == null) ...[
          if (d.vide)
            const EtatVide(titre: 'Aucune vente', texte: 'Aucune vente enregistrée sur ces années.')
          else ...[
            _Cumul(d),
            const SizedBox(height: 12),
            _Courbes(d),
            const TitreSection('Mois par mois'),
            for (var i = 0; i < 12; i++) _Mois(d, i),
          ],
          const SizedBox(height: 8),
          const Text(
              'Montants nets TTC (remises déduites) des ventes clôturées, hors dépôts : mêmes chiffres que le tableau de bord '
              'de Prestige. Écarts : chaque mois clos de l\'année en cours par rapport au même mois de l\'année comparée.',
              key: Key('ca_mensuel_note'),
              style: TextStyle(color: Charte.grisTexte, fontSize: 13)),
        ],
      ]),
    );
  }
}

class _Erreur extends StatelessWidget {
  final Object erreur;
  final VoidCallback reessayer;
  const _Erreur(this.erreur, {required this.reessayer});

  @override
  Widget build(BuildContext context) {
    if (erreur is! RouteCaMensuelAbsente) return EtatErreur(erreur: erreur, reessayer: reessayer);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        const Encadre(
          titre: RouteCaMensuelAbsente.titre,
          texte: RouteCaMensuelAbsente.message,
          icone: Icons.update,
          avertissement: true,
          cleTitre: Key('ca_mensuel_absente'),
        ),
        const SizedBox(height: 12),
        Center(
          child: OutlinedButton.icon(
            key: const Key('bouton_reessayer'),
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: reessayer,
            icon: const Icon(Icons.refresh),
            label: const Text('Réessayer'),
          ),
        ),
      ]),
    );
  }
}

/// Cumul des mois clos de N et même période des années comparées.
class _Cumul extends StatelessWidget {
  final CaMensuel d;
  const _Cumul(this.d);

  @override
  Widget build(BuildContext context) {
    final n = d.courante.annee;
    final titre = d.moisClos == 0
        ? 'Aucun mois clos en $n'
        : d.moisClos == 1
            ? 'Janvier $n'
            : 'Cumul de janvier à ${moisLongs[d.moisClos - 1].toLowerCase()} $n';
    return CarteBande(
      key: const Key('ca_mensuel_cumul'),
      bande: Charte.navy,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(titre, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Charte.encre)),
        if (d.moisClos > 0)
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(formaterMontant(d.cumul(d.courante)),
                key: const Key('ca_mensuel_cumul_valeur'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Charte.navy)),
          ),
        for (final a in d.comparees) ...[
          const Divider(height: 14),
          if (d.moisClos > 0) ...[
            Text('${a.annee}, même période : ${formaterMontant(d.cumul(a))}',
                style: const TextStyle(color: Charte.encre, fontSize: 13.5, fontWeight: FontWeight.w600)),
            Variation(d.ecartCumul(a), key: Key('ca_mensuel_ecart_cumul_${a.annee}'), suffixe: 'par rapport à ${a.annee}'),
          ],
          Text('Année ${a.annee} entière : ${formaterMontant(a.total)}', style: const TextStyle(color: Charte.gris, fontSize: 12.5)),
        ],
        if (d.moisCourant != 0) ...[
          const Divider(height: 14),
          Text('${moisLongs[d.moisCourant - 1]} en cours : ${formaterMontant(d.courante.mois[d.moisCourant - 1] ?? 0)} (non comparé)',
              key: const Key('ca_mensuel_mois_en_cours'), style: const TextStyle(color: Charte.gris, fontSize: 12.5, fontWeight: FontWeight.w600)),
        ],
      ]),
    );
  }
}

/// Courbes des années (fl_chart) : mois clos seulement pour N ; légende sous le graphique.
class _Courbes extends StatelessWidget {
  final CaMensuel d;
  const _Courbes(this.d);

  @override
  Widget build(BuildContext context) {
    final series = [for (var k = 0; k < d.annees.length; k++) serieAnneeCa(k, d.annees[k].annee)];
    List<FlSpot> points(int k) => [
          for (var i = 0; i < 12; i++)
            if (k > 0 || d.clos(i)) FlSpot(i.toDouble(), (d.annees[k].mois[i] ?? 0).toDouble()),
        ];
    var maxY = 0.0;
    for (var k = 0; k < d.annees.length; k++) {
      for (final p in points(k)) {
        if (p.y > maxY) maxY = p.y;
      }
    }
    const style = TextStyle(color: Charte.gris, fontWeight: FontWeight.bold, fontSize: 10);
    final traces = [for (var k = 0; k < d.annees.length; k++) (k, points(k))].where((t) => t.$2.isNotEmpty).toList();
    final libelle = 'Courbes du chiffre d\'affaires mensuel ${d.courante.annee} comparé à ${d.comparees.map((a) => a.annee).join(', ')}';
    return Column(key: const Key('ca_mensuel_courbes'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      CadreGraphique(
        hauteur: 250,
        child: LayoutBuilder(builder: (context, c) {
          final pas = c.maxWidth < 420 ? 2.0 : 1.0;
          return Semantics(
            label: libelle,
            child: LineChart(LineChartData(
              minX: 0,
              maxX: 11,
              minY: 0,
              maxY: maxY == 0 ? 10 : maxY * 1.1,
              gridData: FlGridData(
                show: true,
                getDrawingHorizontalLine: (_) => const FlLine(color: Charte.ligne, strokeWidth: 0.8),
                getDrawingVerticalLine: (_) => const FlLine(color: Charte.ligne, strokeWidth: 0.8),
              ),
              borderData: FlBorderData(show: true, border: Border.all(color: Charte.bordure)),
              titlesData: FlTitlesData(
                rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 26,
                    interval: pas,
                    getTitlesWidget: (v, meta) {
                      final i = v.round();
                      return SideTitleWidget(
                          axisSide: meta.axisSide, space: 6, child: Text(i >= 0 && i < 12 && (v - i).abs() < 1e-6 && i % pas.round() == 0 ? moisCourts[i] : '', style: style));
                    },
                  ),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 46,
                    interval: maxY > 0 ? (maxY / 4).clamp(1, double.infinity) : 1,
                    getTitlesWidget: (v, meta) => Text(graduationVisible(v, meta) ? montantCourt(v) : '', style: style),
                  ),
                ),
              ),
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  getTooltipColor: (_) => Charte.navy,
                  fitInsideHorizontally: true,
                  fitInsideVertically: true,
                  getTooltipItems: (touches) => [
                    for (var j = 0; j < touches.length; j++)
                      LineTooltipItem(
                        j == 0 ? '${moisLongs[touches[j].x.round().clamp(0, 11)]}\n' : '',
                        const TextStyle(color: Charte.enteteGris, fontSize: 11),
                        children: [
                          TextSpan(
                              text: '${series[traces[touches[j].barIndex].$1].libelle} : ${formaterMontant(touches[j].y)}',
                              style: const TextStyle(color: Charte.blanc, fontWeight: FontWeight.bold)),
                        ],
                      ),
                  ],
                ),
              ),
              lineBarsData: [
                for (final (k, p) in traces)
                  LineChartBarData(
                    spots: p.length == 1 ? [p.first, FlSpot(p.first.x + 0.001, p.first.y)] : p,
                    isCurved: true,
                    preventCurveOverShooting: true,
                    color: series[k].couleur,
                    barWidth: k == 0 ? 3.5 : 2.5,
                    dashArray: series[k].motif,
                    isStrokeCapRound: true,
                    dotData: FlDotData(
                      show: true,
                      getDotPainter: (spot, _, __, ___) => series[k].carre
                          ? FlDotSquarePainter(size: 6, color: series[k].couleur, strokeWidth: 0)
                          : FlDotCirclePainter(radius: k == 0 ? 3.5 : 3, color: series[k].couleur, strokeWidth: 0),
                    ),
                  ),
              ],
            )),
          );
        }),
      ),
      const SizedBox(height: 8),
      LegendeGraphique(series, key: const Key('ca_mensuel_legende')),
      if (d.moisCourant != 0)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text('${d.courante.annee} : mois clos seulement (${moisLongs[d.moisCourant - 1].toLowerCase()} en cours, non tracé).',
              style: const TextStyle(color: Charte.gris, fontSize: 12.5)),
        ),
    ]);
  }
}

/// Carte d'un mois : CA de N, puis chaque année comparée (CA et écart de N en %).
class _Mois extends StatelessWidget {
  final CaMensuel d;
  final int i;
  const _Mois(this.d, this.i);

  @override
  Widget build(BuildContext context) {
    final n = d.courante;
    final valeurN = d.aVenir(i)
        ? 'à venir'
        : d.enCours(i)
            ? '${formaterMontant(n.mois[i] ?? 0)} (en cours)'
            : formaterMontant(n.mois[i] ?? 0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: CarteBande(
        key: Key('ca_mensuel_mois_$i'),
        bande: d.clos(i) ? Charte.navy : Charte.bordure,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
            Text(moisLongs[i], style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Charte.encre)),
            Text('${n.annee} : $valeurN',
                key: Key('ca_mensuel_valeur_$i'),
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: d.clos(i) ? Charte.navy : Charte.gris)),
          ]),
          for (var k = 0; k < d.comparees.length; k++)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 10, height: 10, decoration: BoxDecoration(color: couleursAnneesCa[k + 1], shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                  Text('${d.comparees[k].annee} : ${formaterMontant(d.comparees[k].mois[i] ?? 0)}',
                      style: const TextStyle(color: Charte.encre, fontSize: 13.5, fontWeight: FontWeight.w600)),
                ]),
                if (d.clos(i)) Variation(d.ecartMois(i, d.comparees[k]), key: Key('ca_mensuel_ecart_${i}_${d.comparees[k].annee}'), compacte: true),
              ]),
            ),
        ]),
      ),
    );
  }
}
