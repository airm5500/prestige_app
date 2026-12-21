# Cahier des charges : la messagerie dans les applications mobiles « Prestige Pharmacien » et « Prestige Vente »

**Date** : 21/12/2026
**Destinataires** : l'équipe mobile (applications `prestige_app`, dite « Pharmacien », et `prestige_vente_app`, dite
« Vente ») et le développeur du serveur Prestige.
**Statut** : analyse et proposition. Rien n'est codé. Les choix à trancher sont listés au § 12, chacun avec une
recommandation.

---

## 1. Le but

Sur le web, les collègues d'une officine s'écrivent déjà : à une personne ou à un groupe (« Caisse », par exemple).
Un message reçu s'affiche dans un toast, une pastille compte les non-lus, et le pharmacien peut relire les échanges de
tout le monde.

Mais une partie de l'équipe travaille sur téléphone : vendeurs en rayon, préparateurs, pharmacien hors du comptoir.
Ils ne voient pas ces messages. Le but est de leur donner **la même messagerie dans les deux applications mobiles**,
avec les mêmes données et les mêmes règles :

- un message écrit sur le web est lu sur le téléphone, et l'inverse ;
- un message lu d'un côté est lu de l'autre ;
- les non-lus sont les mêmes partout ;
- aucune nouvelle règle de droit n'est inventée côté mobile.

Ce qui n'est **pas** le but : un service de discussion grand public, des appels, des pièces jointes ou des messages aux
patients (voir § 12, question 2, pour les discussions WhatsApp avec les clients).

---

## 2. Ce qui existe déjà (relu dans le code le 21/12)

> **Attention, branche** : la messagerie entre collègues a été fusionnée le 16/12 (fusion `14295e191`) sur la branche
> d'intégration `integration/recette-2026-10-29`. Elle n'est **pas encore** sur `claude/new-session-xm8ptu`. Les
> essais mobiles doivent viser un serveur déployé depuis une branche qui la contient. Les chemins ci-dessous sont
> ceux de cette branche.

### 2.1 Côté web

| Élément | Où | Rôle |
|---|---|---|
| Onglet « Messages » du menu « Tâches en attente » | `src/main/webapp/general/app/view/commandemanagement/MessagesInternes.js` | liste des conversations, fil, saisie, groupes, « Échanges de » (pharmacien) |
| Icône et pastille de l'en-tête | `app/view/Header.js`, `resources/css/header.css` | nombre de non-lus ; un clic ouvre l'onglet |
| Toasts | `resources/js/toasts-internes.js` | interroge `a-signaler` toutes les 10 s ; 3 toasts au plus par tour ; durée réglable |
| Tâches en attente | `app/view/commandemanagement/TachesInternes.js` | tâches du système (déconditionnement, prix modifié, vente à stock nul), signalées aussi par toast |

### 2.2 Côté serveur : API REST `v1/messages-internes`

Fichier : `src/main/java/rest/MessagesInternesRessource.java`. Service : `rest/service/impl/messages/MessageInterneService.java`.
Règles sans base : `rest/service/impl/messages/MessagesInternes.java`.

Toutes les routes passent par la **session habituelle** (cookie `JSESSIONID`), comme les autres routes nouvelles des
applications mobiles. L'utilisateur est toujours celui de la session : aucun identifiant d'expéditeur n'est lu dans le
corps.

| Route | Rôle | Réponse utile |
|---|---|---|
| `GET profil` | qui je suis, ce que je vois | `moi`, `nom`, `voitTout`, `tachesDroit`, `duree` |
| `GET destinataires?query=` | collègues actifs et groupes à qui écrire | `data[]` : `cle` (`u:<id>` ou `g:<id>`), `nom`, `type`, `membres` ; 50 groupes et 100 collègues au plus |
| `GET utilisateurs?query=` | utilisateurs actifs (choix des membres d'un groupe) | `data[]` : `id`, `nom` ; 300 au plus |
| `GET conversations[?de=]` | collègues avec qui j'ai échangé | `data[]` : `avec`, `nom`, `dernier`, `total`, `nonLus` ; 500 au plus |
| `GET fil?avec=[&de=]` | fil entre deux personnes, du plus ancien au plus récent | `data[]` : `id`, `expediteur`, `destinataire`, `de`, `a`, `groupe`, `texte`, `creeLe`, `luLe`, `lu`, `sens` (`envoye` / `recu`) ; **500 derniers, sans pagination** |
| `POST envoyer` `{destinataire, texte}` | envoi à un collègue ou à un groupe | `id`, `destinataires` (nombre), `groupe` |
| `POST lus` `{avec, ids?}` | marque lus mes messages reçus de ce collègue ; `ids` = ceux affichés (500 au plus) | `marques`, `nonLus` |
| `POST {id}/lu` | marque lu un message (clic sur un toast) | `marques`, `avec`, `nonLus` |
| `GET a-signaler` | messages et tâches à signaler, nombre de non-lus | `messages[]` (extrait de 200 caractères), `taches[]`, `nonLus`, `duree`, `tachesDroit` |
| `GET groupes` | groupes et leurs membres | `data[]` : `id`, `nom`, `creePar`, `createur`, `membres[]`, `noms` |
| `POST groupes` `{id?, nom, membres[]}` | crée ou modifie un groupe | `id`, `membres` |
| `POST groupes/{id}/supprimer` | supprime un groupe | — |

Routes voisines : `v1/taches-internes` (liste, `compteur`, `rapport`, `{id}/faite`), sous le droit
`P_SM_TACHES_INTERNES`.

### 2.3 Les données (migration `V8.7.1__messages_internes_toasts.sql`)

| Table | Contenu |
|---|---|
| `t_message_interne` | un message : expéditeur, texte (1 000 caractères au plus), groupe visé et nom du groupe à l'envoi, date à la milliseconde |
| `t_message_interne_dest` | une ligne par destinataire ; un groupe est éclaté à l'envoi entre ses membres actifs, sans l'expéditeur ; `signale_le` (toast montré une fois), `lu_le` (lu) |
| `t_groupe_utilisateur`, `t_groupe_utilisateur_membre` | groupes et membres |
| `t_tache_interne_signal` | tâche déjà signalée par toast à un utilisateur |
| `t_parameters.KEY_NOTIFICATION_DUREE_TOAST` | durée des toasts, 0 à 600 s, 45 par défaut, 0 = jusqu'à la fermeture |

### 2.4 Les règles déjà en place (à garder telles quelles)

- Un message vide ou de plus de 1 000 caractères est refusé, et rien n'est envoyé.
- Un message à un groupe part aux membres **actifs** au moment de l'envoi, une seule fois chacun, jamais à l'expéditeur.
  Un membre ajouté plus tard ne reçoit pas les anciens messages.
- Chacun lit ses propres échanges. Le pharmacien, l'administrateur et le super administrateur (`voitTout`) lisent ceux
  des autres **sans les marquer lus**.
- Un groupe est modifié ou supprimé par son créateur, ou par un profil `voitTout`.
- Les tâches ne sont signalées qu'à qui a le droit `P_SM_TACHES_INTERNES`, et jamais à leur auteur.
- **Le texte d'un message n'est jamais journalisé.** Les traces ne portent que l'opération et des identifiants.

### 2.5 Côté mobile, ce qui existe et peut servir

- Connexion par session (`v1/user/auth`, badge `v1/user/auth-badge`), droits par `GET v1/user/droits`, déconnexion
  par `POST v1/user/logout` (voir `DEMANDE_SESSION_MOBILE_VENTES.md`).
- En-têtes déjà en usage : `X-Client-Ref` (anti-doublon, table `mobile_client_ref`), `X-Appareil`, `X-Poste`,
  `X-Officine`, `X-Saisie-Le`, `X-Prestige-Utilisateur` (voir `SYNCHRONISATIONS_TERMINAUX_EQUIPE_MOBILE.md`).
- Annonce des capacités : `GET v1/app-vente/capacites`.
- Forme des refus : 401 = session absente, 403 `{interdit:true}` = droit manquant (ne pas déconnecter), 200
  `{success:false, msg}` = refus métier.

### 2.6 Ce qui manque pour le mobile

| Manque | Pourquoi c'est un problème sur téléphone |
|---|---|
| **Un seul signalement par message, tous écrans confondus** (`signale_le`) | Le premier qui interroge `a-signaler` « prend » le toast. Si le téléphone interroge aussi, le poste ne montre plus le toast, et l'inverse. |
| **Pas de pagination ni de reprise** sur `fil` (500 derniers, toujours en entier) | Trop lourd à chaque ouverture sur réseau faible ; impossible de ne demander que les nouveaux messages. |
| **Dates à la seconde, sans fuseau** (`yyyy-MM-dd HH:mm:ss`) | Deux messages de la même seconde ne se départagent pas ; une reprise « depuis » peut perdre ou doubler un message. |
| **Pas d'anti-doublon sur `envoyer`** | Un envoi rejoué après une coupure réseau crée deux messages. |
| **Session absente = 200 `{deconnecte:true}`**, pas 401 | Différent de la règle des autres routes mobiles. |
| **Aucune notification poussée** (aucune trace de service de notification poussée dans le serveur) | Application en arrière-plan : rien n'avertit l'utilisateur. |
| **Pas d'annonce de la messagerie** dans les capacités | L'application ne sait pas si le serveur de l'officine l'a. |

---

## 3. Le périmètre par application

| Fonction | Prestige Pharmacien | Prestige Vente | Remarque |
|---|---|---|---|
| Liste des conversations, non-lus | oui | oui | |
| Lire un fil, répondre | oui | oui | |
| Écrire à un collègue ou à un groupe | oui | oui | |
| Pastille du nombre de non-lus | oui | oui | sur l'icône de la messagerie |
| Alerte d'un nouveau message (bandeau dans l'application, notification du téléphone) | oui | oui | § 7 |
| « Échanges de » : lire les échanges d'un autre | oui, si `voitTout` | non | lecture seule, sans marquer lu |
| Créer, modifier, supprimer un groupe | question 4 | non | recommandé : web seulement au départ |
| Tâches en attente (liste, « Fait ») | question 3 | non | recommandé : lot 2 |
| Envoi hors ligne (file d'attente) | oui | oui | § 8 |
| Discussions WhatsApp avec les clients | question 2 | non | autre fonction, autre droit |

Aucun nouveau droit n'est nécessaire pour les messages : sur le web, toute personne connectée peut écrire. Les deux
applications suivent la même règle (question 5 si l'officine veut un droit d'accès).

---

## 4. Les parcours utilisateur

### P1. Recevoir un message, application ouverte

1. Awa, à la caisse du web, écrit à Koffi : « Il reste du Doliprane en réserve ? ».
2. Sur le téléphone de Koffi (Prestige Vente, ouverte), un bandeau en haut de l'écran affiche « Awa : Il reste du
   Doliprane… » pendant la durée réglée (`duree`). La pastille passe à 1.
3. Koffi touche le bandeau : le fil avec Awa s'ouvre. Les messages affichés passent lus. La pastille revient à 0 sur
   le téléphone **et** sur le web.
4. Une vente en cours n'est jamais interrompue : le bandeau ne prend pas le focus et ne ferme pas l'écran de vente.

### P2. Recevoir un message, application fermée ou en arrière-plan

1. Le téléphone affiche une notification système « Nouveau message de Awa », **sans le texte** (recommandation,
   question 6).
2. Un toucher ouvre l'application. S'il faut se reconnecter, le fil s'ouvre après la connexion. Il ne s'ouvre que si
   le compte connecté est bien le destinataire.

### P3. Écrire à un collègue ou à un groupe

1. Bouton « Nouveau message ». Un champ de recherche affiche les collègues et les groupes (`destinataires`).
2. Choix d'un destinataire, saisie du texte, compteur 0/1 000 visible, bouton « Envoyer ».
3. Le message apparaît aussitôt dans le fil avec l'état « Envoi… », puis « Envoyé » quand le serveur répond `success`.
   Un message à un groupe affiche « Envoyé à 4 personnes » (`destinataires`).
4. Refus métier (texte vide, trop long, groupe supprimé) : le message reste dans la zone de saisie, et le `message` du
   serveur s'affiche sous le champ. Pas de fenêtre surgissante.

### P4. Répondre

Depuis un fil, la réponse part à la personne du fil (`u:<id>`), même si le message reçu venait d'un groupe. C'est la
règle du web : un fil est toujours entre deux personnes.

### P5. Sans réseau

1. Koffi écrit dans une zone de la réserve sans réseau. Le message s'affiche « En attente d'envoi ».
2. Au retour du réseau, il part tout seul, avec la même clé anti-doublon. Il n'est jamais envoyé deux fois.
3. S'il est refusé (groupe supprimé entre-temps, session d'un autre compte), il passe « Non envoyé ». Koffi peut alors
   le modifier, le renvoyer ou le supprimer.

### P6. Le pharmacien relit les échanges d'un collègue (Prestige Pharmacien)

1. Menu Messagerie, puis « Échanges de… », puis le choix d'un collègue : la liste de ses conversations s'affiche
   (`conversations?de=`).
2. Un fil s'ouvre en lecture seule (`fil?avec=&de=`), sans zone de saisie. Rien n'est marqué lu.

### P7. Téléphone partagé, changement d'utilisateur

À la déconnexion, l'application efface tout ce qui est stocké sur l'appareil : fils, file d'envoi, brouillons et
pastille. Elle désinscrit aussi l'appareil des notifications (§ 7). Les messages d'un compte ne s'affichent jamais
sous un autre.

---

## 5. Les écrans mobiles

Règles communes : français, gros boutons (48 px de haut au moins), texte lisible sans zoom, aucune fenêtre surgissante
pour une modification (une suppression se confirme dans le bouton lui-même : « Supprimer » devient « Confirmer ? »).
Le style des deux applications reste le leur.

| Écran | Contenu | Données |
|---|---|---|
| **E1. Conversations** | une ligne par collègue : nom, extrait du dernier message (question 7), heure, pastille des non-lus ; tri du plus récent ; recherche ; bouton « Nouveau message » ; état vide « Aucun message » | `conversations` |
| **E2. Fil** | bulles reçues à gauche, envoyées à droite ; nom du groupe sous une bulle venue d'un groupe ; heure ; « Lu » sous mes messages lus (question 8) ; chargement des anciens messages en remontant ; zone de saisie fixée en bas, qui reste visible au-dessus du clavier | `fil`, `lus` |
| **E3. Nouveau message** | recherche d'un collègue ou d'un groupe, avec le nombre de membres ; puis l'écran E2 | `destinataires` |
| **E4. File d'envoi** (dans E2, pas d'écran à part) | états « Envoi… », « En attente d'envoi », « Non envoyé » avec « Renvoyer », « Modifier », « Supprimer » | file locale |
| **E5. Échanges de** (Pharmacien, `voitTout`) | choix d'un collègue, puis ses conversations, puis un fil en lecture seule, avec un bandeau « Lecture seule : rien n'est marqué lu » | `utilisateurs`, `conversations?de=`, `fil?de=` |
| **Entrée de menu** | icône « Messages » avec pastille, dans le menu principal des deux applications ; dans Prestige Vente, accessible aussi depuis l'écran de vente sans quitter la vente en cours | `a-signaler` ou `non-lus` |

---

## 6. Les API REST

Aucune nouvelle JSP. Toutes les évolutions sont **ajoutées** aux routes existantes : aucune route n'est retirée ou
renommée, et aucun champ n'est retiré d'une réponse. **Sans les nouveaux paramètres ni les nouveaux en-têtes, le
serveur répond exactement comme aujourd'hui**, et le web n'est pas touché.

### 6.1 Réutilisées sans changement

`profil`, `destinataires`, `utilisateurs`, `conversations`, `{id}/lu`, `lus`, `groupes` (lecture). La forme des
réponses est celle du § 2.2.

### 6.2 Réutilisées avec un ajout

| Route | Ajout | Effet |
|---|---|---|
| `GET profil` | champ `version: 1` | l'application sait quelles évolutions du § 6 sont présentes ; un 404 veut dire « pas de messagerie » : l'entrée de menu est masquée |
| `GET fil` | paramètres facultatifs `avant=<id>` et `limite=` (50 par défaut, 200 au plus) ; `apres=<curseur>` | pagination vers les anciens messages, reprise des nouveaux ; sans paramètre : 500 derniers, comme aujourd'hui |
| toutes les réponses qui portent une date | champ en plus `creeLeIso` / `luLeIso` (ISO 8601, millisecondes, décalage horaire) et `curseur` (date en millisecondes et `id`) | ordre exact et reprise sans perte ni doublon ; `creeLe` garde sa forme actuelle pour le web |
| `POST envoyer` | en-tête `X-Client-Ref` (table `mobile_client_ref` existante) | même clé = même réponse, un seul message ; un refus ne garde pas la clé |
| `GET a-signaler` | paramètre `canal=mobile` et en-tête `X-Appareil` | signalement propre au téléphone (§ 7.1), sans toucher au toast du poste ; sans `canal`, comportement actuel |
| toutes les routes | avec l'en-tête `X-Appareil`, une session absente répond **401** au lieu de 200 `{deconnecte:true}` | même règle que les autres routes mobiles ; le web, qui n'envoie pas cet en-tête, ne voit aucun changement |
| `GET v1/app-vente/capacites` | `messagerie: true`, `messagerieVersion: 1` | Prestige Vente l'apprend à la connexion, sans appel de plus |

### 6.3 À créer

| Route | Rôle | Détail |
|---|---|---|
| `GET v1/messages-internes/depuis?curseur=` | tous mes messages envoyés et reçus, et les changements « lu », depuis un curseur | 200 au plus par page, `suivant` s'il en reste ; sert à la synchronisation (§ 8) ; jamais les échanges d'un autre |
| `GET v1/messages-internes/non-lus` | seulement `{nonLus}` | appel léger pour la pastille, sans rien marquer signalé |
| `POST v1/messages-internes/appareil` `{jetonPush, plateforme}` | inscrit le téléphone aux notifications poussées pour l'utilisateur de la session | seulement si la question 1 retient les notifications poussées ; `DELETE` du même chemin à la déconnexion |

### 6.4 Données à ajouter (une migration Flyway, numéro à réserver dans les notes partagées au moment du travail)

- `t_message_interne_dest.signale_mobile_le DATETIME(3) NULL` : alerte montrée sur un téléphone, distincte de
  `signale_le` (poste).
- `t_tache_interne_signal` : colonne `canal` (`POSTE` par défaut) dans la clé primaire, si les tâches vont au mobile
  (question 3).
- Si la question 1 retient les notifications poussées : une table `t_appareil_push` (utilisateur, empreinte de
  l'appareil, jeton, plateforme, inscrit le, dernier envoi, actif).

Toute colonne écrite a un lecteur et un test qui la relit (§ 10).

### 6.5 Les formats de réponse

- Succès : `{success:true, …}`.
- Refus métier : 200 `{success:false, message}`. Afficher `message` tel quel, sous le champ concerné.
- Droit manquant (`de=` sans `voitTout`) : 200 `{success:false, interdit:true, message}`. À traiter comme un 403 : ne
  pas déconnecter (question 9 : passer en vrai 403 avec `X-Appareil`).
- Session absente : 401, avec `X-Appareil`.
- Session d'un autre compte : 409 `{sessionChangee:true}`, avec `X-Prestige-Utilisateur` (règle existante).

---

## 7. Les notifications

### 7.1 Application ouverte : interrogation régulière

- `GET a-signaler?canal=mobile` toutes les **15 s** pendant que l'application est au premier plan (le web interroge
  toutes les 10 s), et immédiatement au retour au premier plan.
- Un message est signalé **une fois sur le téléphone** (`signale_mobile_le`) et **une fois sur le poste**
  (`signale_le`). L'un ne vole plus l'alerte de l'autre.
- Lire un message, d'un côté ou de l'autre, met fin aux deux alertes : `lus` et `lu` remplissent `lu_le`, et un message
  lu n'est plus signalé nulle part.
- Le bandeau dure `duree` secondes ; 0 = jusqu'à ce qu'on le ferme. Trois bandeaux au plus à la fois, comme le web ;
  au-delà, « + n nouveaux messages ».
- Arrêt de l'interrogation sur un 401. Elle reprend à la connexion suivante.

### 7.2 Application fermée : deux possibilités (question 1)

| Option | Comment | Pour | Contre |
|---|---|---|---|
| **A. Notifications poussées** (service de notification de Google et d'Apple) | à l'envoi, le serveur de l'officine prévient les téléphones inscrits du destinataire | alerte immédiate, même application fermée | le serveur de l'officine doit sortir sur internet ; clé du service gardée **côté serveur** (jamais dans l'application ni dans Git) ; un service tiers voit passer le titre de la notification |
| **B. Relève en arrière-plan** | le téléphone interroge `non-lus` toutes les 15 min environ, quand le système le permet | aucun service tiers, aucune clé | délai variable, souvent coupé par l'économie de batterie (Android) et très limité sur iPhone |

Dans les deux cas, la notification système ne contient **ni le texte du message ni un nom de patient** : seulement
« Nouveau message de <prénom> » (question 6). Le contenu n'est chargé qu'une fois l'application ouverte et la session
vérifiée.

### 7.3 Ce qui ne change pas

- La durée des toasts reste un seul paramètre, `KEY_NOTIFICATION_DUREE_TOAST`, réglé dans l'écran des paramètres du
  web.
- Les tâches ne sont signalées qu'avec `P_SM_TACHES_INTERNES`, jamais à leur auteur.

---

## 8. Hors ligne et synchronisation

### 8.1 Ce qui est gardé sur le téléphone

- Les conversations et les 200 derniers messages de chaque fil, pour lire sans réseau.
- La file des messages à envoyer : texte, destinataire, clé `X-Client-Ref`, heure de saisie, officine (`officine.id`
  de `capacites`, ou adresse du serveur).
- Le curseur de la dernière synchronisation.
- **Stockage chiffré** (trousseau du système pour la clé), effacé à la déconnexion et après 30 jours sans connexion
  (question 10).

### 8.2 Envoi différé

- Chaque message reçoit sa clé `X-Client-Ref` **au moment de la saisie** ; un renvoi garde la même clé.
- Au retour du réseau, la file se vide toute seule, dans l'ordre de saisie, sans action de l'utilisateur.
- Un message saisi pour une officine n'est jamais envoyé au serveur d'une autre officine : comparer `officine.id`
  avant l'envoi. Ce contrôle est fait par l'application ; le serveur n'a pas besoin de `X-Officine` ici, car un
  message n'a pas d'effet sur le stock ni sur la caisse.
- Un message garde l'heure du serveur à sa réception. L'heure de saisie (`X-Saisie-Le`) n'est que montrée, si elle est
  envoyée (question 11).
- Refus (`success:false`) : le message sort de la file, passe « Non envoyé » et reste sur l'écran avec le `message` du
  serveur.

### 8.3 Reprise des messages

- À l'ouverture et à chaque retour au premier plan : `GET depuis?curseur=<dernier>` jusqu'à ce qu'il n'y ait plus de
  `suivant`. Les messages et les états « lu » arrivés entre-temps, y compris ceux du web, sont ainsi récupérés.
- Le curseur est la date à la milliseconde **et** l'identifiant : deux messages de la même milliseconde ne se perdent
  pas.
- Les messages marqués lus hors ligne : `lus {avec, ids}` est envoyé au retour du réseau avec les seuls messages
  vraiment affichés (règle actuelle du web).

### 8.4 Ce que l'officine voit

L'état de la file mobile peut être ajouté à l'annonce existante `POST v1/app-vente/synchronisation/etat` sous le type
`MESSAGE` : seulement un nombre et une heure, jamais le contenu (question 12).

---

## 9. La sécurité

- **Session** : toutes les routes exigent la session habituelle. L'utilisateur est celui de la session : un
  `expediteur`, un `moi` ou un `de` envoyé par l'application ne change jamais l'auteur d'un message.
- **Lecture des échanges d'un autre** : réservée aux profils `voitTout`, vérifiée par le serveur, et jamais
  seulement par l'application.
- **Journaux** : jamais le texte d'un message, ni sur le serveur, ni dans les journaux de l'application, ni dans les
  rapports de plantage, ni dans les statuts de l'annonce de synchronisation. Seulement l'opération, des identifiants,
  des nombres.
- **Notifications système** : sans texte, sans nom de patient (§ 7.2). Écran verrouillé : rien de plus que
  « Nouveau message ».
- **Secrets** : aucune clé dans l'application ni dans Git. Si les notifications poussées sont retenues, la clé du
  service est gardée par le serveur, hors du dépôt, comme les jetons WhatsApp.
- **Téléphone partagé** : déconnexion = effacement local complet et désinscription des notifications (§ 4, P7) ;
  `X-Prestige-Utilisateur` sur chaque requête.
- **Contenu** : les messages peuvent citer un patient. Ils restent sur le serveur de l'officine et sur le téléphone
  chiffré ; ils ne passent pas par un service tiers (seul le titre « Nouveau message de… » passerait, avec l'option A).
- **Saisie** : le texte est montré tel quel, sans interprétation (pas de HTML, pas de lien ouvert automatiquement).
- **Limite** : 1 000 caractères, contrôlés par le serveur ; l'application les compte aussi, pour prévenir avant
  l'envoi. Les emojis comptent pour un caractère (le serveur compte les points de code).
- **Base** : les essais se font sur une copie du poste local, jamais sur une base de production. Ils ne lisent pas les
  colonnes nominatives des clients.

---

## 10. Les tests attendus

Règles du projet : chaque test échoue d'abord sur l'ancien code, puis passe ; les tests d'écran passent par le vrai
chemin de l'écran et retirent leurs données (marque `ZZE2E`) ; ils sont lancés un par un. Les tests existants de la
messagerie web doivent rester au vert : `src/test/e2e/messages/*.js`, `MessagesInternesCoherenceTest`.

### 10.1 Test de rapprochement (e2e)

Un même message est comparé partout où il apparaît, champ par champ (texte, expéditeur, destinataire, groupe, date,
état lu) :

| Endroit | Comment |
|---|---|
| fil du web (onglet Messages) | écran réel |
| fil du téléphone (Pharmacien et Vente) | application réelle ou simulateur |
| pastille du web et du téléphone | nombre affiché |
| `conversations` et `fil` de l'API | réponse |
| base (`t_message_interne`, `t_message_interne_dest`) | lecture SQL |

Scénarios :

- écrit sur le web, lu sur le téléphone ;
- écrit sur le téléphone, lu sur le web ;
- marqué lu d'un côté, non-lus à 0 des deux côtés ;
- message à un groupe de 3, dont un membre inactif : 2 lignes de destinataire, les mêmes sur les deux écrans.

### 10.2 Test de cohérence (unitaire, graine fixe, des milliers de cas)

- **Non-lus** : `nonLus` = nombre de lignes `lu_le IS NULL` du destinataire = somme des `nonLus` de `conversations`,
  sur des milliers de suites tirées au hasard (envois, lectures partielles, lectures par `ids`, envois à des groupes).
  Jamais négatif.
- **Signalement par canal** : chaque message non lu est signalé au plus une fois par canal ; jamais après sa lecture ;
  l'interrogation du téléphone ne change jamais ce que reçoit le poste, et l'inverse.
- **Pagination et reprise** : la concaténation des pages `avant` / `apres` / `depuis` = le fil complet, dans l'ordre,
  sans trou ni doublon, y compris avec des messages de la même milliseconde et des pages de taille 1.
- **Anti-doublon** : la même `X-Client-Ref` rejouée n fois = un message et la même réponse ; une clé refusée n'est
  pas gardée.
- **Texte** : longueur comptée en points de code (emojis), bords retirés, 1 000 accepté, 1 001 refusé, vide refusé.
- **Destinataires d'un groupe** : sans l'expéditeur, sans les inactifs, sans doublon.

### 10.3 Test de bilan avant / après (e2e)

- Un envoi crée exactement 1 ligne `t_message_interne`, n lignes `t_message_interne_dest` (n = destinataires actifs),
  rien ailleurs. Aucune ligne de journal ne contient le texte (le journal du serveur est relu).
- Un renvoi avec la même clé ne crée rien.
- Une lecture ne change que `lu_le` (et `signale_le` / `signale_mobile_le` s'ils étaient vides), et seulement pour les
  messages affichés.
- Une lecture par le pharmacien (`de=`) ne change rien.
- Une déconnexion du téléphone ne laisse aucune donnée de messagerie sur l'appareil.

### 10.4 Ergonomie sur petit écran

- Tailles : 360 × 640 (petit Android), 390 × 844 (iPhone), 768 × 1024 (tablette), en portrait et en paysage.
- La zone de saisie reste visible au-dessus du clavier ; le dernier message reste visible à l'ouverture du clavier.
- Message de 1 000 caractères, mot très long sans espace, emojis : la bulle se replie, rien ne déborde.
- Fil de 500 messages : ouverture en moins de 1 s sur réseau local (mesure avec plafond), défilement fluide,
  chargement des anciens en remontant sans saut de position.
- Bandeau d'alerte pendant une vente (Prestige Vente) : il ne prend pas le focus, ne masque pas le bouton
  « Terminer », et la saisie du code-barres continue.
- Boutons de 48 px au moins, texte en 16 px au moins, contraste suffisant, lecteur d'écran (TalkBack et VoiceOver) :
  chaque bulle annonce l'expéditeur, l'heure et l'état.
- Mode hors ligne : passage en mode avion pendant un envoi, puis retour ; le message part une fois, et son état est
  juste à chaque étape.

### 10.5 Cas variés obligatoires

Plusieurs destinataires ; un groupe avec un membre inactif ; un groupe supprimé pendant un envoi hors ligne ; deux
téléphones et un poste du même compte ; un téléphone partagé par deux comptes ; un message reçu pendant une vente ;
une durée de toast à 0, à 1 et à 600 ; un profil `voitTout` et un profil caissier ; un serveur sans messagerie (404
sur `profil`) : l'entrée de menu est masquée et rien ne plante.

### 10.6 Contre-vérification

Une fois le travail terminé, Codex le relit en lecture seule (`docs/notices/CONSIGNES_CODEX.md`, retour dans
`RETOUR_CODEX.md`). Chaque point est reconfirmé, et un point n'est corrigé que s'il est prouvé par un test qui échoue.

---

## 11. Découpage proposé

| Lot | Contenu | Dépend de |
|---|---|---|
| **S1. Serveur** | § 6.2 et 6.3 (sauf poussée), migration § 6.4, tests § 10.2 et 10.3 côté serveur | — |
| **M1. Mobile, lecture et envoi** | écrans E1 à E4 dans les deux applications, interrogation au premier plan, file d'envoi | S1 |
| **M2. Pharmacien** | écran E5 « Échanges de » | S1 |
| **S2 + M3. Alerte application fermée** | option retenue à la question 1 | S1, question 1 |
| **Lot 2** | tâches en attente sur le mobile, groupes sur le mobile, discussions WhatsApp | questions 2 à 4 |

---

## 12. Questions ouvertes (à trancher par l'utilisateur)

| N° | Question | Recommandation | Raison |
|---|---|---|---|
| 1 | Application fermée : **notifications poussées** (option A) ou **relève en arrière-plan** (option B) ? | **B d'abord, A ensuite si besoin** | B ne demande ni sortie internet du serveur de l'officine, ni clé, ni service tiers, et se livre vite ; A demande une décision sur la sortie réseau et la garde d'une clé. Les besoins urgents restent couverts quand l'application est ouverte. |
| 2 | Les **discussions WhatsApp avec les clients** (`v1/whatsapp-discussions`, droit `P_SM_WHATSAPP_DISCUSSIONS`) vont-elles aussi dans Prestige Pharmacien ? | **Non dans ce lot** ; lot à part plus tard | Ce sont des échanges avec des patients : autre droit, pièces jointes, règles de conservation, données de santé. Les mélanger aux messages entre collègues augmente le risque d'erreur de destinataire. |
| 3 | Les **tâches en attente** (déconditionnement, prix modifié, vente à stock nul) vont-elles dans Prestige Pharmacien ? | **Oui, au lot 2**, liste et bouton « Fait » | Le chargé de commande est souvent loin du poste ; mais « Fait » peut déclencher un transfert réserve → rayon, qui demande ses propres tests de stock. Mieux vaut livrer d'abord les messages. |
| 4 | **Créer et modifier des groupes** depuis le téléphone ? | **Non au départ**, web seulement | Opération rare, avec une liste de membres longue à manipuler sur petit écran ; le web le fait déjà. |
| 5 | Un **droit d'accès** à la messagerie mobile (par exemple pour les stagiaires) ? | **Non** : même règle que le web | Sur le web, toute personne connectée écrit. Un droit propre au mobile créerait deux règles pour une seule fonction. |
| 6 | La notification système montre-t-elle **le texte** du message ? | **Non** : « Nouveau message de <prénom> » | Écran verrouillé visible de tous, téléphones partagés, service tiers avec l'option A : un message peut citer un patient. |
| 7 | La liste des conversations montre-t-elle **un extrait** du dernier message ? | **Oui**, dans l'application seulement (ajout d'un champ `extrait` de 80 caractères à `conversations`) | Aide à choisir le fil sans l'ouvrir ; l'extrait reste dans l'application, derrière la session. |
| 8 | Afficher « **Lu** » sous mes messages lus par le destinataire ? | **Oui pour un message à une personne, non pour un groupe** | La donnée existe (`luLe`) ; pour un groupe, il faudrait « lu par 2 sur 4 », plus lourd, à garder pour plus tard. |
| 9 | Passer le refus « échanges d'un autre » en **vrai 403** quand l'en-tête `X-Appareil` est présent ? | **Oui** | Même règle que les autres routes mobiles (403 = droit manquant, ne pas déconnecter) ; le web n'est pas touché. |
| 10 | Combien de temps les messages restent-ils **sur le téléphone** sans connexion ? | **30 jours**, puis effacement local (le serveur garde tout) | Limite l'exposition d'un téléphone perdu sans gêner l'usage normal. |
| 11 | L'**heure affichée** d'un message envoyé hors ligne : heure de saisie ou heure de réception ? | **Heure de réception par le serveur**, avec « écrit à 10 h 12 » en petit si l'écart dépasse 5 min | Un seul ordre pour tout le monde (celui du serveur), sans perdre l'information utile. |
| 12 | Annoncer la file des messages en attente dans « **Synchronisations des terminaux** » (type `MESSAGE`) ? | **Oui** | Le menu existe déjà ; seulement un nombre et une heure, aucun contenu. |
| 13 | Faut-il une **durée de conservation** des messages sur le serveur (aujourd'hui : sans limite) ? | **À décider par le pharmacien** ; proposition : 1 an | Les discussions WhatsApp ont déjà une purge ; les messages internes n'en ont pas. Ce choix concerne aussi le web : hors de ce lot si l'officine préfère attendre. |

---

## Annexe : fichiers à lire

- Serveur : `src/main/java/rest/MessagesInternesRessource.java`,
  `src/main/java/rest/service/impl/messages/MessageInterneService.java`,
  `src/main/java/rest/service/impl/messages/MessagesInternes.java`, `src/main/java/rest/TachesInternesRessource.java`,
  `src/main/resources/db/migration/V8.7.1__messages_internes_toasts.sql`.
- Web : `src/main/webapp/general/app/view/commandemanagement/MessagesInternes.js`,
  `src/main/webapp/general/resources/js/toasts-internes.js`, `src/main/webapp/general/app/view/Header.js`.
- Tests existants : `src/test/e2e/messages/`, `src/test/java/.../messages/MessagesInternesCoherenceTest.java`.
- Conventions mobiles : `docs/notices/REPONSE_DEMANDES_MOBILES.md`, `docs/notices/DEMANDE_SESSION_MOBILE_VENTES.md`,
  `docs/notices/SYNCHRONISATIONS_TERMINAUX_EQUIPE_MOBILE.md`, `src/main/java/rest/MobileCapacitesRessource.java`.
