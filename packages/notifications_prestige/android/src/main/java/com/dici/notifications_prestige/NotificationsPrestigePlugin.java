// Prestige Pharmacien 3.22.0 — notifications du téléphone (greffon local, Java, aucune dépendance).
//
// Canal « prestige/notifications » (lib/notifications/notifications_telephone.dart) :
//  - afficher {id, canal, nomCanal, descriptionCanal, titre, texte, prive, titrePublic, textePublic, charge}
//      notification avec, si « prive », une VERSION PUBLIQUE (écran verrouillé : titrePublic / textePublic, sans
//      chiffre) et la visibilité privée ; sinon visibilité publique. Toucher : ouvre l'application avec « charge ».
//  - annuler {id}
//  - autorisees : notifications permises pour l'application (Android 7+ ; avant : vrai)
//  - alarmesExactes : AlarmManager.canScheduleExactAlarms() (Android 12+ ; avant : vrai)
//  - ouvrirReglageAlarmes : réglage système « Alarmes et rappels » de l'application (Android 12+)
//  - garderEveille {ms} / relacher : verrou de veille partiel, borné, le temps de lire les chiffres en arrière-plan
//  - lancement : « charge » de la notification qui a ouvert l'application (une seule fois), sinon null
//  Appel vers Dart : « touchee » (charge) quand une notification est touchée application ouverte.
//
// Rien n'est journalisé (ni titre, ni texte, ni charge).
package com.dici.notifications_prestige;

import android.app.Activity;
import android.app.AlarmManager;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.content.pm.ApplicationInfo;
import android.net.Uri;
import android.os.Build;
import android.os.PowerManager;
import android.provider.Settings;


import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.embedding.engine.plugins.activity.ActivityAware;
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import io.flutter.plugin.common.PluginRegistry;

public class NotificationsPrestigePlugin
    implements FlutterPlugin, MethodChannel.MethodCallHandler, ActivityAware, PluginRegistry.NewIntentListener {

  static final String CANAL = "prestige/notifications";
  static final String EXTRA_CHARGE = "prestige_notification_charge";
  static final String ICONE = "ic_stat_prestige";

  private MethodChannel canal;
  private Context contexte;
  private ActivityPluginBinding activite;
  private String chargeLancement;
  private PowerManager.WakeLock verrou;

  @Override
  public void onAttachedToEngine(FlutterPluginBinding binding) {
    contexte = binding.getApplicationContext();
    canal = new MethodChannel(binding.getBinaryMessenger(), CANAL);
    canal.setMethodCallHandler(this);
  }

  @Override
  public void onDetachedFromEngine(FlutterPluginBinding binding) {
    relacher();
    if (canal != null) canal.setMethodCallHandler(null);
    canal = null;
    contexte = null;
  }

  // --- Activité : notification qui a lancé l'application, ou touchée pendant qu'elle est ouverte ---

  @Override
  public void onAttachedToActivity(ActivityPluginBinding binding) {
    activite = binding;
    binding.addOnNewIntentListener(this);
    Activity a = binding.getActivity();
    Intent intent = a.getIntent();
    // Réouverture depuis les applications récentes : l'ancienne intention n'est pas un nouveau toucher.
    if (intent != null && (intent.getFlags() & Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) == 0) {
      String charge = intent.getStringExtra(EXTRA_CHARGE);
      if (charge != null) {
        chargeLancement = charge;
        intent.removeExtra(EXTRA_CHARGE);
      }
    }
  }

  @Override
  public void onDetachedFromActivityForConfigChanges() {
    onDetachedFromActivity();
  }

  @Override
  public void onReattachedToActivityForConfigChanges(ActivityPluginBinding binding) {
    activite = binding;
    binding.addOnNewIntentListener(this);
  }

  @Override
  public void onDetachedFromActivity() {
    if (activite != null) activite.removeOnNewIntentListener(this);
    activite = null;
  }

  @Override
  public boolean onNewIntent(Intent intent) {
    String charge = intent.getStringExtra(EXTRA_CHARGE);
    if (charge == null) return false;
    intent.removeExtra(EXTRA_CHARGE);
    if (canal != null) canal.invokeMethod("touchee", charge);
    return false;
  }

  // --- Méthodes ---

  @Override
  public void onMethodCall(MethodCall call, MethodChannel.Result result) {
    try {
      switch (call.method) {
        case "afficher":
          afficher(call);
          result.success(true);
          break;
        case "annuler":
          gestionnaire().cancel(entier(call, "id"));
          result.success(true);
          break;
        case "autorisees":
          result.success(Build.VERSION.SDK_INT < 24 || gestionnaire().areNotificationsEnabled());
          break;
        case "alarmesExactes":
          result.success(alarmesExactes());
          break;
        case "ouvrirReglageAlarmes":
          result.success(ouvrirReglageAlarmes());
          break;
        case "garderEveille":
          garderEveille(call.argument("ms") instanceof Number ? ((Number) call.argument("ms")).longValue() : 30000L);
          result.success(true);
          break;
        case "relacher":
          relacher();
          result.success(true);
          break;
        case "lancement":
          String charge = chargeLancement;
          chargeLancement = null;
          result.success(charge);
          break;
        default:
          result.notImplemented();
      }
    } catch (Exception e) {
      // Type seulement : un message pourrait reprendre le texte de la notification.
      result.error("echec", e.getClass().getSimpleName(), null);
    }
  }

  private NotificationManager gestionnaire() {
    return (NotificationManager) contexte.getSystemService(Context.NOTIFICATION_SERVICE);
  }

  private static int entier(MethodCall call, String cle) {
    Object v = call.argument(cle);
    return v instanceof Number ? ((Number) v).intValue() : 0;
  }

  private static String texte(MethodCall call, String cle) {
    Object v = call.argument(cle);
    return v instanceof String ? (String) v : "";
  }

  private boolean alarmesExactes() {
    if (Build.VERSION.SDK_INT < 31) return true;
    AlarmManager am = (AlarmManager) contexte.getSystemService(Context.ALARM_SERVICE);
    return am != null && am.canScheduleExactAlarms();
  }

  private boolean ouvrirReglageAlarmes() {
    if (Build.VERSION.SDK_INT < 31) return false;
    Intent intent = new Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:" + contexte.getPackageName()));
    intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
    Activity a = activite != null ? activite.getActivity() : null;
    if (a != null) a.startActivity(intent); else contexte.startActivity(intent);
    return true;
  }

  private void garderEveille(long ms) {
    relacher();
    PowerManager pm = (PowerManager) contexte.getSystemService(Context.POWER_SERVICE);
    if (pm == null) return;
    verrou = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "prestige:notification");
    verrou.setReferenceCounted(false);
    verrou.acquire(Math.max(1000L, Math.min(ms, 60000L)));
  }

  private void relacher() {
    if (verrou != null && verrou.isHeld()) verrou.release();
    verrou = null;
  }

  private int icone() {
    int id = contexte.getResources().getIdentifier(ICONE, "drawable", contexte.getPackageName());
    if (id != 0) return id;
    ApplicationInfo info = contexte.getApplicationInfo();
    return info.icon != 0 ? info.icon : android.R.drawable.ic_dialog_info;
  }

  @SuppressWarnings("deprecation")
  private Notification.Builder constructeur(String idCanal) {
    return Build.VERSION.SDK_INT >= 26 ? new Notification.Builder(contexte, idCanal) : new Notification.Builder(contexte);
  }

  private void afficher(MethodCall call) {
    int id = entier(call, "id");
    String idCanal = texte(call, "canal");
    if (Build.VERSION.SDK_INT >= 26) {
      NotificationChannel c = new NotificationChannel(idCanal, texte(call, "nomCanal"), NotificationManager.IMPORTANCE_DEFAULT);
      c.setDescription(texte(call, "descriptionCanal"));
      c.setLockscreenVisibility(Notification.VISIBILITY_PRIVATE);
      gestionnaire().createNotificationChannel(c);
    }

    // Toucher : l'application s'ouvre (ou revient au premier plan) avec la charge.
    Intent ouvrir = contexte.getPackageManager().getLaunchIntentForPackage(contexte.getPackageName());
    PendingIntent toucher = null;
    if (ouvrir != null) {
      ouvrir.setFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP | Intent.FLAG_ACTIVITY_CLEAR_TOP);
      ouvrir.putExtra(EXTRA_CHARGE, texte(call, "charge"));
      int drapeaux = PendingIntent.FLAG_UPDATE_CURRENT | (Build.VERSION.SDK_INT >= 23 ? PendingIntent.FLAG_IMMUTABLE : 0);
      toucher = PendingIntent.getActivity(contexte, id, ouvrir, drapeaux);
    }

    boolean prive = Boolean.TRUE.equals(call.argument("prive"));
    String titre = texte(call, "titre");
    String corps = texte(call, "texte");
    Notification.Builder b = constructeur(idCanal)
        .setSmallIcon(icone())
        .setContentTitle(titre)
        .setContentText(corps)
        .setStyle(new Notification.BigTextStyle().bigText(corps))
        .setAutoCancel(true)
        .setShowWhen(true)
        .setWhen(System.currentTimeMillis())
        .setVisibility(prive ? Notification.VISIBILITY_PRIVATE : Notification.VISIBILITY_PUBLIC);
    if (toucher != null) b.setContentIntent(toucher);
    if (prive) {
      // Version de l'écran verrouillé : jamais de chiffre.
      Notification.Builder publique = constructeur(idCanal)
          .setSmallIcon(icone())
          .setContentTitle(texte(call, "titrePublic"))
          .setContentText(texte(call, "textePublic"))
          .setShowWhen(true)
          .setWhen(System.currentTimeMillis());
      if (toucher != null) publique.setContentIntent(toucher);
      b.setPublicVersion(publique.build());
    }
    gestionnaire().notify(id, b.build());
  }
}
