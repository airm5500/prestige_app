# Versions publiées sur le magasin Sunmi — Prestige Pharmacien

Ce fichier est **lu par le test** `test/non_regression/version_sunmi_test.dart` : la ligne `minimum_sunmi:`
ci-dessous est la dernière version publiée sur le magasin Sunmi. Garder son format exact
(`minimum_sunmi: X.Y.Z+N`, ou `minimum_sunmi: aucune` tant que rien n'est publié).

**Prestige Pharmacien : pas encore publié sur Sunmi.**

minimum_sunmi: aucune

## Dernières versions publiées sur Sunmi

| Version | versionCode | Date de publication | Remarque |
|---|---|---|---|
| — | — | — | aucune publication pour l'instant |

Version en préparation (pas encore publiée) : **3.22.0+67** (`pubspec.yaml`) : point de caisse à heures fixes (demande du pharmacien) — notification aux heures choisies dans les réglages (désactivée par défaut) ; Android : chiffres du jour lus en arrière-plan par la route du récap de caisse avec la session courante (« Point de caisse 12 h : 1 234 500 F »), montant masqué sur l'écran verrouillé sauf réglage, annonce sans montant si la lecture échoue ; iPhone : notification quotidienne au texte fixe ; toucher la notification ouvre le récap de caisse (`docs/NOTE_VERSION_3.22.0.md`) ; 3.21.0+66 : messagerie entre collègues (cahier `docs/serveur/CAHIER_MESSAGERIE_MOBILE_2026-12-21.md`, lots M1 et M2) — menu « Messages » avec la pastille des non-lus (si le serveur a la messagerie), conversations, fil, nouveau message, états d'envoi, bandeau au premier plan, « Échanges de… » en lecture seule pour le pharmacien et l'administrateur, en mode compatible avec le serveur actuel (aucun appel à `a-signaler`), file non envoyée et brouillons chiffrés sur le téléphone, effacés à la déconnexion (`docs/NOTE_VERSION_3.21.0.md`) ; 3.20.1+65 : paquet Google Play en SDK minimum 24 (Android 7.0), exigé par la protection automatique Play (la Play Console refusait l'App Bundle en 21) ; APK (Sunmi, PC du pharmacien) toujours en SDK minimum 21, aucun autre changement (`docs/NOTE_VERSION_3.20.1.md`) ; 3.20.0+64 : menu « Ressources humaines » (demande du pharmacien) — onglets « Présence du jour » (vue Jour des Présences) et « Congés et absences » (demandes en attente avec Valider / Refuser si le serveur dit que le compte en a le droit, confirmation dans le bouton ; traitées et absences du mois), routes existantes du serveur (`GET /rh/presence`, `/rh/droits`, `/rh/absences`, `POST /rh/absences/{id}/decision`), menu visible selon les droits RH appris pendant la session ; construction iOS avec Xcode 27 (macOS 26, repli Xcode 26 avec avertissement) (`docs/NOTE_VERSION_3.20.0.md`) ; 3.19.0+63 : écran « Évolution du CA par mois » (demande du pharmacien) — CA mois par mois de l'année en cours comparé à N-1 (par défaut, comme le tableau de bord web) ou aux 3 dernières années, même route et mêmes chiffres que le web (`GET /tableau-bord/evolution`), menu de l'onglet Analyses et de « Tous les menus », bouton de l'onglet Pilotage, démonstration comprise (`docs/NOTE_VERSION_3.19.0.md`) ; 3.18.2+62 : refus 423 « heure du serveur fausse » (demande 73, serveur du 29/10) — le message destiné aux applications (`msgAppli`) s'affiche à la place de celui du web (qui parle du bouton « Mettre à jour ») ; sans `msgAppli`, `msg` comme avant ; rien d'autre ne change (`docs/NOTE_VERSION_3.18.2.md`) ; 3.18.1+61 : serveur dont l'heure est fausse (refus 423 de toute écriture, serveur du 24/11) — le message du serveur s'affiche tel quel (jamais « serveur injoignable » ni « erreur inconnue »), aucune relance, bandeau sur l'écran de connexion si le serveur signale son heure fausse (`docs/NOTE_VERSION_3.18.1.md`) ; 3.18.0+60 : mode démonstration — « Essayer la démonstration » sur le premier écran, la connexion et l'écran « serveur injoignable », données fictives servies sans réseau, écritures refusées, rien d'enregistré (`docs/NOTE_VERSION_3.18.0.md`) ; 3.17.2+59 : `tableau-bord/version` sans session (`success: false`) n'est plus prise pour un serveur antérieur — rien n'est retenu, nouvel essai à la connexion suivante (`docs/NOTE_VERSION_3.17.2.md`) ; 3.17.1+58 : retour du serveur du 20/11 sur les demandes 67 et 68 (CA crédit : repère `luLe` entre les pages, tiers payants retenus ; routes annoncées par `tableau-bord/version`, essai de `/tableau-bord/tva` retenu 24 h) et Analyse Article : fiche ouverte tout de suite, analyse ensuite (`docs/NOTE_VERSION_3.17.1.md`) ; 3.17.0+57 : réponse du serveur aux demandes 67 et 68 — CA crédit paginé par le serveur et carte TVA de l'accueil par `/tableau-bord/tva`, effectifs au déploiement serveur, comportement 3.16.0 sinon (`docs/NOTE_VERSION_3.17.0.md`) ; 3.16.0+56 : retours du pharmacien du 20/11/2026 — adresse par défaut 192.168.1.50:8080, Analyse article et État de stock plus rapides, indicateur de défilement, CA crédit et accueil plus rapides (`docs/NOTE_VERSION_3.16.0.md`) ; 3.15.1+55 : Péremptions courtes, statut en lecture seule si le serveur dit que le compte n'a pas le droit (`docs/NOTE_VERSION_3.15.1.md`) ; 3.15.0+54 : carte « Affluence (jour × heure) » du tableau de bord, écran « Péremptions courtes » (`docs/NOTE_VERSION_3.15.0.md`) ; 3.14.1+53 : synchronisation serveur du 19/10/2026 (pointage BL par groupe : pièces pointées / à pointer de chaque grossiste) ; 3.14.0+52 : rappels « Racheté » à la main, ajustements
par pages au défilement (serveur du 19/10/2026, `docs/NOTE_VERSION_3.14.0.md`). Précédentes livraisons :
3.13.1+51 : API cible 36 pour le seul paquet Google
Play ; APK (Sunmi, PC du pharmacien) en API 35 comme avant (`docs/NOTE_VERSION_3.13.1.md`). Précédentes livraisons :
3.13.0+50 : diffusion Google Play (test interne),
clé d'envoi (repli sur la clé debug sans elle : APK Sunmi construits sur le PC inchangés), targetSdk 36
(`docs/NOTE_VERSION_3.13.0.md`, `docs/android/README.md`). Précédentes livraisons : 3.12.1+49 : iOS 15 au minimum (TestFlight),
Android inchangé (`docs/NOTE_VERSION_3.12.1.md`). Précédentes livraisons : 3.12.0+48 : iPhone et iPad (TestFlight) et
**nouvel identifiant Android `com.dici.prestige_app`** (avant : `com.example.prestige_app`). **Attention : c'est une
nouvelle application pour Android et pour le magasin Sunmi** — elle ne met pas à jour l'ancienne : l'installer,
ressaisir l'adresse du serveur et les réglages (liste dans `docs/NOTE_VERSION_3.12.0.md`), puis désinstaller l'ancienne
Prestige Pharmacien. Sur le magasin Sunmi, la publier comme une nouvelle application (nouveau nom de paquet).
Précédentes livraisons : 3.11.2+47 : Détail CA, « Jour par jour » :
% d'évolution du Total par rapport au jour précédent (`docs/NOTE_VERSION_3.11.2.md`). Précédentes livraisons :
3.11.1+46 : retours du pharmacien sur la 3.11.0
(fréquentation horaire : part du CA, tranches de 1 h ou 2 h, plage d'heures, écart avec la veille en couleur ;
chiffres du tableau de bord pour Aujourd'hui / Hier / un jour choisi ; évolution jour par jour du CA par emplacement ;
camembert et barres de la Balance vente / caisse, `docs/NOTE_VERSION_3.11.1.md`). Précédentes livraisons : 3.11.0+45 : tableau de bord en page d'accueil,
écran de chargement « Prestige Pharmacien », Balance vente / caisse, Sur-stocks, cloche (avoirs, saisies en périmés),
menus réunis « Détail | Synthèse », sélecteur de période, corrections du CA par emplacement et du Pilotage
(`docs/NOTE_VERSION_3.11.0.md`). Précédentes livraisons : 3.10.3+44 : deux messages distincts « Serveur
injoignable » / « Serveur indisponible » (connexion, démarrage, modules ; `docs/NOTE_VERSION_3.10.3.md`). Précédentes
livraisons : 3.10.2+43 : « Serveur indisponible, veuillez
réessayer » à la connexion pendant un redéploiement de Prestige (`docs/NOTE_VERSION_3.10.2.md`). Précédentes livraisons :
3.10.1+42 : réponses du pharmacien sur la 3.10.0
(P4 par défaut, réglage « Style des icônes » visible pour l'administrateur et le pharmacien, demande serveur du montant
par grossiste à transmettre, `docs/NOTE_VERSION_3.10.1.md`). Précédentes livraisons : 3.10.0+41 (décisions du
pharmacien : icônes
illustrées P4, trois dispositions des menus de l'accueil réservées à l'administrateur ou au pharmacien, Pointage BL par
grossiste ou par groupe) et réponse du serveur intégrée avec repli (`docs/NOTE_VERSION_3.10.0.md`). Précédentes
livraisons : 3.9.1+40 (tests de performance et réseau, rapport de tests de livraison, corrections des défauts qu'ils
ont révélés, `docs/NOTE_VERSION_3.9.1.md`),
3.9.0+39 (retours du pharmacien sur la nouvelle interface : Suivi 20/80 « Tous », Fiche Article retirée, recherche
« contient » de l'onglet Analyses, Pointage BL, menus par pages, propositions de couleurs, `docs/NOTE_VERSION_3.9.0.md`),
3.8.1+38 (Suivi 20/80 « Nombre d'articles » appliqué, `docs/NOTE_VERSION_3.8.1.md`),
3.8.0+37 (réponses aux questions des notes 3.3.0, 3.4.0, 3.5.0 et 3.7.0, `docs/NOTE_VERSION_3.8.0.md`),
3.7.0+36 (réglage « Taille de l'écran », `docs/TAILLE_ECRAN.md`, `docs/NOTE_VERSION_3.7.0.md`),
3.6.1+35 (retours du pharmacien sur le lot 4, `docs/NOTE_VERSION_3.6.1.md`),
3.6.0+34 (lot 4 de la refonte, « le reste », `docs/NOTE_VERSION_3.6.0.md`),
3.5.0+33 (lot 3, analyses, `docs/NOTE_VERSION_3.5.0.md`), Précédentes livraisons : 3.4.0+32 (vague 3, `docs/NOTE_VERSION_3.4.0.md`), 3.3.0+31 (lot 2 de la refonte, `docs/NOTE_VERSION_3.3.0.md`),
3.2.1+30 (Mobile Money du Détail CA, `docs/NOTE_VERSION_3.2.1.md`), 3.2.0+29 (vague 2, `docs/NOTE_VERSION_3.2.0.md`),
3.1.0+28 (lot 1 et vague 1, `docs/NOTE_VERSION_3.1.0.md`).

## Les 3 règles (permanentes)

1. **Une seule source : `pubspec.yaml`** (`version: X.Y.Z+N`). Gradle la reprend
   (`versionCode = flutter.versionCode`, `versionName = flutter.versionName` dans `android/app/build.gradle.kts`),
   **aucun numéro en dur** (ni dans Gradle, ni dans le code : l'application lit sa version à l'exécution avec
   `package_info_plus`, voir `lib/version_app.dart`).
2. **X.Y.Z jamais inférieur** (comparaison nombre par nombre : 3.10.0 > 3.9.9) à la dernière version publiée sur
   Sunmi ; **+N strictement supérieur** au versionCode publié (sinon le magasin refuse la mise à jour). Tant que
   `minimum_sunmi: aucune`, seules la règle 1 et le format `X.Y.Z+N` sont contrôlés.
3. **Chaque livraison augmente +N d'au moins 1** (même pour un APK de test remis à une pharmacie).

## Marche à suivre à chaque publication sur Sunmi

1. Avant de construire : augmenter `version:` dans `pubspec.yaml` (au moins +1 sur N ; X.Y.Z selon les nouveautés).
2. Construire l'APK (`flutter build apk --release`, ou télécharger l'artefact de la CI) et vérifier la version
   affichée en bas de l'écran de connexion et dans les Réglages (« Version X.Y.Z+N »), dans les deux interfaces.
3. Après la publication sur le magasin Sunmi : **mettre à jour ce fichier** — ajouter la ligne en haut du tableau
   (version, versionCode, date), remplacer `minimum_sunmi: aucune` par la version publiée (`minimum_sunmi: X.Y.Z+N`)
   et retirer la phrase « pas encore publié ».
4. Lancer `flutter test test/non_regression/version_sunmi_test.dart` : il échoue si `pubspec.yaml` n'est pas
   au-dessus de `minimum_sunmi`, si N n'est pas strictement supérieur, si le format `X.Y.Z+N` manque ou si Gradle
   contient un `versionCode` / `versionName` en dur. La livraison suivante devra donc d'abord augmenter N.
