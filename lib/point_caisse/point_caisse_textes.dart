// lib/point_caisse/point_caisse_textes.dart
// 3.22.0 — Ce que dit la notification du point de caisse (logique pure, testée) :
//  - chiffres lus (Android) : « Point de caisse 12 h » / « 1 234 500 F, 87 ventes » ; montant = « TOTAL (VNO/VO) » du
//    récap de caisse (ligne mise en avant par l'écran d'origine), à défaut « TOTAL ESP » (« Espèces : … F ») ; montants
//    affichés TELS QUE LE SERVEUR LES DONNE (aucun recalcul, comme le récap de caisse) ; nombre de ventes seulement si
//    le serveur le donne (ligne « Nombre de ventes » / « Nb tickets »… des totaux ; le serveur actuel ne le donne pas) ;
//    journée sans vente : « Aucune vente enregistrée » ;
//  - écran verrouillé (sauf réglage contraire) et annonce sans montant (chiffres impossibles à lire, iPhone) :
//    « Point de caisse de 12 h » / « Touchez pour voir ».
import '../donnees/recap_caisse_donnees.dart';
import '../models/ticket_z_model.dart';
import '../notifications/notifications_telephone.dart';
import '../notifications/ouverture_notifications.dart';
import 'reglages_point_caisse.dart';

/// Chiffres du point de caisse, prêts à afficher (jamais gardés ailleurs que dans la notification).
class ChiffresPointCaisse {
  /// Montant déjà formaté par le serveur (« 1 234 500 »), sans « F » ; null si aucun total reconnu.
  final String? montant;

  /// Le montant est celui des espèces (« TOTAL ESP »), faute de « TOTAL (VNO/VO) ».
  final bool especes;

  /// Nombre de ventes, si le serveur le donne.
  final int? ventes;

  /// Journée sans aucune donnée.
  final bool aucuneVente;

  const ChiffresPointCaisse({this.montant, this.especes = false, this.ventes, this.aucuneVente = false});

  /// Lecture de la réponse du récap de caisse (POST /caisse/fetch-tickez).
  static ChiffresPointCaisse depuis(TicketZResponse r) {
    if (RecapCaisse.estVide(r)) return const ChiffresPointCaisse(aucuneVente: true);
    final vnoVo = RecapCaisse.totalVnoVo(r);
    final esp = vnoVo == null ? RecapCaisse.totalGlobal(r, 'TOTAL ESP') : null;
    final m = (vnoVo ?? esp)?.trim();
    return ChiffresPointCaisse(montant: (m == null || m.isEmpty) ? null : m, especes: vnoVo == null && esp != null, ventes: nombreVentes(r));
  }

  static final _libelleVentes = RegExp(r'^\s*(NOMBRE|NBRE|NB)\.?\s*(DE\s+|D\s*)?(VENTES?|TICKETS?)\b', caseSensitive: false);

  /// Nombre de ventes d'une ligne des totaux (« Nombre de ventes », « NB TICKETS »…), sinon null.
  static int? nombreVentes(TicketZResponse r) {
    for (final t in r.totauxGlobaux) {
      if (_libelleVentes.hasMatch(t.modeLibelle)) {
        final chiffres = t.montant.replaceAll(RegExp(r'[\s\u00a0\u202f]'), '');
        final n = int.tryParse(chiffres);
        if (n != null && n >= 0) return n;
      }
    }
    return null;
  }

  /// Quelque chose à montrer (sinon : annonce sans montant).
  bool get lisible => aucuneVente || montant != null;
}

class TextesPointCaisse {
  TextesPointCaisse._();

  /// Identifiant de la notification (la suivante remplace la précédente : un seul point de caisse à l'écran).
  static const idNotification = 7100;

  static String titre(HeurePoint h) => 'Point de caisse ${h.libelle}';
  static String titreAnnonce(HeurePoint h) => 'Point de caisse de ${h.libelle}';
  static const texteAnnonce = 'Touchez pour voir';

  /// iOS (texte fixe planifié) et annonce Android sans montant, sur une ligne.
  static String annonceComplete(HeurePoint h) => '${titreAnnonce(h)} : touchez pour voir';

  static String _milliers(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ');

  /// « 1 234 500 F, 87 ventes », « Espèces : 204 300 F », « Aucune vente enregistrée ».
  static String texte(ChiffresPointCaisse c) {
    if (c.aucuneVente) return 'Aucune vente enregistrée';
    final montant = c.especes ? 'Espèces : ${c.montant} F' : '${c.montant} F';
    final v = c.ventes;
    return v == null ? montant : '$montant, ${_milliers(v)} ${v > 1 ? 'ventes' : 'vente'}';
  }

  /// Notification avec chiffres : version publique masquée sur l'écran verrouillé, sauf si le réglage l'autorise.
  static NotificationLocale avecChiffres(HeurePoint h, ChiffresPointCaisse c, {required bool montantVerrouille}) => NotificationLocale(
        id: idNotification,
        canal: CanalNotification.pointCaisse,
        titre: titre(h),
        texte: texte(c),
        prive: !montantVerrouille,
        titrePublic: titreAnnonce(h),
        textePublic: texteAnnonce,
        charge: OuvertureNotifications.recapCaisse,
      );

  /// Annonce simple, sans montant (rien de privé : visible telle quelle).
  static NotificationLocale annonce(HeurePoint h) => NotificationLocale(
        id: idNotification,
        canal: CanalNotification.pointCaisse,
        titre: titreAnnonce(h),
        texte: texteAnnonce,
        charge: OuvertureNotifications.recapCaisse,
      );
}
