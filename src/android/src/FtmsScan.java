package org.cagnulen.qdomyoszwift;

import android.bluetooth.BluetoothAdapter;
import android.bluetooth.le.BluetoothLeScanner;
import android.bluetooth.le.ScanCallback;
import android.bluetooth.le.ScanFilter;
import android.bluetooth.le.ScanResult;
import android.bluetooth.le.ScanSettings;
import android.os.Handler;
import android.os.Looper;
import android.os.ParcelUuid;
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

    private static final Handler handler = new Handler(Looper.getMainLooper());
    private static final Runnable limit = FtmsScan::stop;
    private static final Set<String> found = new HashSet<>();
    private static ScanCallback callback;

    private FtmsScan() { }

    /** True when a scan was started now: Android allows an app 5 starts in 30 s. False when it runs or can't. */
    public static synchronized boolean start() {
        if (callback != null) {
            return false;
        }
        ScanCallback started = new ScanCallback() {
            @Override
            public void onScanResult(int callbackType, ScanResult result) {
                add(result);
            }

            @Override
            public void onBatchScanResults(List<ScanResult> results) {
                for (ScanResult result : results) {
                    add(result);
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

    private static synchronized void add(ScanResult result) {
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
