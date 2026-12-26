package org.cagnulen.qdomyoszwift;

import android.app.ActivityManager;
import android.app.Activity;
import android.content.Context;
import android.content.DialogInterface;
import android.content.Intent;
import android.content.pm.PackageInstaller;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.provider.Settings;
import android.text.Editable;
import android.text.TextWatcher;
import android.view.View;
import android.widget.Button;
import android.widget.EditText;
import android.widget.Toast;
import android.os.Looper;
import android.os.Handler;
import org.cagnulen.qdomyoszwift.QLog;

import androidx.appcompat.app.AlertDialog;
import androidx.appcompat.app.AppCompatActivity;

public class FloatingHandler {
    static Context _context;
    static public int _port = 0;
    static Intent _intent = null;
    // the size the user chose, in dp (floating_width_v2, floating_height_v2); the window is made smaller
    // while the screen is smaller (FloatingWindowGFG)
    static public int _width;
    static public int _height;
    static public int _alpha;
    static public String _htmlPage = "floating.htm";
    // TalkBack labels of the resize handle (FloatingWindowGFG), translated by QZ (homeform::floatingOpen)
    static public String _resizeLabel = "Resize window";
    static public String _largerLabel = "Larger window";
    static public String _smallerLabel = "Smaller window";

    public static void setResizeLabels(String resize, String larger, String smaller) {
        _resizeLabel = resize;
        _largerLabel = larger;
        _smallerLabel = smaller;
    }

    // the button that minimizes the window, and its bubble (FloatingBubble)
    static public String _minimizeLabel = "Minimize window";
    static public String _bubbleLabel = "QZ workout window, minimized";
    static public String _bubbleQuestionLabel = "Peloton question waiting for an answer";
    static public String _bubbleMoveLabel = "Move to the other side";
    static public String _bubbleCloseLabel = "Close window";
    // The window is minimized to its bubble. Only while it is open: the next one opens in full, except when a change
    // of theme opens it again (homeform::floatingRestyle)
    static public volatile boolean _minimized = false;
    // Opened from the bubble to answer the Peloton question: minimized again after the answer. A change of theme
    // before the answer opens it as the bubble again: the page asks again, and the bubble shows it
    static public volatile boolean _minimizeAfterAnswer = false;

    public static void setBubbleLabels(String minimize, String bubble, String question, String move, String close) {
        _minimizeLabel = minimize;
        _bubbleLabel = bubble;
        _bubbleQuestionLabel = question;
        _bubbleMoveLabel = move;
        _bubbleCloseLabel = close;
    }

    // What show() did (homeform::floatingOpen): the window opened; the overlay permission is missing and
    // its system screen opened; or the permission is missing and Android blocks it ("restricted setting"),
    // so nothing opened and QML explains how to allow it before openOverlayPermission(). Not 0: a Java
    // exception in show() makes the JNI call return 0, and that must not read as an open window
    public static final int SHOWN = 1;
    public static final int PERMISSION_SCREEN = 2;
    public static final int RESTRICTED = 3;

    public static int show(Context context, int port, int width, int height, int transparency, String htmlPage) {
        _context = context;
        _port = port;
        _width = width;
        _height = height;
        _alpha = transparency;
        _htmlPage = htmlPage;

        if (checkOverlayDisplayPermission()) {
            if (_intent == null)
                _intent = new Intent(context, FloatingWindowGFG.class);
            context.startService(_intent);
            return SHOWN;
        }
        _minimized = false;
        _minimizeAfterAnswer = false;
        if (isOverlayRestricted(context)) {
            QLog.d("FloatingHandler", "overlay permission missing, restricted setting (installed from an APK file)");
            return RESTRICTED;
        }
        openOverlayPermission(context);
        return PERMISSION_SCREEN;
    }

    public static void openOverlayPermission(Context context) {
        Intent intent = new Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:" + context.getPackageName()));
        Activity a = (Activity) context;
        a.startActivityForResult(intent, -1);
    }

    // Android 15 and later block the overlay permission of an app installed from an APK file: its switch
    // shows "restricted setting" until the user allows restricted settings in App info (the enhanced
    // confirmation of packages/modules/Permission guards OPSTR_SYSTEM_ALERT_WINDOW since Android 15, and
    // treats the package sources "local file" and "downloaded file" as untrusted). Whether the user has
    // already allowed them is not readable by an app (the app op ACCESS_RESTRICTED_SETTINGS needs
    // MANAGE_APPOPS to read), so this tells only that the block may be there.
    private static boolean isOverlayRestricted(Context context) {
        if (Build.VERSION.SDK_INT < 35)
            return false;
        try {
            int source = context.getPackageManager().getInstallSourceInfo(context.getPackageName()).getPackageSource();
            return source == PackageInstaller.PACKAGE_SOURCE_LOCAL_FILE
                    || source == PackageInstaller.PACKAGE_SOURCE_DOWNLOADED_FILE;
        } catch (PackageManager.NameNotFoundException e) {
            return false;
        }
    }

    public static void hide() {
        if(_intent != null)
            _context.stopService(_intent);
        _minimized = false;
        _minimizeAfterAnswer = false;
    }

   private static boolean checkOverlayDisplayPermission() {
		  // Android Version is lesser than Marshmallow
		    // or the API is lesser than 23
			// doesn't need 'Display over other apps' permission enabling.
		  if (Build.VERSION.SDK_INT > Build.VERSION_CODES.M) {
			   // If 'Display over other apps' is not enabled it
				  // will return false or else true
                                if (!Settings.canDrawOverlays(_context)) {
                                         return false;
					} else {
					 return true;
					}
			} else {
			   return true;
				}
	 }
}
