# Prestige Pharmacien 3.21.0+66 — messagerie entre collègues

## Numéro de version

**3.21.0+66** : 3.21.0 parce qu'une fonction nouvelle arrive (écrans, menu), 66 parce que le numéro de build augmente
de 1. Rien n'a encore été publié sur Sunmi (`docs/VERSIONS_SUNMI.md`).

## 1. La demande

Cahier des charges : `docs/serveur/CAHIER_MESSAGERIE_MOBILE_2026-12-21.md` (copié dans le dépôt). Le pharmacien a
validé toutes les recommandations du § 12 :

| Question | Décision appliquée |
|---|---|
| 1. Alerte application fermée | **pas dans ce lot** (rien en arrière-plan) |
| 2. Discussions WhatsApp | non |
| 3. Tâches en attente | non |
| 4. Groupes sur le téléphone | non (création et modification : web seulement) |
| 5. Droit propre au mobile | non : toute personne connectée écrit, comme sur le web |
| 6. Texte dans une notification du téléphone | sans objet dans ce lot (aucune notification système) |
| 7. Extrait du dernier message | montré **dans l'application** dès que le serveur le donne (`extrait` de `conversations`) |
| 8. « Lu » | seulement pour un message à **une** personne, jamais pour un groupe |
| 10. Conservation sur le téléphone | 30 jours au plus |
| 11. Heure affichée | heure du serveur, telle qu'il la donne |

Périmètre livré : lots **M1** (écrans E1 à E4, pastille, bandeau) et **M2** (« Échanges de… ») du cahier, en **mode
compatible** avec le serveur actuel. La même messagerie est développée en parallèle dans Prestige Vente, avec les mêmes
libellés et les mêmes règles.

## 2. Ce que voit l'utilisateur

- **Menu « Messages »** (famille Équipe ; aussi en tête de l'onglet Équipe ; dans l'ancienne interface, icône dans la
  barre de l'accueil) avec la **pastille** des messages reçus non lus. Visible pour tous les profils, **seulement si le
  serveur a la messagerie** (`GET v1/messages-internes/profil` accepté) ; sinon rien n'apparaît et rien ne plante.
- **E1 Conversations** : une ligne par collègue (nom, extrait si le serveur le donne, sinon « n messages », heure,
  pastille), du plus récent au plus ancien, recherche, bouton « Nouveau message », « Aucun message ».
- **E2 Fil** : bulles reçues à gauche, envoyées à droite, nom du groupe sous une bulle venue d'un groupe, heure,
  « Lu » (message à une personne), séparateurs de jour, zone de saisie en bas au-dessus du clavier, compteur
  « n / 1000 » en points de code (un emoji = 1). La réponse part toujours à la personne du fil (`u:<id>`), même si le
  message reçu venait d'un groupe. Les messages reçus **affichés** passent lus (`POST lus {avec, ids}`), sur le
  téléphone et sur le web. Texte montré tel quel (aucun lien ouvert, aucun HTML).
- **E3 Nouveau message** : recherche d'un collègue ou d'un groupe (nombre de membres actifs). Un envoi à un groupe
  affiche « Envoyé à n personnes » (il n'existe pas de fil de groupe sur le serveur : les réponses arrivent dans le fil
  de chaque personne).
- **E4 États d'envoi** (dans le fil) : « Envoi… », « Non envoyé » avec « Renvoyer » (même clé `X-Client-Ref`),
  « Modifier », « Supprimer » (confirmé dans le bouton : « Confirmer ? »). Un refus du serveur (texte, collègue
  désactivé, groupe supprimé) remet le texte dans la zone de saisie, avec le message du serveur sous le champ.
- **Bandeau** dans l'application au premier plan : « Awa Fictive · Nouveau message » (ou l'extrait si le serveur le
  donne), 3 au plus puis « + n nouveaux messages », durée `duree` du profil (0 = jusqu'à la fermeture), ne prend
  jamais le focus (une saisie continue) ; touché, il ouvre le fil.
- **E5 « Échanges de… »** (pharmacien, administrateur : `voitTout`) : choix d'un collègue (`utilisateurs`), ses
  conversations (`conversations?de=`), puis un fil **en lecture seule** (`fil?avec=&de=`) : bandeau « Lecture seule :
  rien n'est marqué lu », aucune zone de saisie, **aucun** appel `lus` ni `lu`. Un refus
  `{success:false, interdit:true}` est affiché tel quel, sans déconnexion.

## 3. Mode compatible et bascule

Le serveur actuel (`integration/recette-2026-10-29`, relu le 21/12/2026) n'a pas encore les ajouts du cahier (§ 6.2).
Tant que `profil` n'a pas `version >= 1` :

| Sujet | Mode compatible (serveur actuel) | Serveur évolué (`version >= 1`) |
|---|---|---|
| Nouveaux messages, pastille | `GET conversations` toutes les 15 s au premier plan et au retour au premier plan (ne marque rien) ; pastille = somme des `nonLus` ; un `nonLus` qui augmente = bandeau | `GET a-signaler?canal=mobile` (signalement propre au téléphone, extrait du texte) |
| `a-signaler` | **jamais appelé** (il volerait les toasts du poste web) | `canal=mobile` seulement |
| En-tête `X-Appareil` | jamais | sur chaque appel (session absente = 401) |
| Session absente | 200 `{deconnecte:true}` → traitement habituel de la session (écran de connexion, message) | 401 → même traitement |
| Fil | 500 derniers | pages de 50, anciennes chargées en remontant (`avant=`) |
| Sans réseau | « Non envoyé », renvoi **à la main** (le serveur actuel ignore `X-Client-Ref` : un renvoi automatique après une réponse perdue pourrait doubler le message) ; `X-Client-Ref` envoyé quand même | « En attente d'envoi », renvoi **automatique** avec la même clé |
| `lus` | `{avec, ids}` limité aux messages affichés | idem |

La détection (`ProfilMessagerie.evolue`) et le point de bascule (`Messagerie.interroger`, `Messagerie.envoyerFile`,
`MessagerieApi.entetes`, `MessagerieApi.fil`) sont testés contre la messagerie fictive en `version: 1`. `profil` en
404 (ou une réponse qui n'est pas un profil) : messagerie absente, menu masqué, aucune autre requête.

## 4. Stockage et sécurité

- Sur le téléphone : **seulement** la file des messages non envoyés et les brouillons, dans le stockage chiffré
  (`flutter_secure_storage`, déjà utilisé pour le cookie de session), sous une seule clé, liés au compte (`moi`) et au
  serveur (adresse active). Effacés à la déconnexion (`AuthProvider.forceLogout`), au changement de compte ou de
  serveur, et après 30 jours (à l'ouverture et au lancement de l'application). Les conversations et les fils sont
  toujours relus au serveur.
- Le texte d'un message n'est **jamais** journalisé (journal : opération et type d'erreur seulement ; vérifié par test).
- L'expéditeur n'est jamais envoyé : le serveur prend l'utilisateur de la session.
- Aucune nouvelle dépendance (UUID de `X-Client-Ref` tiré par `Random.secure`).

## 5. Fichiers

- `lib/messagerie/` : `messagerie_modeles.dart` (lecture des réponses, règles du texte), `messagerie_api.dart`
  (routes), `messagerie.dart` (état de la session, interrogation, bandeaux, envoi), `messagerie_stockage.dart`
  (stockage chiffré), `veille_messagerie.dart` (interrogation au premier plan, bandeaux), `pastille_messages.dart`,
  `conversations_screen.dart` (E1, E5), `fil_screen.dart` (E2, E4), `nouveau_message_screen.dart` (E3),
  `echanges_de_screen.dart` (E5).
- `lib/services/api_service.dart` : en-têtes par appel (`X-Client-Ref`, `X-Appareil`) ; `{deconnecte:true}` traité
  comme une session absente ; `/messages-internes/profil` route sondée (404 sans vérification `/officine`).
- `lib/main.dart` (veille de la messagerie pendant la session), `lib/providers/auth_provider.dart` (effacement à la
  déconnexion, purge au lancement), `lib/nouvelle_interface/menus.dart`, `accueil_nouveau.dart`, `composants.dart`
  (pastille), `icones_illustrees.dart` (icône « memo », déjà embarquée), `lib/screens/home_screen.dart` (ancienne
  interface).
- `lib/demo/serveur_fictif.dart` : en-têtes reçus gardés dans le journal des requêtes (tests), contrôle de session
  réutilisable. Le mode démonstration n'a pas de messagerie (le menu n'y apparaît pas).

## 6. Ce qui manque côté serveur

Ce qui est déjà au cahier (§ 6.2 et 6.3 : `version`, `extrait`, pagination et curseur du fil, `X-Client-Ref`,
`a-signaler?canal=mobile`, 401 avec `X-Appareil`, `depuis`, `non-lus`) est attendu tel quel. En plus du cahier :

1. **Relevé léger pour le mode compatible** : faute de route légère, l'application relit `conversations` (jusqu'à
   500 lignes) toutes les 15 s pour voir arriver un message ; une empreinte (`nonLus`, date et identifiant du dernier
   message reçu) éviterait ce volume. `non-lus` du cahier ne donne que le nombre : il ne dit pas de qui vient le
   nouveau message.
2. **« Lu » de mes messages** : un message lu par le destinataire ne change ni `dernier` ni `total` de
   `conversations` ; « Lu » n'apparaît qu'à la réouverture (ou à l'actualisation) du fil. `depuis` (cahier) le
   couvrira s'il renvoie bien les changements de `lu_le` des messages ENVOYÉS.
3. **Envois à un groupe** : aucun fil de groupe sur le serveur (un fil est entre deux personnes) ; après avoir quitté
   l'écran, l'auteur ne retrouve son message que dans le fil de chaque destinataire.
4. **`conversations?de=`** : `nonLus` y compte les non-lus de l'utilisateur lu (pas ceux du pharmacien) ; l'écran
   « Échanges de… » les montre comme tels.

## 7. Tests

`test/README.md`, ligne « 3.21.0 » : unitaires, intégration (messagerie fictive fidèle au code du serveur,
`test/support/faux_messagerie.dart`), bout en bout en HTTP réel, ergonomie (3 tailles × portrait / paysage × texte
1 / 1,3), performance (fil de 500 messages), réseau. Attentes existantes mises à jour : 39 menus, « Messages » absent
sans messagerie, plafonds de requêtes de la connexion + 1 (`GET /messages-internes/profil`).
