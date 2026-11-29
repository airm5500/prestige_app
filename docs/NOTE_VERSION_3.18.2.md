# Prestige Pharmacien 3.18.2+62 — refus 423 « heure du serveur fausse » : message destiné aux applications (demande 73)

## Numéro de version

**3.18.2+62** : 3.18.2 parce qu'il s'agit d'une adaptation de la 3.18.1 à la réponse du serveur (aucun écran nouveau),
62 parce que le numéro de build augmente de 1. Rien n'a encore été publié sur Sunmi (`docs/VERSIONS_SUNMI.md`).

## 1. Réponse du serveur (branche `integration/recette-2026-10-29`, commit `936be80`, lue en lecture seule)

Le refus de toute écriture tant que l'heure du serveur est fausse (**HTTP 423**) porte désormais un champ de plus :

```json
{"success": false, "horlogeBloquee": true,
 "msg": "Opération refusée : l'heure du serveur est fausse. Faites « Mettre à jour » ou appelez l'administrateur pour remettre l'heure dans Windows.",
 "msgAppli": "Opération refusée : l'heure du serveur Prestige est fausse. Demandez à l'administrateur de la remettre à l'heure."}
```

Le bouton « Mettre à jour » n'existe que sur le web : `msg` ne convient pas à l'application.

## 2. Ce qui change

`lib/services/api_service.dart` (`ApiService.messageHorloge`, seul point de lecture du refus 423) : **`msgAppli` s'il
est présent et non vide** ; sinon `msg` (ou `message`) comme en 3.18.1 ; sinon « Opération refusée par le serveur
(code 423). ». Un `msgAppli` vide, fait d'espaces ou `null` compte comme absent.

Le message retenu s'affiche aux mêmes endroits qu'en 3.18.1 (titre « Heure du serveur fausse ») : pointage BL
(pointer, séquence, avoir), avis, rappels (marquer, « Racheté », actualiser), péremptions courtes, suggestions
(quantité, retrait d'un article, suppression, deux interfaces), présences (retirer / réactiver un téléphone), ticket Z.

## 3. Ce qui ne change pas

Une requête par action, aucune relance, session gardée ; journal (versions de développement) : le code 423 seulement,
jamais `msg` ni `msgAppli`. Écran de connexion (`horloge/public`) inchangé. Mode démonstration inchangé (aucune
requête, écritures refusées avant tout envoi).

## 4. Tests

`test/reseau/horloge_bloquee_test.dart`, groupe « Demande 73 » : `msgAppli` présent, vide, blanc, `null`, absent, sur
chaque écriture déjà couverte (faux serveur en HTTP réel, données fictives) ; `test/e2e/parcours_horloge_test.dart` :
Pointage BL et suggestion de l'interface d'origine avec `msgAppli` présent (affiché) et vide (`msg`).
