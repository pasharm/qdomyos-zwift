// Modern look of the app: the time fields of the workout editor (Duration hh:mm:ss, Pace mm:ss)
// are picked on wheels instead of typed, like the time fields of the settings (UiTextField.qml,
// a Tumbler per part in a popup). The text keyboard of a phone has no digit row and the digit one
// no colon. Under html.modern the field is read-only and a tap on it opens the wheels; OK writes
// the text into the field with input and change events, the way typed text goes in, so the editor
// code does not change. The -/+ buttons of the field stay. The classic look keeps the text field.
(function () {
    'use strict';

    // 5 rows a wheel, like the Tumbler (visibleItemCount 5)
    var VISIBLE = 5;

    function tr(key, fallback) {
        return typeof window.t === 'function' ? window.t(key, fallback) : fallback;
    }

    function modern() {
        return document.documentElement.classList.contains('modern');
    }

    function pad(n) {
        return n < 10 ? '0' + n : '' + n;
    }

    function isTimeField(el) {
        return el instanceof HTMLInputElement
            && (el.dataset.type === 'duration' || el.dataset.type === 'pace');
    }

    function usable(el) {
        return !el.disabled && !el.closest('.field.disabled');
    }

    // One wheel: a list scrolled with snapping to a row; the row in the middle is the value.
    // A slider for an accessibility service: the value is read out, and an increment arrives as
    // the arrow keys
    function makeWheel(label, from, to, value) {
        var box = document.createElement('div');
        box.className = 'time-wheel';
        box.tabIndex = 0;
        box.setAttribute('role', 'slider');
        box.setAttribute('aria-orientation', 'vertical');
        box.setAttribute('aria-label', label);
        box.setAttribute('aria-valuemin', from);
        box.setAttribute('aria-valuemax', to);
        var list = document.createElement('div');
        list.className = 'time-wheel-list';
        list.setAttribute('aria-hidden', 'true');
        for (var n = from; n <= to; n++) {
            var item = document.createElement('div');
            item.className = 'time-wheel-item';
            item.textContent = pad(n);
            item.dataset.value = n;
            list.appendChild(item);
        }
        box.appendChild(list);

        var wheel = { box: box, value: value };

        // 40 at the text size of 100 %, and it grows with the text (workout-editor.css, in em).
        // From the layout, not getBoundingClientRect: the dialog opens scaled from 0.95
        // (dialogSlideIn), and a row measured then put the wheel a row or two off. The list is
        // the rows and room of two rows above and below; its height in whole pixels, shared by
        // all rows, keeps 64.6 of 170 % without the rounding of one row
        var rows = to - from + 1;
        function rowHeight() {
            return list.offsetHeight / (rows + 4) || 40;
        }

        function shade() {
            var pos = box.scrollTop / rowHeight();
            var current = Math.round(pos);
            var items = list.children;
            for (var i = 0; i < items.length; i++) {
                // as the Tumbler delegate: 1 - |displacement| / (visibleItemCount / 2)
                items[i].style.opacity = Math.max(0, 1 - Math.abs(i - pos) / (VISIBLE / 2)).toFixed(3);
                items[i].classList.toggle('current', i === current);
            }
            wheel.value = Math.min(to, Math.max(from, from + current));
            box.setAttribute('aria-valuenow', wheel.value);
            box.setAttribute('aria-valuetext', pad(wheel.value) + ' ' + label);
        }

        wheel.set = function (v, smooth) {
            v = Math.min(to, Math.max(from, v));
            var top = (v - from) * rowHeight();
            if (smooth && box.scrollTo) {
                box.scrollTo({ top: top, behavior: 'smooth' });
            } else {
                box.scrollTop = top;
            }
            shade();
        };

        var frame = 0;
        box.addEventListener('scroll', function () {
            if (!frame) {
                frame = requestAnimationFrame(function () {
                    frame = 0;
                    shade();
                });
            }
        });
        // a tap on a row above or below the middle turns the wheel to it
        list.addEventListener('click', function (e) {
            var item = e.target.closest('.time-wheel-item');
            if (item) {
                wheel.set(parseInt(item.dataset.value, 10), true);
            }
        });
        box.addEventListener('keydown', function (e) {
            var steps = { ArrowUp: 1, ArrowRight: 1, ArrowDown: -1, ArrowLeft: -1, PageUp: 5, PageDown: -5 };
            if (steps[e.key]) {
                e.preventDefault();
                wheel.set(wheel.value + steps[e.key], true);
            } else if (e.key === 'Home' || e.key === 'End') {
                e.preventDefault();
                wheel.set(e.key === 'Home' ? from : to, true);
            }
        });
        return wheel;
    }

    var open = null;

    function close() {
        if (!open) {
            return;
        }
        open.root.remove();
        if (open.input.isConnected) {
            open.input.focus();
        }
        open = null;
    }

    // The field of the same interval and key on the page now (null when it is gone)
    function fieldLike(input) {
        if (input.isConnected) {
            return input;
        }
        var fields = document.querySelectorAll('input[data-type="' + input.dataset.type + '"]');
        for (var i = 0; i < fields.length; i++) {
            if (fields[i].dataset.index === input.dataset.index && fields[i].dataset.key === input.dataset.key) {
                return fields[i];
            }
        }
        return null;
    }

    function fieldTitle(input) {
        var field = input.closest('.field');
        var label = field ? field.querySelector('label') : null;
        return label ? label.textContent.trim() : '';
    }

    function wheelsFor(input) {
        var parts = String(input.value || '').split(':').map(function (v) {
            return parseInt(v, 10) || 0;
        });
        var hours = tr('workoutEditor.wheelHours', 'hours');
        var min = tr('workoutEditor.wheelMin', 'min');
        var sec = tr('workoutEditor.wheelSec', 'sec');
        if (input.dataset.type === 'pace') {
            // mm:ss, 1:00 and slower; an empty field (no speed yet) opens at 6:00. Taken as
            // seconds, so "4:60" (speedToPace rounds the seconds alone) opens at 5:00
            var total = input.value ? parts[0] * 60 + (parts[1] || 0) : 360;
            total = Math.max(60, total);
            return [
                { label: min, from: 1, to: 99, value: Math.floor(total / 60) },
                { label: sec, from: 0, to: 59, value: total % 60 }
            ];
        }
        // hh:mm:ss; read as parseDuration of workout-editor-app.js reads it ("mm:ss", a bare
        // number of seconds), through the seconds, so "90" opens at 00:01:30
        while (parts.length < 3) {
            parts.unshift(0);
        }
        var seconds = Math.min(99 * 3600 + 59 * 60 + 59, parts[0] * 3600 + parts[1] * 60 + parts[2]);
        return [
            { label: hours, from: 0, to: 99, value: Math.floor(seconds / 3600) },
            { label: min, from: 0, to: 59, value: Math.floor(seconds % 3600 / 60) },
            { label: sec, from: 0, to: 59, value: seconds % 60 }
        ];
    }

    // The dialog of the editor (the custom-dialog of index.html and workout-editor.css) with the
    // wheels in its body
    function openFor(input) {
        close();
        var pace = input.dataset.type === 'pace';
        var spec = wheelsFor(input);

        var root = document.createElement('div');
        root.className = 'custom-dialog time-wheel-dialog';
        var overlay = document.createElement('div');
        overlay.className = 'custom-dialog-overlay';
        root.appendChild(overlay);
        var content = document.createElement('div');
        content.className = 'custom-dialog-content';
        content.setAttribute('role', 'dialog');
        content.setAttribute('aria-modal', 'true');
        root.appendChild(content);

        var header = document.createElement('div');
        header.className = 'custom-dialog-header';
        var title = document.createElement('h3');
        title.id = 'timeWheelTitle';
        title.textContent = fieldTitle(input);
        content.setAttribute('aria-labelledby', title.id);
        header.appendChild(title);
        content.appendChild(header);

        var body = document.createElement('div');
        body.className = 'custom-dialog-body';
        // which wheel is what: "00" alone does not say hours or minutes
        var heads = document.createElement('div');
        heads.className = 'time-wheel-heads';
        heads.setAttribute('aria-hidden', 'true');
        var row = document.createElement('div');
        row.className = 'time-wheel-row';
        var wheels = [];
        spec.forEach(function (s, i) {
            if (i > 0) {
                var gap = document.createElement('span');
                gap.className = 'time-wheel-colon';
                heads.appendChild(gap);
                var colon = document.createElement('span');
                colon.className = 'time-wheel-colon';
                colon.textContent = ':';
                colon.setAttribute('aria-hidden', 'true');
                row.appendChild(colon);
            }
            var head = document.createElement('span');
            head.className = 'time-wheel-head';
            head.textContent = s.label;
            heads.appendChild(head);
            var wheel = makeWheel(s.label, s.from, s.to, s.value);
            wheels.push(wheel);
            row.appendChild(wheel.box);
        });
        var frame = document.createElement('div');
        frame.className = 'time-wheel-frame';
        var band = document.createElement('div');
        band.className = 'time-wheel-band';
        frame.appendChild(band);
        frame.appendChild(row);
        body.appendChild(heads);
        body.appendChild(frame);
        content.appendChild(body);

        var footer = document.createElement('div');
        footer.className = 'custom-dialog-footer';
        var cancel = document.createElement('button');
        cancel.type = 'button';
        cancel.className = 'small';
        cancel.textContent = tr('common.cancel', 'Cancel');
        var ok = document.createElement('button');
        ok.type = 'button';
        ok.className = 'small primary';
        ok.textContent = tr('common.ok', 'OK');
        footer.appendChild(cancel);
        footer.appendChild(ok);
        content.appendChild(footer);

        cancel.addEventListener('click', close);
        overlay.addEventListener('click', close);
        ok.addEventListener('click', function () {
            var text = pace
                ? wheels[0].value + ':' + pad(wheels[1].value)
                : pad(wheels[0].value) + ':' + pad(wheels[1].value) + ':' + pad(wheels[2].value);
            close();
            // The intervals may have been drawn again while the wheels were open (a theme sent by
            // the app): the value goes into the field of the same interval as it is now
            var target = fieldLike(input) || input;
            target.value = text;
            target.dispatchEvent(new Event('input', { bubbles: true }));
            target.dispatchEvent(new Event('change', { bubbles: true }));
            // the change draws the intervals again: the focus goes to the new field, not to the
            // top of the page
            var shown = fieldLike(input);
            if (shown) {
                shown.focus();
            }
        });
        root.addEventListener('keydown', function (e) {
            if (e.key === 'Escape') {
                e.preventDefault();
                close();
            }
        });

        document.body.appendChild(root);
        wheels.forEach(function (wheel) {
            wheel.set(wheel.value, false);
        });
        open = { root: root, input: input };
        wheels[0].box.focus();
    }

    // The fields are built again on every drawing of the intervals: the read-only flag follows
    // the list, and goes when the modern look is switched off
    function mark() {
        var on = modern();
        document.querySelectorAll('input[data-type="duration"], input[data-type="pace"]').forEach(function (el) {
            el.readOnly = on;
            el.classList.toggle('time-wheel-field', on);
            if (on) {
                el.setAttribute('aria-haspopup', 'dialog');
            } else {
                el.removeAttribute('aria-haspopup');
            }
        });
        if (!on) {
            close();
        }
    }

    document.addEventListener('click', function (e) {
        var el = e.target;
        if (modern() && isTimeField(el) && usable(el)) {
            e.preventDefault();
            openFor(el);
        }
    }, true);
    // Enter or Space on the focused field (a keyboard, switch access)
    document.addEventListener('keydown', function (e) {
        var el = e.target;
        if (modern() && isTimeField(el) && usable(el) && (e.key === 'Enter' || e.key === ' ')) {
            e.preventDefault();
            openFor(el);
        }
    }, true);

    // Back of the app (WorkoutEditor.qml, handleBack) closes the wheels first, then an open menu
    // (qz-modern-select.js, loaded before this file)
    var menuBack = window.qzMenuBack;
    window.qzMenuBack = function () {
        if (open) {
            close();
            return true;
        }
        return menuBack ? menuBack() : false;
    };

    document.addEventListener('DOMContentLoaded', function () {
        var list = document.getElementById('intervalList') || document.body;
        new MutationObserver(mark).observe(list, { childList: true, subtree: true });
        window.addEventListener('qzthemechange', mark);
        mark();
    });
})();
