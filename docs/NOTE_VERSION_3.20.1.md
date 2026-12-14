# Prestige Pharmacien 3.20.1+65 — paquet Google Play en SDK minimum 24 (protection automatique Play)

## Numéro de version

**3.20.1+65** : 3.20.1 parce qu'il s'agit d'une correction du paquet Google Play (aucun écran nouveau, aucun
changement de l'application), 65 parce que le numéro de build augmente de 1 (Google refuse un numéro déjà envoyé).
Rien n'a encore été publié sur Sunmi (`docs/VERSIONS_SUNMI.md`).

## 1. Le refus de Google

À l'import de l'App Bundle 3.20.0+64 dans la Play Console :

> La protection automatique Play nécessite le SDK 24 ou version ultérieure. La version minimale du SDK de l'app bundle
> importé est 21.

La protection automatique (Play Integrity) que Google ajoute aux paquets importés exige **minSdk 24** (Android 7.0).

## 2. Ce qui change

`android/app/build.gradle.kts` : SDK minimum **24 pour le seul build Google Play**, reconnu comme pour l'API cible
(3.13.1) par la propriété Gradle `pharmacienTargetSdk` :

```kotlin
val sdkMinimumPlay = 24
minSdk = if (apiCiblePlay != null) sdkMinimumPlay else 21
```

| Paquet | Commande | minSdk | targetSdk |
|---|---|---|---|
| Google Play (App Bundle) | `flutter build appbundle --release --android-project-arg=pharmacienTargetSdk=36` (`play.yml`, PC) | **24** | 36 |
| APK (PC du pharmacien, terminaux Sunmi, `ci.yml`) | `flutter build apk --release` | **21** (inchangé) | 35 (inchangé) |

Contrôles sur le manifeste fusionné : `play.yml` refuse un AAB dont minSdk est inférieur à 24 (à côté du contrôle
targetSdk 36) ; `ci.yml` contrôle l'APK à minSdk 21 et l'App Bundle de contrôle (sans clé) à minSdk 24.

Revue : aucun greffon n'exige moins de 24 (tous acceptent 21) et le code de l'application ne teste que `sdkInt < 33`
(permission de stockage, `lib/donnees/suggestions_donnees.dart`) : rien à adapter.

## 3. Ce qui ne change pas

L'application elle-même (écrans, serveur, mode démonstration) ; les APK construits sur le PC pour les terminaux Sunmi
(Android 5.0 et plus, comme avant) ; iOS (aucun envoi TestFlight demandé pour cette version).

Conséquence pour Google Play : les téléphones sous Android 5.0 à 6.0 (API 21 à 23) ne voient plus l'application sur
le Play Store ; ils peuvent toujours recevoir l'APK.

## 4. Sur le PC du pharmacien

Reconstruire le bundle avec la propriété (sans elle, il reste en 21 et Google le refuse) :

```
flutter build appbundle --release --android-project-arg=pharmacienTargetSdk=36
```

puis importer `build\app\outputs\bundle\release\app-release.aab` (version 3.20.1, code 65) dans la Play Console.

## 5. Tests

`test/unitaires/android_play_test.dart`, test « SDK minimum 24 pour le SEUL build Google Play » : une seule
affectation de `minSdk`, conditionnée au build Google Play (24), 21 sinon ; contrôles de `play.yml` et `ci.yml`.
