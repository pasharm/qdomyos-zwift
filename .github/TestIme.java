// emu-lib: tools/emu/TestIme.java sha acf0c12ede13 - edit there, then tools/emu/sync.py (T-505)
// Test only (T-751): a keyboard (input method) for the emulator scenarios, driven by adb broadcasts. It gives
// the focused field what Gboard gives and adb "input text" does not: a word still being composed (underlined,
// setComposingText - the preedit of Qt), its commit, Enter and deletion, the same on every API and without
// TalkBack's own keyboard handling. One source: tools/emu/TestIme.java of the work folder, copied into .github/
// by tools/emu/sync.py; lib.sh (ime_build) compiles it, packs the APK with its manifest and makes it the keyboard.
//
//   adb shell am broadcast -p org.qz.testime -a org.qz.testime.CMD --es op <op> [--es text <t>] --es seq <n>
//   op: type <t> - as a phone keyboard types: <t> added to the word the keyboard is composing, the whole word
//       underlined (setComposingText). The keyboard keeps that word itself and drops it only when the field
//       says the underline is gone (onUpdateSelection without a composing span) or the input starts anew - so a
//       field that empties its text but leaves the underlined word (text = "" in QML, T-749 Clear) gets
//       "email" + "speed" = "emailspeed", as Gboard on the 6T did
//       compose <t> - setComposingText(<t>), the word replaced as a whole; commit <t> - commitText; finish -
//       finishComposingText (the underlined word committed as it is); enter - the Enter key (down, up);
//       del <n> - deleteSurroundingText(n, 0); state - only the answer below. No Back here: Back through the
//       input connection goes to the app's window past the keyboard - the scenario's Back is
//       "input keyevent 4", which hides the keyboard first, as a phone does
//   text: "%s" stands for a space (adb shell splits the words)
//
// The answer, one line of logcat for every command (lib.sh waits for its seq):
//   QZTestIme: seq=<n> op=<op> ok=<true|false> conn=<yes|no> <what>
// ok=false: no field took the input (conn=no - no input connection: the field lost the focus or never asked for
// the keyboard), or the connection refused the call (the field's process is gone or busy).
package org.qz.testime;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.inputmethodservice.InputMethodService;
import android.os.Build;
import android.util.Log;
import android.view.KeyEvent;
import android.view.View;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputConnection;
import android.widget.TextView;

public class TestIme extends InputMethodService {
    static final String TAG = "QZTestIme";
    static final String ACTION = "org.qz.testime.CMD";
    // Context.RECEIVER_EXPORTED (API 33): the receiver takes broadcasts of adb (shell); a literal - the
    // android.jar the scenario compiles with may be older than 33
    static final int RECEIVER_EXPORTED = 0x2;

    private BroadcastReceiver receiver;
    private String field = "none";
    // the word being composed, as the keyboard knows it (op type)
    private String word = "";

    @Override
    public void onCreate() {
        super.onCreate();
        receiver = new BroadcastReceiver() {
            @Override
            public void onReceive(Context context, Intent intent) {
                handle(intent);
            }
        };
        IntentFilter filter = new IntentFilter(ACTION);
        if (Build.VERSION.SDK_INT >= 33) {
            registerReceiver(receiver, filter, RECEIVER_EXPORTED);
        } else {
            registerReceiver(receiver, filter);
        }
        Log.i(TAG, "created, API " + Build.VERSION.SDK_INT);
    }

    @Override
    public void onDestroy() {
        if (receiver != null) {
            unregisterReceiver(receiver);
        }
        super.onDestroy();
    }

    // A strip at the bottom: the keyboard is "shown" (mInputShown=true, the app's window gets smaller), as with a
    // real one, but it covers little of the screen
    @Override
    public View onCreateInputView() {
        TextView v = new TextView(this);
        v.setText("QZ test keyboard");
        v.setPadding(24, 48, 24, 48);
        return v;
    }

    // Never the full screen editor of landscape: the field of the app must stay the one that is drawn
    @Override
    public boolean onEvaluateFullscreenMode() {
        return false;
    }

    @Override
    public void onStartInput(EditorInfo info, boolean restarting) {
        super.onStartInput(info, restarting);
        field = info == null ? "none" : info.packageName + " inputType=0x" + Integer.toHexString(info.inputType)
                + " imeOptions=0x" + Integer.toHexString(info.imeOptions);
        Log.i(TAG, "start input: " + field + (restarting ? " (restarting)" : "") + ", word '" + word + "' dropped");
        word = "";
    }

    // The field moved the selection or the composing span: no span (-1) - the underlined word was committed or
    // removed by the field, the keyboard starts a new word (LatinIME does the same)
    @Override
    public void onUpdateSelection(int oldSelStart, int oldSelEnd, int newSelStart, int newSelEnd,
            int candidatesStart, int candidatesEnd) {
        super.onUpdateSelection(oldSelStart, oldSelEnd, newSelStart, newSelEnd, candidatesStart, candidatesEnd);
        String note = "";
        if (candidatesStart < 0 && candidatesEnd < 0 && !word.isEmpty()) {
            note = ", word '" + word + "' dropped";
            word = "";
        }
        Log.i(TAG, "selection " + newSelStart + "-" + newSelEnd + " composing " + candidatesStart + "-"
                + candidatesEnd + note);
    }

    @Override
    public void onFinishInput() {
        Log.i(TAG, "finish input: " + field);
        field = "none";
        super.onFinishInput();
    }

    void handle(Intent intent) {
        String op = intent.getStringExtra("op");
        String text = intent.getStringExtra("text");
        String seq = intent.getStringExtra("seq");
        if (text != null) {
            text = text.replace("%s", " ");
        }
        InputConnection ic = getCurrentInputConnection();
        boolean ok = false;
        String what = "";
        try {
            if (op == null) {
                what = "no op";
            } else if (op.equals("state")) {
                ok = ic != null;
                what = "field " + field;
            } else if (ic == null) {
                what = "no input connection (field " + field + ")";
            } else if (op.equals("type") && text != null) {
                String next = word + text;
                ok = ic.setComposingText(next, 1);
                if (ok) {
                    word = next;
                }
                what = "'" + next + "' underlined";
            } else if (op.equals("compose") && text != null) {
                word = text;
                ok = ic.setComposingText(text, 1);
                what = "'" + text + "' underlined";
            } else if (op.equals("commit") && text != null) {
                word = "";
                ok = ic.commitText(text, 1);
                what = "'" + text + "' committed";
            } else if (op.equals("finish")) {
                word = "";
                ok = ic.finishComposingText();
                what = "the underlined word committed";
            } else if (op.equals("enter")) {
                word = "";
                ok = key(ic, KeyEvent.KEYCODE_ENTER);
                what = "Enter";
            } else if (op.equals("del")) {
                int n = 1;
                if (text != null) {
                    n = Integer.parseInt(text.trim());
                }
                ok = ic.deleteSurroundingText(n, 0);
                what = n + " before the cursor deleted";
            } else {
                what = "unknown op or no text";
            }
        } catch (RuntimeException e) {
            what = "exception " + e;
        }
        Log.i(TAG, "seq=" + seq + " op=" + op + " ok=" + ok + " conn=" + (ic == null ? "no" : "yes") + " " + what);
    }

    static boolean key(InputConnection ic, int code) {
        return ic.sendKeyEvent(new KeyEvent(KeyEvent.ACTION_DOWN, code))
                && ic.sendKeyEvent(new KeyEvent(KeyEvent.ACTION_UP, code));
    }
}
