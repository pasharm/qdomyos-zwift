"""Stop a synthetic ride offline. Compare the old Strava question with the destination picker."""
import json
import time
from android_ui_test import PKG, adb, shell, wait_for


def cases(fixtures):
    for look, action in (("modern", "always"), ("classic", "disabled"), ("modern", "rpe"), ("classic", "rpe")):
        yield look + "_" + action, (look, action)


def prepare(ui, case):
    # Disposable emulator only (checked by android_ui_test). No real accounts or network.
    shell("cmd", "connectivity", "airplane-mode", "enable")
    shell("svc", "wifi", "disable")
    shell("svc", "data", "disable")
    assert shell("settings", "get", "global", "airplane_mode_on") == "1"
    # Granted, Health Connect does not ask after Stop (if this image allows the grant)
    for name in ("EXERCISE", "DISTANCE", "TOTAL_CALORIES_BURNED", "HEART_RATE", "POWER", "SPEED",
                 "CYCLING_PEDALING_CADENCE", "ELEVATION_GAINED", "STEPS", "STEPS_CADENCE", "HEART_RATE_VARIABILITY"):
        shell("pm", "grant", PKG, "android.permission.health.WRITE_" + name, check=False)
    ui.configure(f"""[General]
ui_modern={str(case[0] == 'modern').lower()}
ui_modern_new_install_checked=true
skipLocationServicesDialog=true
applewatch_fakedevice=true
bluetooth_lastdevice_name=Fake
android_documents_folder=true
log_debug=true
confirm_stop_workout=false
rpe_feel_popup_enabled={str(case[1] == 'rpe').lower()}
pause_on_start=false
strava_upload_mode={dict(always='Always', disabled='Disabled').get(case[1], 'Request')}
fit_file_saved_on_quit={str(case[1] == "quit").lower()}
strava_accesstoken=offline-test
strava_refreshtoken=offline-test
garmin_upload_enabled=true
garmin_download_workouts_on_start=false
garmin_email=emulator@example.invalid
garmin_password=offline-test
intervalsicu_upload_enabled=true
intervalsicu_accesstoken=offline-test
intervalsicu_athlete_id=i0
""")


def uploads():
    log = adb("logcat", "-d").decode(errors="replace")
    return [log.count(marker) for marker in
            ("File size to upload:", "Garmin upload file prepare", "Intervals.icu upload prepare:")]


def local_fits():
    return shell('for f in /sdcard/Documents/QZ/fit/*.fit; do if [ -s "$f" ]; then echo "$f"; fi; done')


def web_command(message):
    # What the web page and a remote do: no touch, so the open question stays open.
    import websocket
    # QZ listens on a new port at each start and saves it.
    conf = shell(f"run-as {PKG} cat 'files/.config/Roberto Viola/qDomyos-Zwift.conf'").splitlines()
    key = "template_inner_QZWS_port="
    server = next(line[len(key):].strip() for line in conf if line.startswith(key))
    port = adb("forward", "tcp:0", "tcp:" + server).decode().strip()
    try:
        ws = websocket.create_connection("ws://127.0.0.1:" + port + "/floating-ws", timeout=15,
                                         suppress_origin=True)
        ws.send(json.dumps({"msg": message}))
        time.sleep(1)
        ws.close()
    finally:
        adb("forward", "--remove", "tcp:" + port, check=False)


def two_workouts(ui, look, dismiss, question, visible, tap):
    """The second workout is saved while the question about the first one is open."""
    def log():
        return adb("logcat", "-d").decode(errors="replace")

    def questions():
        return log().count("Workout upload: requesting destinations")

    def names():
        return [path.split("/")[-1] for path in local_fits().splitlines()]

    first = names()
    assert len(first) == 1, first
    ui.shot("question")
    # "Sat Dec 26 12_33_10 2026.fit"
    minute = first[0].split("_")[1]
    web_command("start")
    time.sleep(8)
    # The question shows the time without seconds: the two workouts must differ in it.
    wait_for(lambda: shell("date", "+%M") != minute, "next minute")
    web_command("stop")
    wait_for(lambda: len(names()) == 2, "second local FIT", 30)
    second = [name for name in names() if name not in first]
    # Health Connect can open over QZ after this Stop too
    assert wait_for(question, "question still open", 30) == dismiss
    if dismiss == "Skip":
        assert uploads() == [0, 0, 0], uploads()
    else:
        wait_for(lambda: uploads() == [0, 2, 2], "automatic uploads of the baseline", 30)
    ui.shot("second-saved")
    if dismiss == "Skip":
        tap("Strava")
        tap("Intervals.icu")
        tap("Upload")
    elif look == "modern":
        # As in run(): the WebView of an older baseline covers the question. Back answers No.
        shell("input", "keyevent", "KEYCODE_BACK")
    else:
        tap(dismiss)
    if ui.variant == "after":
        wait_for(lambda: questions() == 2 and visible(dismiss), "question about the second workout", 45)
    else:
        time.sleep(8)
    # The same checkpoint on both sides, as compare_ui_videos.py requires.
    ui.shot("first-answered")
    if ui.variant == "after":
        tap(dismiss)
    wait_for(lambda: not visible(dismiss), "questions closed", 15)
    time.sleep(3)
    garmin = [line for line in log().splitlines() if "Garmin upload file prepare" in line]
    sent = ["first" if first[0] in line else "second" if second[0] in line else line for line in garmin]
    (ui.out / (ui.variant + "-uploads.json")).write_text(json.dumps(
        {"after_answer": uploads(), "fits": first + second, "garmin": sent, "questions": questions()}, indent=2))
    if ui.variant == "after":
        assert sent == ["first"], garmin
        assert questions() == 2


def sent_files(names):
    """Which saved workout went to each service, in the order of the log"""
    found = {}
    for service, marker in (("strava", "Remote filename:"), ("garmin", "Garmin upload file prepare"),
                            ("intervals", "Intervals.icu upload prepare:")):
        lines = [line for line in adb("logcat", "-d").decode(errors="replace").splitlines() if marker in line]
        found[service] = [next((i + 1 for i, name in enumerate(names) if name in line), line) for line in lines]
    return found


def close_health_connect():
    # Its window comes 2-3 s after Stop: the focus alone can still be QZ. The log tells whether the request is over.
    log = adb("logcat", "-d").decode(errors="replace")
    started = log.count("HealthConnectHelper: Health Connect permission request started")
    finished = log.count("HealthConnectPermissionActivity: Health Connect permission request finished")
    focus = next((line for line in shell("dumpsys", "window").splitlines() if "mCurrentFocus" in line), "")
    if "healthconnect.controller" in focus:
        shell("input", "keyevent", "KEYCODE_BACK")
        return False
    return started == finished and "CustomQtActivity" in focus


def fit_names():
    return sorted(path.split("/")[-1] for path in local_fits().splitlines())


def automatic(ui, action, visible, tap):
    """Always and Disabled: two workouts, no question, the uploads start by themselves."""
    per_workout = [1, 1, 1] if action == "always" else [0, 1, 1]
    tap("Stop")
    wait_for(lambda: uploads() == per_workout, "uploads of the first workout", 60)
    time.sleep(4)
    assert wait_for(close_health_connect, "QZ on top", 30)
    time.sleep(3)
    ui.shot("first-saved")
    web_command("start")
    time.sleep(8)
    web_command("stop")
    wait_for(lambda: uploads() == [2 * n for n in per_workout], "uploads of the second workout", 60)
    time.sleep(4)
    assert wait_for(close_health_connect, "QZ on top", 30)
    time.sleep(3)
    ui.shot("second-saved")
    asked = "Workout upload: requesting destinations" in adb("logcat", "-d").decode(errors="replace")
    assert not asked and not visible("Skip"), "a question in the mode " + action
    names = fit_names()
    (ui.out / (ui.variant + "-uploads.json")).write_text(json.dumps(
        {"after_answer": uploads(), "fits": names, "asked": asked, **sent_files(names)}, indent=2))


def rpe(ui, visible, tap):
    """The second workout asks for the effort first, over the open question about the first workout."""
    def title(text):
        return wait_for(close_health_connect, "QZ on top", 30) and visible(text)

    tap("Stop")
    wait_for(lambda: title("How was this workout?"), "effort of the first workout", 45)
    assert not local_fits()
    tap("Save")
    wait_for(lambda: title("Upload workout?") and not visible("How was this workout?"), "first question", 45)
    ui.shot("question")
    first = fit_names()
    assert len(first) == 1, first
    web_command("start")
    time.sleep(8)
    web_command("stop")
    wait_for(lambda: title("How was this workout?"), "effort of the second workout", 45)
    ui.shot("effort-over-question")
    tap("Save")
    wait_for(lambda: len(fit_names()) == 2, "second FIT", 30)
    wait_for(lambda: title("Upload workout?") and not visible("How was this workout?"), "question", 45)
    assert uploads() == [0, 0, 0], uploads()
    ui.shot("second-saved")
    tap("Strava")
    tap("Intervals.icu")
    tap("Upload")
    time.sleep(8)
    if ui.variant == "after":
        wait_for(lambda: title("Upload workout?"), "question about the second workout", 30)
    ui.shot("first-answered")
    if ui.variant == "after":
        tap("Skip")
    wait_for(lambda: not visible("Upload workout?"), "questions closed", 15)
    time.sleep(3)
    names = first + [name for name in fit_names() if name not in first]
    (ui.out / (ui.variant + "-uploads.json")).write_text(json.dumps(
        {"after_answer": uploads(), "fits": names, **sent_files(names)}, indent=2))


def quit_workout(ui):
    # Exercise the actual Qt shutdown path, not am force-stop (which bypasses it).
    assert not local_fits(), "unexpected FIT before quit"
    shell("input", "keyevent", "KEYCODE_BACK", "KEYCODE_BACK")
    def log():
        return adb("logcat", "-d").decode(errors="replace")
    wait_for(lambda: "fit_file_saved_on_quit true" in log(), "save FIT on quit", 30)
    fits = wait_for(local_fits, "non-empty local FIT on quit", 30)
    if ui.variant == "after":
        wait_for(lambda: "Workout upload: Request skipped during shutdown" in log(),
                 "noninteractive Request dispatch", 30)
    wait_for(lambda: not any(PKG in line for line in shell("dumpsys", "window").splitlines()
                             if "mCurrentFocus" in line), "QZ window closed", 45)
    time.sleep(2)
    counts = uploads()
    prompt = "Workout upload: requesting destinations" in log()
    if ui.variant == "after":
        assert counts == [0, 0, 0], counts
        assert not prompt, "upload picker requested during shutdown"
    (ui.out / (ui.variant + "-uploads.json")).write_text(json.dumps(
        {"after_answer": counts, "fits": fits, "prompt_requested": prompt}, indent=2))


def run(ui, case):
    def matches(label):
        return lambda text: text.casefold() == label.casefold()

    def visible(label):
        return ui.node_point(matches(label)) is not None

    def tap(label):
        ui.tap(matches(label), label)

    if visible("Start"):
        tap("Start")
    wait_for(lambda: visible("Pause"), "ride running")
    time.sleep(5)
    ui.shot("ride")
    adb("logcat", "-G", "16M", check=False)
    adb("logcat", "-c")
    if case[1] == "quit":
        quit_workout(ui)
        return
    if case[1] in ("always", "disabled"):
        automatic(ui, case[1], visible, tap)
        return
    if case[1] == "rpe":
        rpe(ui, visible, tap)
        return
    tap("Stop")
    # On a fresh API 36 emulator Health Connect can open over QZ after Stop.
    # Dismiss only its system activity, never the upload question underneath.
    def question():
        focus = next((line for line in shell("dumpsys", "window").splitlines()
                      if "mCurrentFocus" in line), "")
        if "healthconnect.controller" in focus:
            shell("input", "keyevent", "KEYCODE_BACK")
            return False
        return next((label for label in ("Skip", "No") if visible(label)), None)

    dismiss = wait_for(question, "upload question", 30)
    # By the question itself: "before" can also be an earlier build with the picker.
    candidate = dismiss == "Skip"
    assert candidate or ui.variant == "before"
    if case[1] == "two":
        two_workouts(ui, case[0], dismiss, question, visible, tap)
        return
    def checked():
        return {node.get("content-desc") for node in ui.tree().iter("node")
                if node.get("checked") == "true" and node.get("content-desc") in
                ("Strava", "Garmin Connect", "Intervals.icu")}

    if candidate:
        assert checked() == {"Strava", "Garmin Connect", "Intervals.icu"}
        assert visible("Upload")
    else:
        assert visible("Yes") and not visible("Skip")
    ui.shot("question")
    before = uploads()
    assert before == ([0, 0, 0] if candidate else [0, 1, 1]), before
    if candidate and case[1] == "garmin":
        tap("Strava")
        tap("Intervals.icu")
        assert checked() == {"Garmin Connect"}
    if case[1] == "garmin":
        ui.shot("selection")
    if candidate and case[1] == "garmin":
        tap("Upload")
    elif not candidate and case[0] == "modern":
        # The baseline WebView covers the old QML question. Back answers No.
        shell("input", "keyevent", "KEYCODE_BACK")
    else:
        tap(dismiss)
    wait_for(lambda: not visible(dismiss), "question closed", 15)
    if candidate:
        wait_for(lambda: any(n.get("class") == "android.webkit.WebView"
                             for n in ui.tree().iter("node")), "workout summary", 20)
    time.sleep(3)
    after = uploads()
    expected = [0, 1, 0] if candidate and case[1] == "garmin" else before
    assert after == expected, after
    fits = local_fits()
    assert fits, "missing local FIT"
    (ui.out / (ui.variant + "-uploads.json")).write_text(json.dumps(
        {"before_answer": before, "after_answer": after, "fits": fits}, indent=2))


def compare(out):
    for name, case in cases(None):
        before, after = [json.loads((out / name / (side + "-uploads.json")).read_text()) for side in ("before", "after")]
        print(name, "before", before, "after", after)
        if case[1] == "rpe":
            assert after["garmin"] == [1] and after["after_answer"] == [0, 1, 0], after
        else:
            assert after["garmin"] == [1, 2] and after["intervals"] == [1, 2], after
            assert after["strava"] == ([1, 2] if case[1] == "always" else []), after
            keys = ("after_answer", "strava", "garmin", "intervals", "asked")
            assert [before[k] for k in keys] == [after[k] for k in keys], (before, after)
