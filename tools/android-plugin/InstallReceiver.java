package cz.vlacky.updates;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageInstaller;
import android.os.Build;

/** Explicit receiver: Android adds the installation result to the pending intent. */
public final class InstallReceiver extends BroadcastReceiver {
    @Override public void onReceive(Context context, Intent intent) {
        int status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE);
        if (status == PackageInstaller.STATUS_PENDING_USER_ACTION) {
            Intent confirmation = Build.VERSION.SDK_INT >= 33
                ? intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent.class)
                : intent.getParcelableExtra(Intent.EXTRA_INTENT);
            if (confirmation != null) context.startActivity(confirmation.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
        } else if (status != PackageInstaller.STATUS_SUCCESS) {
            UpdatePlugin.report(status == PackageInstaller.STATUS_FAILURE_ABORTED ? "cancelled" : "error",
                status == PackageInstaller.STATUS_FAILURE_ABORTED ? "Instalace byla zrušena." : "Android aktualizaci nenainstaloval. Původní hra zůstává zachovaná.");
        }
    }
}
