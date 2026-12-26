package org.cagnulen.qdomyoszwift;

import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.os.Build;

import androidx.core.app.NotificationCompat;

/**
 * The alert that the treadmill moves while the workout is paused, for when QZ is not on the screen: with a sound,
 * unlike the line of the running workout (ForegroundService). It has a channel of its own, so the user can silence it
 * in the system settings without losing that line.
 *
 * As a receiver it gets the tap on the button of the alert.
 */
public class WorkoutAlert extends BroadcastReceiver {
    private static final String CHANNEL_ID = "WorkoutAlerts";
    // 1338 is ForegroundService, 1 ShellService
    private static final int NOTIFICATION_ID = 1339;
    private static final String ACTION_RESUME = "org.cagnulen.qdomyoszwift.WORKOUT_ALERT_RESUME";

    private static native void nativeOnResume();

    public static void show(Context context, String channelName, String title, String text, String resume) {
        NotificationManager manager = (NotificationManager) context.getSystemService(Context.NOTIFICATION_SERVICE);
        if (manager == null)
            return;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            // high: the alert also drops down over the app on the screen. Creating it again only updates its name
            NotificationChannel channel =
                    new NotificationChannel(CHANNEL_ID, channelName, NotificationManager.IMPORTANCE_HIGH);
            channel.enableVibration(true);
            manager.createNotificationChannel(channel);
        }

        // the same launch as the app icon, see ForegroundService.build()
        Intent open = new Intent(context, CustomQtActivity.class)
                .setAction(Intent.ACTION_MAIN)
                .addCategory(Intent.CATEGORY_LAUNCHER)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        PendingIntent openIntent = PendingIntent.getActivity(context, 0, open, PendingIntent.FLAG_IMMUTABLE);
        Intent action = new Intent(context, WorkoutAlert.class).setAction(ACTION_RESUME);
        PendingIntent resumeIntent = PendingIntent.getBroadcast(context, 0, action, PendingIntent.FLAG_IMMUTABLE);

        manager.notify(NOTIFICATION_ID, new NotificationCompat.Builder(context, CHANNEL_ID)
                .setContentTitle(title)
                .setContentText(text)
                .setStyle(new NotificationCompat.BigTextStyle().bigText(text))
                .setSmallIcon(R.drawable.ic_stat_qz)
                .setContentIntent(openIntent)
                .addAction(0, resume, resumeIntent)
                .setAutoCancel(true)
                // no channels before Android 8: the sound and the priority are set here
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setDefaults(NotificationCompat.DEFAULT_ALL)
                .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                .build());
    }

    public static void cancel(Context context) {
        NotificationManager manager = (NotificationManager) context.getSystemService(Context.NOTIFICATION_SERVICE);
        if (manager != null)
            manager.cancel(NOTIFICATION_ID);
    }

    @Override
    public void onReceive(Context context, Intent intent) {
        if (!ACTION_RESUME.equals(intent.getAction()))
            return;
        // a tap on the button does not close the notification by itself
        cancel(context);
        try {
            nativeOnResume();
        } catch (UnsatisfiedLinkError e) {
            // the alert outlived the QZ process and the system started a new one only for the tap: no workout here
        }
    }
}
