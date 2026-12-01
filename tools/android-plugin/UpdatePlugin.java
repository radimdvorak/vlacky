package cz.vlacky.updates;

import android.app.PendingIntent;
import android.content.Intent;
import android.content.pm.PackageInfo;
import android.content.pm.PackageInstaller;
import android.content.pm.PackageManager;
import android.content.pm.Signature;
import android.net.Uri;
import android.os.Build;
import android.provider.Settings;
import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.lang.ref.WeakReference;
import java.net.HttpURLConnection;
import java.net.URL;
import java.security.MessageDigest;
import java.util.Arrays;
import java.util.Collections;
import java.util.Set;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.atomic.AtomicBoolean;

/** Android owns downloads and installs; GDScript owns the signed feed and game UI. */
public final class UpdatePlugin extends GodotPlugin {
    private static WeakReference<UpdatePlugin> current = new WeakReference<>(null);
    private final ExecutorService worker = Executors.newSingleThreadExecutor();
    private final AtomicBoolean busy = new AtomicBoolean(false);
    private volatile boolean cancelled;
    private volatile HttpURLConnection connection;
    private File ready;
    private int readyCode;
    private String readyName;
    private String readyHash;

    public UpdatePlugin(Godot godot) { super(godot); current = new WeakReference<>(this); }
    @Override public String getPluginName() { return "VlackyUpdates"; }
    @Override public Set<SignalInfo> getPluginSignals() {
        return Collections.singleton(new SignalInfo("update_event", String.class, String.class));
    }

    static void report(String state, String message) {
        UpdatePlugin instance = current.get();
        if (instance != null) instance.emitSignal("update_event", state, message);
    }

    @UsedByGodot public int installed_code() {
        try { return (int) code(getActivity().getPackageManager().getPackageInfo(getActivity().getPackageName(), 0)); }
        catch (Exception error) { return 0; }
    }
    @UsedByGodot public String installed_name() {
        try { return getActivity().getPackageManager().getPackageInfo(getActivity().getPackageName(), 0).versionName; }
        catch (Exception error) { return ""; }
    }
    @UsedByGodot public boolean can_install() {
        return getActivity().getPackageManager().canRequestPackageInstalls();
    }
    @UsedByGodot public void allow_installs() {
        getActivity().runOnUiThread(() -> getActivity().startActivity(new Intent(
            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:" + getActivity().getPackageName()))));
    }
    @UsedByGodot public String pending_world_path() {
        File directory = getActivity().getExternalFilesDir(null);
        return directory == null ? "" : new File(directory, "vlacky-import.json").getAbsolutePath();
    }
    @UsedByGodot public void cancel_download() {
        cancelled = true;
        HttpURLConnection active = connection;
        if (active != null) active.disconnect();
        if (!busy.get()) report("cancelled", "Stahování bylo zrušeno.");
    }

    @UsedByGodot public void download(String address, String name, int versionCode, String sha256, int size) {
        if (!busy.compareAndSet(false, true)) return;
        cancelled = false;
        worker.execute(() -> {
            File directory = new File(getActivity().getCacheDir(), "updates");
            File partial = new File(directory, "download.part");
            ready = null;
            try {
                if (!directory.exists() && !directory.mkdirs()) throw new Exception();
                if (size <= 0 || size > 512 * 1024 * 1024 || !sha256.matches("[a-f0-9]{64}")) throw new Exception();
                HttpURLConnection response = open(address);
                long advertised = response.getContentLengthLong();
                if (advertised > 0 && advertised != size) throw new Exception();
                MessageDigest digest = MessageDigest.getInstance("SHA-256");
                long received = 0;
                int reported = -1;
                try (InputStream input = response.getInputStream(); OutputStream output = new FileOutputStream(partial)) {
                    byte[] buffer = new byte[65536];
                    for (int count; (count = input.read(buffer)) >= 0;) {
                        if (cancelled || (received += count) > size) throw new Exception();
                        output.write(buffer, 0, count);
                        digest.update(buffer, 0, count);
                        int percent = (int) (received * 100 / size);
                        if (percent != reported) { reported = percent; report("progress", Integer.toString(percent)); }
                    }
                }
                if (cancelled || received != size || !hex(digest.digest()).equals(sha256)) throw new Exception();
                checkApk(partial, name, versionCode);
                File apk = new File(directory, "update.apk");
                if (apk.exists() && !apk.delete()) throw new Exception();
                if (!partial.renameTo(apk)) throw new Exception();
                ready = apk;
                readyCode = versionCode;
                readyName = name;
                readyHash = sha256;
                report("ready", "Aktualizace je připravena k instalaci.");
            } catch (Exception error) {
                if (!cancelled) report("error", "Aktualizaci se nepodařilo stáhnout nebo ověřit. Zkuste to později.");
            } finally {
                partial.delete();
                if (connection != null) connection.disconnect();
                connection = null;
                busy.set(false);
                if (cancelled) report("cancelled", "Stahování bylo zrušeno.");
            }
        });
    }

    private HttpURLConnection open(String address) throws Exception {
        URL url = new URL(address);
        for (int redirect = 0; redirect <= 5; redirect++) {
            if (!url.getProtocol().equals("https") || url.getUserInfo() != null || cancelled) throw new Exception();
            HttpURLConnection response = (HttpURLConnection) url.openConnection();
            connection = response;
            response.setInstanceFollowRedirects(false);
            response.setConnectTimeout(15000);
            response.setReadTimeout(30000);
            response.setRequestProperty("User-Agent", "Vlacky-Android-Updater");
            int status = response.getResponseCode();
            if (status == 200) return response;
            String location = response.getHeaderField("Location");
            response.disconnect();
            if (!(status == 301 || status == 302 || status == 303 || status == 307 || status == 308) || location == null) throw new Exception();
            url = new URL(url, location);
        }
        throw new Exception();
    }

    private void checkApk(File apk, String name, int versionCode) throws Exception {
        PackageManager manager = getActivity().getPackageManager();
        int flags = Build.VERSION.SDK_INT >= 28 ? PackageManager.GET_SIGNING_CERTIFICATES : PackageManager.GET_SIGNATURES;
        PackageInfo offered = manager.getPackageArchiveInfo(apk.getAbsolutePath(), flags);
        PackageInfo installed = manager.getPackageInfo(getActivity().getPackageName(), flags);
        if (offered == null || !installed.packageName.equals(offered.packageName) || !name.equals(offered.versionName)
            || code(offered) != versionCode || code(offered) <= code(installed)) throw new Exception();
        Signature[] a = signatures(installed);
        Signature[] b = signatures(offered);
        if (a == null || b == null || a.length != b.length || a.length == 0) throw new Exception();
        for (Signature signer : a) if (!Arrays.asList(b).contains(signer)) throw new Exception();
    }

    private Signature[] signatures(PackageInfo info) {
        return Build.VERSION.SDK_INT >= 28 ? (info.signingInfo == null ? null : info.signingInfo.getApkContentsSigners()) : info.signatures;
    }
    private static long code(PackageInfo info) { return Build.VERSION.SDK_INT >= 28 ? info.getLongVersionCode() : info.versionCode; }
    private static String hex(byte[] bytes) {
        StringBuilder result = new StringBuilder();
        for (byte value : bytes) result.append(String.format("%02x", value & 255));
        return result.toString();
    }

    @UsedByGodot public void install() {
        if (ready == null || !busy.compareAndSet(false, true)) return;
        worker.execute(() -> {
            PackageInstaller installer = getActivity().getPackageManager().getPackageInstaller();
            int sessionId = -1;
            try {
                if (!can_install()) { report("permission", "Povolte instalace pro Vláčky a vraťte se do hry."); return; }
                MessageDigest digest = MessageDigest.getInstance("SHA-256");
                try (InputStream input = new FileInputStream(ready)) {
                    byte[] buffer = new byte[65536];
                    for (int count; (count = input.read(buffer)) >= 0;) digest.update(buffer, 0, count);
                }
                if (!hex(digest.digest()).equals(readyHash)) throw new Exception();
                checkApk(ready, readyName, readyCode);
                PackageInstaller.SessionParams params = new PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL);
                params.setAppPackageName(getActivity().getPackageName());
                if (Build.VERSION.SDK_INT >= 31) params.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_REQUIRED);
                sessionId = installer.createSession(params);
                try (PackageInstaller.Session session = installer.openSession(sessionId)) {
                    try (InputStream input = new FileInputStream(ready); OutputStream output = session.openWrite("update.apk", 0, ready.length())) {
                        byte[] buffer = new byte[65536];
                        for (int count; (count = input.read(buffer)) >= 0;) output.write(buffer, 0, count);
                        session.fsync(output);
                    }
                    Intent intent = new Intent(getActivity(), InstallReceiver.class).setPackage(getActivity().getPackageName());
                    int flags = PendingIntent.FLAG_UPDATE_CURRENT | (Build.VERSION.SDK_INT >= 31 ? PendingIntent.FLAG_MUTABLE : 0);
                    session.commit(PendingIntent.getBroadcast(getActivity(), sessionId, intent, flags).getIntentSender());
                }
            } catch (Exception error) {
                if (sessionId >= 0) installer.abandonSession(sessionId);
                report("error", "Aktualizaci nelze nainstalovat. Původní hra i kolejiště zůstávají zachované.");
            } finally { busy.set(false); }
        });
    }
}
