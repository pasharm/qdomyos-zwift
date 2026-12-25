package org.cagnulen.qdomyoszwift;

import android.bluetooth.BluetoothAdapter;
import android.bluetooth.le.BluetoothLeScanner;
import android.bluetooth.le.ScanCallback;
import android.bluetooth.le.ScanFilter;
import android.bluetooth.le.ScanResult;
import android.bluetooth.le.ScanSettings;
import android.content.Context;
import android.content.SharedPreferences;
import android.os.Handler;
import android.os.Looper;
import android.os.ParcelUuid;
import android.os.SystemClock;
import android.text.TextUtils;

import java.util.Collections;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

/**
 * The addresses of the devices nearby that advertise FTMS (0x1826). The search of Qt keeps only the first UUID of each
 * list in an advertisement (devicediscoverybroadcastreceiver.cpp, the same in Qt 6), and many FTMS machines have FFF0
 * or another service before 0x1826: QZ doesn't see it at all then. This is only for the questions about a machine
 * (homeform::FtmsHint): the services QZ picks a driver by stay as Qt gives them.
 */
public final class FtmsScan {
    private static final String TAG = "FtmsScan";
    private static final ParcelUuid FTMS = ParcelUuid.fromString("00001826-0000-1000-8000-00805f9b34fb");
    // QZ stops it earlier, with its own search (bluetooth::stopFtmsScan); this is for a search that never ends
    private static final long LIMIT_MS = 10 * 60 * 1000;
    // Android 7.0 and later refuse the scans of an app after 5 in 30 s without telling it, and count those before the
    // app was opened again too. So no start here this soon after the last one, also the last one of the previous run:
    // the search of QZ itself would be refused. And a scan that heard nothing for so long may have been refused: the
    // next search starts it again
    private static final long PAUSE_MS = 30 * 1000;
    private static final String LAST_START = "last_start"; // SystemClock.elapsedRealtime()

    private static final Handler handler = new Handler(Looper.getMainLooper());
    private static final Runnable limit = FtmsScan::stop;
    private static final Set<String> found = new HashSet<>();
    private static ScanCallback callback;
    private static boolean heard; // something, by the scan that runs now

    private FtmsScan() { }

    /** True when a scan was started now: Android allows an app 5 starts in 30 s. False when it runs, or not now. */
    public static synchronized boolean start(Context context) {
        if (callback != null && heard) {
            return false;
        }
        SharedPreferences starts = context.getSharedPreferences(TAG, Context.MODE_PRIVATE);
        long now = SystemClock.elapsedRealtime();
        long last = starts.getLong(LAST_START, -PAUSE_MS);
        if (last <= now && now - last < PAUSE_MS) { // later than now: from before a restart of the phone
            return false;
        }
        stop();
        ScanCallback started = new ScanCallback() {
            @Override
            public void onScanResult(int callbackType, ScanResult result) {
                add(this, result);
            }

            @Override
            public void onBatchScanResults(List<ScanResult> results) {
                for (ScanResult result : results) {
                    add(this, result);
                }
            }

            @Override
            public void onScanFailed(int errorCode) {
                QLog.d(TAG, "scan failed " + errorCode);
                failed(this);
            }
        };
        try {
            BluetoothAdapter adapter = BluetoothAdapter.getDefaultAdapter();
            BluetoothLeScanner scanner = adapter == null ? null : adapter.getBluetoothLeScanner();
            if (scanner == null) { // no Bluetooth, or it is off
                return false;
            }
            ScanFilter filter = new ScanFilter.Builder().setServiceUuid(FTMS).build();
            ScanSettings settings = new ScanSettings.Builder().setScanMode(ScanSettings.SCAN_MODE_BALANCED).build();
            scanner.startScan(Collections.singletonList(filter), settings, started);
        } catch (SecurityException | IllegalStateException e) { // no permission yet, or switched off meanwhile
            QLog.d(TAG, "scan not started: " + e);
            return false;
        }
        callback = started;
        heard = false;
        starts.edit().putLong(LAST_START, now).apply();
        handler.postDelayed(limit, LIMIT_MS);
        QLog.d(TAG, "scan started");
        return true;
    }

    public static synchronized void stop() {
        if (callback == null) {
            return;
        }
        handler.removeCallbacks(limit);
        try {
            BluetoothAdapter adapter = BluetoothAdapter.getDefaultAdapter();
            BluetoothLeScanner scanner = adapter == null ? null : adapter.getBluetoothLeScanner();
            if (scanner != null) {
                scanner.stopScan(callback);
            }
        } catch (SecurityException | IllegalStateException e) { // Bluetooth is off: the scan is gone with it
            QLog.d(TAG, "scan not stopped: " + e);
        }
        callback = null;
        QLog.d(TAG, "scan stopped");
    }

    /** The addresses found since the start of the app, separated with a comma. */
    public static synchronized String addresses() {
        return TextUtils.join(",", found);
    }

    private static synchronized void add(ScanCallback which, ScanResult result) {
        if (callback == which) {
            heard = true;
        }
        if (found.add(result.getDevice().getAddress())) {
            QLog.d(TAG, "FTMS advertised by " + result.getDevice().getAddress());
        }
    }

    private static synchronized void failed(ScanCallback which) {
        if (callback == which) {
            handler.removeCallbacks(limit);
            callback = null;
        }
    }
}
