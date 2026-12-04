# Prestige Pharmacien 3.20.0+64 — menu « Ressources humaines » (demande du pharmacien) et Xcode 27

## Numéro de version

**3.20.0+64** : 3.20.0 parce qu'un menu nouveau est ajouté (évolution mineure), 64 parce que le numéro de build
augmente de 1. Rien n'a encore été publié sur Sunmi (`docs/VERSIONS_SUNMI.md`).

## 1. Demande

Un menu **« Ressources humaines »** avec deux onglets : **« Présence du jour »** et **« Congés et absences »**.

## 2. Ce que fait le serveur (lu en lecture seule, aucune modification)

Serveur de référence : branche `PRES-/plan0312-lot-f-facture-ca-500136` (commit 76110a10) ; les mêmes routes, au même
format, existent sur `integration/recette-2026-10-29` (05522384) et `plan/03122026` (0ec04129). Le web les utilise dans
l'écran RH (`view/rh/RhManager.js`, onglets « Présence » et « Congés et absences »). `RhRessource.java`,
`@Path("v1/rh")` :

| Route | Droit | Réponse |
|---|---|---|
| `GET rh/presence?jour=AAAA-MM-JJ` | P_SM_RH | `{success, data: [présence de chaque employé], pointages}` (déjà lue par le menu « Présences ») |
| `GET rh/droits` | P_SM_RH ou P_RH_POINTER | `{success, pointer, gerer (P_SM_RH), valider (P_RH_VALIDER_CONGE, relu en base), photoRetentionJours}` |
| `GET rh/absences?du=&au=[&employeId=][&statut=DEMANDE\|VALIDE\|REFUSE]` | P_SM_RH | `{success, data: [{id, employeId, employe, type, debut, fin, demiJournee, motif, statut, demandeLe, demandePar, decidePar, decideLe, jours}], total}` ; absences qui chevauchent [du, au] ; sans le droit de valider, seulement les demandes du compte |
| `POST rh/absences/{id}/decision?statut=VALIDE\|REFUSE` | P_SM_RH **et** P_RH_VALIDER_CONGE | `{success, message: "Absence validée." / "Absence refusée."}` ; sans le droit : `{success:false, msg:"Vous n'avez pas le droit de valider les congés et absences."}` |

Sans P_SM_RH, Prestige répond `{success:false, msg:"Vous n'avez pas accès aux ressources humaines."}`.
Types : CONGE, PERMISSION, REPOS, MALADIE, AUTRE (`RegleRh.TYPES_ABSENCE`) ; demi-journée : MATIN, APRES_MIDI.

**Aucune demande au serveur** : toutes les routes nécessaires existent.

## 3. Ce que voit l'utilisateur

Menu **« Ressources humaines »** (« Présence du jour, congés et absences »), famille Équipe : accueil, « Tous les
menus », recherche, « Personnaliser l'accueil » ; dans l'onglet **Équipe**, une ligne « Congés et absences » ouvre
directement le second onglet. Le menu « Présences » (Jour, Période, Pointage) reste inchangé.

- **Présence du jour** : la vue « Jour » du menu Présences, réutilisée (compteurs présents / retards / absents /
  anomalies, Aujourd'hui / Hier / calendrier, statut de chaque employé, heure prévue, arrivée, départ, durée, absences
  validées, recherche, tirer pour actualiser, fiche de l'employé) ; ⟳ et réglage du seuil de retard dans la barre.
- **Congés et absences** : compteurs (à valider, validées et refusées du mois) ; **Demandes en attente** (les plus
  anciennes d'abord : employé, type, période, durée, motif, demandée le … par …) ; **Valider** / **Refuser** seulement
  si le serveur dit que le compte a le droit de valider : le premier toucher transforme le bouton en « Confirmer la
  validation » / « Confirmer le refus » (aucune fenêtre, rien n'est envoyé) ; le second envoie la décision, affiche le
  message du serveur et relit les listes ; sans second toucher, le bouton redevient normal après 6 s. Sans le droit :
  « Lecture seule … (Prestige ne montre alors que les demandes de ce compte) ». **Traitées et absences** du mois
  (validées, refusées, décidées le … par …), mois précédent / suivant.
- Serveur sans ces routes (404) : « Disponible avec une version plus récente du serveur. » (et Réessayer) ; droit RH
  absent : « Droit manquant » ; pannes : messages habituels.

## 4. Droits et visibilité du menu

Prestige ne donne pas les droits à la connexion. L'application les apprend **sans requête de plus** à chaque réponse
d'une route RH (présence de l'accueil, Présences, Ressources humaines) et par `GET rh/droits` à l'ouverture de
« Congés et absences » (`lib/presences/droits_rh.dart`) ; tout est oublié à chaque connexion.

- Administrateur et pharmacien : menu visible, sauf dès que le serveur a refusé le droit RH (P_SM_RH).
- Autres profils : menu visible seulement si le serveur a accepté une route RH pendant la session.
- Valider / Refuser : seulement si `valider` est vrai ; un refus du serveur retire les boutons.

Avec un serveur ancien, tout fonctionne comme avant ; seul le nouveau menu montre le message de version.

## 5. Xcode 27 pour l'envoi iOS

Apple (ITMS-90725) : dès avril 2027, SDK iOS 27 (Xcode 27) obligatoire. `ci.yml` (job ios) et `testflight.yml` passent
sur l'image **macos-26** ; `tool/ios/choisir_xcode.sh` prend le Xcode stable le plus récent ≥ 27, sinon ≥ 26 avec un
avertissement (envoi non bloqué), sinon erreur. Le job ios affiche le SDK et le Xcode du paquet produit (`DTSDKName`,
`DTXcode`). Une modification de `testflight.yml` ou du script lance le job **controle** (compilation sans signature,
aucun secret, rien envoyé à Apple) ; l'envoi exige toujours `ios/DEMANDE_TESTFLIGHT`, une étiquette ou le bouton.

## 6. Technique

- `lib/nouvelle_interface/vague4/ressources_humaines_vague4.dart` : écran (deux onglets, `MenuDeuxOnglets`).
- `lib/presences/conges_modeles.dart` (lecture tolérante), `presences_api.dart` (`droits`, `absences`, `decider`,
  droits appris), `droits_rh.dart`, `presence_jour_view.dart` (message 404 et bascule fournis par l'appelant).
- `menus.dart` (menu, `droitRh`), `accueil_nouveau.dart` (redessin sur les droits, onglet Équipe), icône « equipe ».
- Démonstration et faux serveur : `lib/demo/donnees/donnees_3_20_0.dart` (employés et dates fictifs).

## 7. Tests

Unitaires, intégration, e2e (dont démonstration sans réseau), ergonomie (cas « 3.20.0 » : 5 tailles × texte 1 / 1,3),
performance, réseau : `*/retours_3_20_0_test.dart`, `e2e/parcours_3_20_0_test.dart` ; captures
`captures_3_20_0_test.dart` → `docs/maquettes/captures_3_20_0/`. Attentes mises à jour : nombre de menus 37 → 38.
