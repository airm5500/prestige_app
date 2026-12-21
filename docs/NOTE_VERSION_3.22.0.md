# Prestige Pharmacien 3.22.0+67 — point de caisse à heures fixes

## Numéro de version

**3.22.0+67** : 3.22.0 parce qu'une fonction nouvelle arrive (réglages, notifications), 67 parce que le numéro de build
augmente de 1. Rien n'a encore été publié sur Sunmi (`docs/VERSIONS_SUNMI.md`).

## 1. La demande

Le pharmacien veut recevoir sur son téléphone, aux heures qu'il choisit (par exemple 12 h, 19 h, 20 h), le point de la
caisse du jour. Désactivé par défaut.

## 2. Ce que voit l'utilisateur

**Réglages → Notifications → « Point de caisse »** (nouvelle interface) ; **Configuration → « Point de caisse »**
(ancienne interface, quand la Configuration est ouverte depuis l'accueil ou la connexion ; pas au tout premier
lancement). L'écran « Point de caisse » :

- **Recevoir le point de caisse** : interrupteur, **désactivé par défaut**. L'activer demande l'autorisation
  d'afficher des notifications (Android 13+ : fenêtre du système ; iPhone : alerte et son).
- **Heures** : liste modifiable (12 h et 19 h proposées au départ) : « Ajouter une heure » (heure et minute, sélecteur
  24 h ; doublon refusé ; 12 heures au plus), corbeille pour retirer une heure.
- **Afficher le montant sur l'écran verrouillé** (Android) : **désactivé par défaut**.
- **État** : notifications bloquées (avec « Autoriser les notifications », puis les réglages de l'application si le
  système ne redemande plus) ; Android 12+ : « Heure exacte » ou « Heure approximative : la notification peut être
  décalée de quelques minutes », avec l'explication et **« Ouvrir le réglage »** (réglage système « Alarmes et
  rappels » de l'application).
- **Bon à savoir** : ce que fait la notification et ce qui se passe sans session ; **« Recevoir un essai maintenant »**
  (même chemin qu'un vrai réveil).
- Chaque changement est enregistré et appliqué tout de suite. En démonstration : « Indisponible en démonstration ».

### Android

À chaque heure choisie, l'application est réveillée en arrière-plan (même fermée), lit les chiffres du jour et
affiche :

> **Point de caisse 12 h**
> 1 234 500 F, 87 ventes

- Montant : ligne « TOTAL (VNO/VO) » du récap de caisse (celle que l'écran d'origine met en avant), à défaut « TOTAL
  ESP » (« Espèces : 980 000 F ») ; journée sans vente : « Aucune vente enregistrée ». Montants **tels que le serveur
  les donne** (aucun recalcul, comme le récap de caisse).
- **Nombre de ventes** : seulement si le serveur le donne dans les totaux du récap (ligne « Nombre de ventes »,
  « NB TICKETS »…). Le serveur actuel ne le donne pas : la notification affiche alors le montant seul (voir § 6).
- **Écran verrouillé** : visibilité privée + version publique **« Point de caisse de 12 h » / « Touchez pour voir »**
  (aucun chiffre), sauf si « Afficher le montant sur l'écran verrouillé » est activé (notification publique).
- **Lecture impossible** (pas de réseau, pas de session, session expirée, droit manquant, serveur injoignable, lent
  au-delà de 20 s, erreur, réponse illisible) : **annonce simple sans montant** « Point de caisse de 12 h » / « Touchez
  pour voir ».
- Une seule notification de point de caisse à l'écran : celle de 19 h remplace celle de 12 h.
- **Heure exacte** si « Alarmes et rappels » est permis (Android 12+ : `SCHEDULE_EXACT_ALARM`, accordée par
  l'utilisateur ; sur Android 14+, refusée par défaut aux nouvelles installations). **`USE_EXACT_ALARM` n'est pas
  demandée** (Google Play la refuse hors applications réveil / agenda). Sinon réveil inexact : « peut être décalée de
  quelques minutes ».
- **Redémarrage du téléphone** : réveils reprogrammés (récepteur `BOOT_COMPLETED` d'android_alarm_manager_plus, activé
  seulement quand un réveil est programmé). **Mise à jour de l'application** : reprogrammés aussi (récepteur
  `MY_PACKAGE_REPLACED`, `ReplanificationApresMiseAJour.kt`). Un réveil dont l'heure est passée de plus de 2 h (téléphone
  éteint à l'heure dite) n'affiche rien et programme seulement le suivant. Tout est aussi replanifié à chaque lancement
  de l'application (seulement si le point de caisse a déjà été réglé sur ce téléphone).
- Le téléphone est gardé éveillé le temps de la lecture (verrou partiel borné à 30 s, permission `WAKE_LOCK`).

### iPhone

iOS ne permet pas d'exécuter du code à heure fixe : une **notification locale quotidienne** est planifiée pour chaque
heure, texte fixe **« Point de caisse de 12 h » / « Touchez pour voir »**, jamais de montant (heure locale du
téléphone : changement d'heure et de fuseau suivis par iOS). Pas de réglage « écran verrouillé » (rien à masquer).
Notifications **locales** seulement : aucune capacité Push, aucun mode d'arrière-plan, rien à ajouter dans Xcode.

### Toucher la notification (Android comme iPhone)

Ouvre le **récap de caisse** (celui de l'interface choisie), **après la connexion si besoin** : application fermée,
elle démarre sur son parcours habituel (configuration, licence, connexion) puis le récap s'ouvre dès l'accueil de la
session ; application ouverte, le récap s'ouvre par-dessus l'écran affiché.

## 3. Session en arrière-plan (comportement retenu)

Étude de l'authentification : la connexion (`POST /user/auth`) renvoie un cookie `JSESSIONID`, gardé dans le stockage
sécurisé (`CookieSecurise`, Keystore / Keychain) et renvoyé à chaque requête ; la déconnexion (bouton, délai
d'inactivité, session expirée) l'efface. « Rester connecté » mémorise le mot de passe dans le stockage sécurisé, mais
**seulement pour pré-remplir l'écran de connexion** : l'application **ne se reconnecte jamais seule** (à chaque
lancement, l'écran de connexion s'affiche).

Donc, comme demandé, **aucun stockage de mot de passe n'est ajouté et aucune reconnexion n'est tentée** : le réveil
utilise **la session courante** (le cookie de la dernière connexion, lu dans le stockage sécurisé, jamais modifié ni
effacé par le réveil). Le mot de passe mémorisé n'est **jamais lu** en arrière-plan.

- Session encore valable sur le serveur → chiffres dans la notification.
- Pas de cookie (déconnexion, jamais connecté), session expirée (401, « Veuillez vous connecter », `{deconnecte:true}`)
  → annonce sans montant ; l'application n'est pas déconnectée pour autant (son propre traitement de la session
  s'applique quand on l'ouvre).
- **Conséquence pratique** : le serveur Prestige (Payara) oublie une session après son délai d'inactivité ; si le
  téléphone n'a pas servi depuis longtemps, ou après une déconnexion, la notification sera l'annonce sans montant.
  Pour avoir les chiffres à coup sûr, il faudrait côté serveur un jeton d'appareil dédié (voir § 6).

## 4. Sécurité

- **Aucun chiffre de caisse gardé** : ni préférences, ni fichier, ni cache ; seule la notification les porte. Les
  préférences ne gardent que les réglages (activé, heures, montant sur l'écran verrouillé).
- **Journal** : seulement la nature d'un échec (« Point de caisse : chiffres non lus (session) ») et la route sans
  paramètres ; jamais de montant, de nom, d'identifiant ni de cookie (vérifié par test). Le greffon natif ne journalise
  rien.
- Écran verrouillé masqué par défaut ; l'annonce sans montant ne contient aucun chiffre de caisse.
- Récepteurs et service Android non exportés ; intention du toucher `FLAG_IMMUTABLE`.

## 5. Brique réutilisable (alertes de messagerie plus tard, pas dans cette version)

- `lib/notifications/notifications_telephone.dart` : canaux (`CanalNotification`, un par sujet : il suffira d'ajouter
  `messagerie`), `NotificationLocale` (titre, texte, version publique, charge du toucher), plateforme remplaçable.
- `lib/notifications/alarmes_arriere_plan.dart` : réveils Android exacts / inexacts, reprogrammés au redémarrage.
- `lib/notifications/ouverture_notifications.dart` : charge → écran, en attente jusqu'à la connexion
  (`OuvreurNotifications` autour de l'accueil d'une session, `main.dart`).
- `packages/notifications_prestige/` : **greffon local** (Java + Swift, aucune dépendance) : notification avec version
  publique de l'écran verrouillé (ce que `flutter_local_notifications` ne sait pas faire), ouverture au toucher, état des
  alarmes exactes et lien vers leur réglage, verrou de veille borné ; iOS : autorisation, notification quotidienne
  planifiée, notification immédiate, toucher.
- Point de caisse : `lib/point_caisse/` (`reglages_point_caisse.dart`, `point_caisse_textes.dart`,
  `recuperation_point_caisse.dart`, `point_caisse.dart`, `reglages_point_caisse_screen.dart`).

## 6. Dépendances, Android, iOS

- **`android_alarm_manager_plus` 4.0.8** (épinglé) : seul moyen d'exécuter du code Dart à heure fixe sur Android. Même
  code que la 5.x, mais sans `androidx.core` 1.16 ni AGP 8.12 (le projet est en AGP 8.7.3 / Gradle 8.12). minSdk 19 :
  compatible avec l'APK (21) et le paquet Google Play (24). Rien sur iOS.
- **Greffon local `notifications_prestige`** : minSdk 21, compileSdk 35, Java 11, aucune bibliothèque ; iOS 12+ (projet :
  15), Swift, framework UserNotifications.
- **Pas** de `flutter_local_notifications` (pas de version publique d'écran verrouillé ; 20.x demande en plus le
  « desugaring » Java), **pas** de `timezone` / `flutter_timezone` (iOS planifie à l'heure locale lui-même).
- `permission_handler` (déjà présent) sert seulement à demander `POST_NOTIFICATIONS` (Android 13+) et à ouvrir les
  réglages de l'application ; Podfile inchangé (aucune autorisation iOS de permission_handler).
- Manifeste : `POST_NOTIFICATIONS`, `SCHEDULE_EXACT_ALARM`, `RECEIVE_BOOT_COMPLETED`, `WAKE_LOCK` ; service et récepteurs
  d'android_alarm_manager_plus ; récepteur `MY_PACKAGE_REPLACED`. Icône des notifications `ic_stat_prestige` (vecteur
  blanc) gardée en release (`res/raw/garder_ressources.xml`).
- Taille de l'APK : effet faible attendu (code natif de deux petits greffons ; `androidx.core` 1.13.1 déjà tiré par les
  greffons existants, `appcompat` passe de 1.6.1 à 1.7.0, `kotlin-stdlib` déjà présent ; R8 retire ce qui ne sert
  pas) ; mesure : artefact `prestige-pharmacien-apk` de la CI comparé à celui de la 3.21.0 (rapport de livraison).

## 7. Ce qui manque côté serveur

1. **Nombre de ventes** dans `POST /caisse/fetch-tickez` (par exemple une ligne de `totaux` « Nombre de ventes ») :
   la notification l'affichera tel quel dès qu'il existe (libellés « Nombre de ventes », « NB VENTES », « NB TICKETS »…
   reconnus). Aujourd'hui : montant seul.
2. **Chiffres sans session ouverte** : une route légère du point de caisse (total du jour, nombre de ventes) autorisée
   par un jeton d'appareil révocable, remis à la connexion, permettrait d'avoir les chiffres même quand la session web
   a expiré — sans garder de mot de passe sur le téléphone.

## 8. Tests

`test/README.md`, ligne « 3.22.0 » : unitaires, intégration (faux serveur en HTTP réel), bout en bout (application
entière, deux interfaces, iPhone), ergonomie (3 tailles × portrait / paysage × texte 1 / 1,3 × deux interfaces × 3
états), performance (une requête par réveil, aucune sans session, aucun appel au lancement sans réglage), réseau (lent,
sans réponse, tronqué, coupé, arrêté, injoignable). Notifications et réveils du téléphone simulés
(`test/support/point_caisse_tests.dart`) ; données de caisse fictives. Attente mise à jour :
`unitaires/android_play_test.dart` (liste exacte des permissions, + 4).

Non vérifiable dans `flutter test` (pas d'appareil) : le réveil réel par Android et l'affichage réel des notifications.
La CI construit l'APK (minSdk 21), l'App Bundle Google Play (minSdk 24, targetSdk 36) et l'application iOS sans
signature : le code natif des deux greffons y est compilé.
