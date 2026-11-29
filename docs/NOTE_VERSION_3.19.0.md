# Prestige Pharmacien 3.19.0+63 — « Évolution du CA par mois » (demande du pharmacien)

## Numéro de version

**3.19.0+63** : 3.19.0 parce qu'un écran nouveau est ajouté (évolution mineure), 63 parce que le numéro de build
augmente de 1. Rien n'a encore été publié sur Sunmi (`docs/VERSIONS_SUNMI.md`).

## 1. Demande

« Avoir l'évolution du chiffre d'affaires par mois sur l'année en cours, comparée aux 3 dernières années, comme le fait
le dashboard. Par défaut on affiche la comparaison sur l'année en cours, mais à la demande on peut comparer aux 3
dernières années. »

## 2. Ce que fait le tableau de bord web (serveur `integration/recette-2026-10-29`, lu en lecture seule)

Carte « Évolution du chiffre d'affaires (Net TTC) » (`view/tableaubord/TableauBord.js`, `dessinerEvolution`) :
boutons d'année (année en cours, N-1, N-2), case « comparer à N-1 » **cochée par défaut** ; pour l'année en cours,
seuls les mois clos sont tracés (« <mois> en cours : … (non tracé) ») ; légende : cumul de janvier au dernier mois clos et
même période de N-1 avec l'écart en %.

Route (existante, la même que le web) : `GET v1/tableau-bord/evolution?annee=A&frais=0|1` →
`{ success, annee: A, mois: [12 montants de A], precedente: [12 montants de A-1] }` (`TableauBordRessource.evolution`,
`TableauBordServiceImpl.evolution`). `annee` hors de [année du serveur - 2, année du serveur] → année du serveur.
Session exigée, aucun droit particulier. Cache du serveur : 3 min (année en cours), 6 h (année passée) ; `frais=1`
relit la base.

Calcul (serveur, aucun calcul de CA dans l'application) : par mois de `dt_UPDATED`,
`SUM(int_PRICE - int_PRICE_REMISE)` des ventes clôturées (`is_Closed`), de prix positif, hors dépôts (type de vente
5) : **CA net TTC** (remises déduites), ventes annulées comprises comme l'ancien tableau de bord, avoirs non déduits.

Pas de demande au serveur : la route suffit. Deux appels couvrent les quatre années : `annee=N` (N et N-1) et
`annee=N-2` (N-2 et N-3, dernière année acceptée par le serveur). Temps relevé par le serveur sur appaul (28/10) :
environ 5,3 s à froid, puis le cache du serveur.

## 3. Ce que voit l'utilisateur

Menu **« Évolution du CA »** (« CA mensuel comparé aux années précédentes »), famille Analyses : onglet **Analyses** et
**« Tous les menus »** ; bouton **« Évolution du CA par mois »** en bas de l'onglet **Pilotage**. Administrateur et
pharmacien seulement (comme les autres menus du tableau de bord). Écran « Évolution du CA par mois » :

- puces **« N-1 »** (par défaut, comme le web) et **« 3 dernières années »** ; ligne « 2026 comparé à 2025 » ou
  « 2026 comparé à 2025, 2024, 2023 » ;
- carte du cumul : « Cumul de janvier à octobre 2026 », montant, puis pour chaque année comparée « 2025, même période :
  … F » avec l'écart (flèche, couleur et texte « +6,2 % par rapport à 2025 »), « Année 2025 entière : … F » ;
  « Novembre en cours : … F (non comparé) » ;
- courbes : 2026 en trait plein bleu nuit (mois clos seulement), 2025 en pointillés brique, 2024 vert, 2023 indigo
  (couleur ET trait distincts, contraste ≥ 3:1) ; légende ; valeurs au toucher ;
- « Mois par mois » : une carte par mois, « 2026 : … F », puis « 2025 : … F +4,1 % » pour chaque année comparée ; mois
  en cours « (en cours) » sans écart, mois à venir « à venir » ;
- ⟳ relit le serveur (`frais=1`) ; serveur sans cette route : « Indisponible sur ce serveur — Disponible avec une
  version plus récente du serveur. » (retenu 24 h pour ce serveur, Réessayer relit) ; autres erreurs : messages
  habituels avec Réessayer.

Montants au format de l'application (« 18 520 300 F »). Lisible sur Sunmi (360 dp), téléphone, tablette, texte ×1,3.

## 4. Technique

- `lib/nouvelle_interface/vague4/donnees_ca_mensuel.dart` : lecture tolérante, assemblage, écarts, cache court
  (5 min) partagé entre N-1 et 3 ans (la bascule ne relit que N-2), lectures abandonnées à la fermeture de l'écran
  (`http.AbortableRequest`), 404 retenu par `RoutesServeur` (nouvelles absences par nom, état 3.17.x conservé).
  Réponse de 24 nombres : décodée sur le fil de l'interface (bien en dessous du seuil de `getLourd`).
- `lib/nouvelle_interface/vague4/ca_mensuel_vague4.dart` : écran ; `menus.dart` : menu ; `pilotage_vague2.dart` :
  bouton.
- Démonstration et faux serveur : `lib/demo/donnees/donnees_3_19_0.dart` (montants fictifs déterministes, même
  contrôle de l'année que le serveur).

## 5. Tests

`unitaires/retours_3_19_0_test.dart`, `integration/retours_3_19_0_test.dart`, `e2e/parcours_3_19_0_test.dart`,
`ergonomie/retours_3_19_0_test.dart` (+ cas « 3.19.0 » de `affichage_nouvelle_interface_test.dart`),
`performance/retours_3_19_0_test.dart`, `reseau/retours_3_19_0_test.dart` ; captures `captures_3_19_0_test.dart`.
