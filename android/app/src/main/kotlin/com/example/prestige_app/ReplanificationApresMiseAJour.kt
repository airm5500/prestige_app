package com.example.prestige_app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import dev.fluttercommunity.plus.androidalarmmanager.AlarmService

/**
 * 3.22.0 — Après une mise à jour de l'application, les réveils du point de caisse (android_alarm_manager_plus,
 * réveils « persistants ») sont reprogrammés, comme après un redémarrage du téléphone. Un réveil dont l'heure est
 * passée est rejoué tout de suite : le code Dart (lib/point_caisse/point_caisse.dart) n'affiche alors rien s'il a plus
 * de 2 h de retard et programme seulement le suivant. Les réveils sont aussi replanifiés à chaque lancement.
 */
class ReplanificationApresMiseAJour : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_MY_PACKAGE_REPLACED) {
            AlarmService.reschedulePersistentAlarms(context)
        }
    }
}
