// The two panels over both maps (googlemaps/maps.htm and maps2d/maps.htm), look in map-panels.css: the elevation
// profile of the whole GPX with the current place on it, and the metrics of the workout; a button for each shows
// and hides it.
(function () {
    const KM_TO_MI = 0.621371, M_TO_FT = 3.28084;
    const MIN_RANGE_M = 40;     // a flat route is not drawn as a mountain
    const UNITS_MS = 10000;     // the unit of the user is asked again this often
    const FREE_PX = 160;        // the map keeps at least this much of the height for the current place

    function t(key, fallback) {
        return window.qzTranslate ? window.qzTranslate(key, fallback) : fallback;
    }

    // QZ sends null for a value it does not have yet (the altitude before the first place)
    function number(value, factor, digits) {
        return typeof value === 'number' ? (value * factor).toFixed(digits) : (0).toFixed(digits);
    }

    function twoDigits(value) {
        const text = String(value || 0);
        return text.length < 2 ? '0' + text : text;
    }

    // The icons are Material Symbols Rounded, Apache License 2.0; these two are on the buttons as well
    const HILL = 'm88-304 160-213q6-8 14.5-12t17.5-4q9 0 17.5 4t14.5 12l136 181q6 8 14 12t18 4q25 0 36-22.5t-4-42.5l-84-111q-8-11-8-24t8-24l100-133q6-8 14.5-12t17.5-4q9 0 17.5 4t14.5 12l280 373q15 20 4 42t-36 22H120q-25 0-36-22t4-42Z';
    const GAUGE = 'M418-340q25 25 63 23.5t55-27.5l169-253q9-14-2.5-25.5T677-625L424-456q-26 18-28.5 54.5T418-340ZM204-160q-22 0-40.5-9.5T134-198q-26-47-40-97.5T80-400q0-83 31.5-156T197-683q54-54 127-85.5T480-800q82 0 154 31t126 84.5q54 53.5 86 125T879-406q1 55-12.5 107.5T825-198q-11 19-29.5 28.5T755-160H204Z';
    // The metrics. km, m: the factors of the unit of the user
    const METRICS = [
        { name: 'speed', key: 'metric.speedTitle', text: 'Speed',
          value: function (content, km, m) { return number(content.speed, km, 2); },
          icon: GAUGE },
        { name: 'cadence', key: 'metric.cadenceTitle', text: 'Cadence',
          value: function (content, km, m) { return number(content.cadence, 1, 0); },
          icon: 'M240-478q0 16 2 31.5t7 30.5q5 17-1 32.5T227-361q-16 8-31.5 1.5T175-383q-8-23-11.5-47t-3.5-48q0-134 93-228t227-94h7l-36-36q-11-11-11-28t11-28q11-11 28-11t28 11l104 104q12 12 12 28t-12 28L507-628q-11 11-28 11t-28-11q-11-11-11-28t11-28l36-36h-7q-100 0-170 70.5T240-478Zm480-4q0-16-2-31.5t-7-30.5q-5-17 1-32.5t21-22.5q16-8 31.5-1.5T785-577q8 23 11.5 47t3.5 48q0 134-93 228t-227 94h-7l36 36q11 11 11 28t-11 28q-11 11-28 11t-28-11L349-172q-12-12-12-28t12-28l104-104q11-11 28-11t28 11q11 11 11 28t-11 28l-36 36h7q100 0 170-70.5T720-482Z' },
        { name: 'heart', key: 'metric.heart', text: 'Heart',
          value: function (content, km, m) { return number(content.heart, 1, 0); },
          icon: 'M451.5-152q-14.5-5-25.5-16l-69-63q-106-97-191.5-192.5T80-634q0-94 63-157t157-63q53 0 100 22.5t80 61.5q33-39 80-61.5T660-854q94 0 157 63t63 157q0 115-85 211T602-230l-68 62q-11 11-25.5 16t-28.5 5q-14 0-28.5-5Z' },
        { name: 'calories', key: 'metric.caloriesTitle', text: 'Calories',
          value: function (content, km, m) { return number(content.calories, 1, 1); },
          icon: 'M160-400q0-113 67-217t184-182q22-15 45.5-1.5T480-760v52q0 34 23.5 57t57.5 23q17 0 32.5-7.5T621-657q8-10 20.5-12.5T665-664q63 45 99 115t36 149q0 88-43 160.5T644-125q17-24 26.5-52.5T680-238q0-40-15-75.5T622-377L480-516 339-377q-29 29-44 64t-15 75q0 32 9.5 60.5T316-125q-70-42-113-114.5T160-400Zm320-4 85 83q17 17 26 38t9 45q0 49-35 83.5T480-120q-50 0-85-34.5T360-238q0-23 9-44.5t26-38.5l85-83Z' },
        { name: 'odometer', key: 'metric.odometer', text: 'Odometer',
          value: function (content, km, m) { return number(content.distance, km, 2); },
          icon: 'M247-167q-47-47-47-113v-327q-35-13-57.5-43.5T120-720q0-50 35-85t85-35q50 0 85 35t35 85q0 39-22.5 69.5T280-607v327q0 33 23.5 56.5T360-200q33 0 56.5-23.5T440-280v-400q0-66 47-113t113-47q66 0 113 47t47 113v327q35 13 57.5 43.5T840-240q0 50-35 85t-85 35q-50 0-85-35t-35-85q0-39 22.5-70t57.5-43v-327q0-33-23.5-56.5T600-760q-33 0-56.5 23.5T520-680v400q0 66-47 113t-113 47q-66 0-113-47Z' },
        { name: 'watt', key: 'metric.watt', text: 'Watt',
          value: function (content, km, m) { return number(content.watts, 1, 0); },
          icon: 'M360-360H236q-24 0-35.5-21.5T203-423l299-430q10-14 26-19.5t33 .5q17 6 25 21t6 32l-32 259h155q26 0 36.5 23t-6.5 43L416-100q-11 13-27 17t-31-3q-15-7-23.5-21.5T328-139l32-221Z' },
        { name: 'elapsed', key: 'metric.elapsed', text: 'Elapsed',
          value: function (content, km, m) { return [content.elapsed_h, content.elapsed_m, content.elapsed_s].map(twoDigits).join(':'); },
          icon: 'M400-840q-17 0-28.5-11.5T360-880q0-17 11.5-28.5T400-920h160q17 0 28.5 11.5T600-880q0 17-11.5 28.5T560-840H400Zm108.5 428.5Q520-423 520-440v-160q0-17-11.5-28.5T480-640q-17 0-28.5 11.5T440-600v160q0 17 11.5 28.5T480-400q17 0 28.5-11.5Zm-168 303Q275-137 226-186t-77.5-114.5Q120-366 120-440t28.5-139.5Q177-645 226-694t114.5-77.5Q406-800 480-800q62 0 119 20t107 58l28-28q11-11 28-11t28 11q11 11 11 28t-11 28l-28 28q38 50 58 107t20 119q0 74-28.5 139.5T734-186q-49 49-114.5 77.5T480-80q-74 0-139.5-28.5Z' },
        { name: 'inclination', key: 'metric.inclinationTitle', text: 'Inclination',
          value: function (content, km, m) { return number(content.inclination, 1, 1); },
          icon: 'M108-255q-12-12-11.5-28.5T108-311l211-214q23-23 57-23t57 23l103 104 208-206h-64q-17 0-28.5-11.5T640-667q0-17 11.5-28.5T680-707h160q17 0 28.5 11.5T880-667v160q0 17-11.5 28.5T840-467q-17 0-28.5-11.5T800-507v-64L593-364q-23 23-57 23t-57-23L376-467 164-255q-11 11-28 11t-28-11Z' },
        { name: 'resistance', key: 'metric.resistanceTitle', text: 'Resistance',
          value: function (content, km, m) { return number(content.resistance, 1, 0); },
          icon: 'M282-622 168-508q-11 11-27.5 11.5T112-508q-11-11-11.5-27.5T111-564l29-30-28-28q-12-12-12-28t12-28l56-56-29-30q-11-11-11-27.5t12-28.5q11-11 27.5-11.5T196-821l30 29 56-56q12-12 28-12t28 12l28 28 30-29q11-11 27.5-11t28.5 12q11 11 11 28t-11 28L338-678l340 340 114-114q11-11 27.5-11.5T848-452q11 11 11.5 27.5T849-396l-29 30 28 28q12 12 12 28t-12 28l-56 56 29 30q11 11 11 27.5T820-140q-11 11-27.5 11.5T764-139l-30-29-56 56q-12 12-28 12t-28-12l-28-28-30 29q-11 11-27.5 11T508-112q-11-11-11-28t11-28l114-114-340-340Z' },
        { name: 'altitude', key: 'metric.altitude', text: 'Altitude',
          value: function (content, km, m) { return number(content.altitude, m, 1); },
          icon: HILL },
        { name: 'elevation', key: 'metric.elevationTitle', text: 'Elevation',
          value: function (content, km, m) { return number(content.elevation, m, 2); },
          icon: 'M120-80q-25 0-36-22t4-42l160-213q6-8 14.5-12t17.5-4q9 0 17.5 4t14.5 12l124 165q10 14 26 16t30-8q14-10 16.5-26.5T500-241l-72-95q-8-11-8-24t8-24l100-133q6-8 14.5-12t17.5-4q9 0 17.5 4t14.5 12l280 373q15 20 4 42t-36 22H120Zm611.5-411.5Q720-503 720-520v-128l-37 36q-11 11-27 11.5T628-612q-11-11-11-28t11-28l104-104q12-12 28-12t28 12l104 104q12 12 12 28t-12 28q-12 12-28.5 12T835-612l-35-35v127q0 17-11.5 28.5T760-480q-17 0-28.5-11.5Z' }
    ];

    function add(parent, tag, className) {
        const element = document.createElement(tag);
        element.className = className;
        parent.appendChild(element);
        return element;
    }

    function addIcon(parent, path) {
        const icon = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
        icon.setAttribute('viewBox', '0 -960 960 960');
        icon.setAttribute('aria-hidden', 'true');
        const shape = document.createElementNS('http://www.w3.org/2000/svg', 'path');
        shape.setAttribute('d', path);
        icon.appendChild(shape);
        parent.appendChild(icon);
    }

    // metricsShown: the metrics are on the screen from the start. covered(px): called when the panels cover
    // another height of the map from its bottom edge, 0 when both are hidden
    window.qzMapPanels = function (metricsShown, covered) {
        const box = add(document.body, 'div', 'qz-panels');
        const buttons = add(box, 'div', 'qz-panel-buttons');
        let row = add(box, 'div', 'qz-panel-row');
        const profile = add(row, 'div', 'qz-panel qz-profile');
        const line1 = add(profile, 'div', 'qz-profile-line'), line2 = add(profile, 'div', 'qz-profile-line');
        const riddenText = add(line1, 'b', '');
        const heightText = add(line2, 'span', ''), climbText = add(line2, 'span', '');
        const canvas = add(add(profile, 'div', 'qz-profile-chart'), 'canvas', '');
        canvas.setAttribute('aria-hidden', 'true');
        const metrics = add(row, 'div', 'qz-panel qz-metrics');

        let track = null, miles = false, lastContent = {}, lastCovered = 0;
        const shown = { profile: true, metrics: metricsShown };

        // Six lines and five: side by side where the screen is wide, one under the other where it is narrow
        const columns = [add(metrics, 'div', ''), add(metrics, 'div', '')];
        // A list for a screen reader: without the roles some WebViews run the lines together, "Speed:0.00Cadence:0"
        columns.forEach(function (column) {
            column.setAttribute('role', 'list');
        });
        const lines = METRICS.map(function (metric, i) {
            const line = add(columns[i < 6 ? 0 : 1], 'div', 'qz-metric qz-metric-' + metric.name);
            line.setAttribute('role', 'listitem');
            addIcon(line, metric.icon);
            return { metric: metric, name: add(line, 'span', 'qz-metric-name'), value: add(line, 'span', 'qz-metric-value') };
        });

        function addButton(panel, path) {
            const button = add(buttons, 'button', '');
            button.type = 'button';
            addIcon(button, path);
            button.addEventListener('click', function () {
                shown[panel] = !shown[panel];
                update();
            });
            return button;
        }
        const profileButton = addButton('profile', HILL), metricsButton = addButton('metrics', GAUGE);

        function hasProfile() {
            return !!track && track.hasElevation;
        }

        function writeMetrics() {
            lines.forEach(function (line) {
                line.name.textContent = t(line.metric.key, line.metric.text) + ':';
                line.value.textContent = line.metric.value(lastContent, miles ? KM_TO_MI : 1, miles ? M_TO_FT : 1);
            });
        }

        function drawProfile() {
            if (!hasProfile() || !shown.profile)
                return;
            const ridden = track.ridden(), height = track.elevationAt(ridden);
            const far = miles ? KM_TO_MI / 1000 : 1 / 1000, high = miles ? M_TO_FT : 1;
            const farUnit = miles ? t('unit.mi', 'mi') : t('unit.km', 'km');
            const highUnit = miles ? t('unit.ft', 'ft') : t('unit.m', 'm');
            riddenText.textContent = (ridden * far).toFixed(1) + ' / ' + (track.total * far).toFixed(1) + ' ' + farUnit;
            heightText.textContent = Math.round(height * high) + ' ' + highUnit;
            climbText.textContent = '\u2191 ' + Math.round(track.climbAfter(ridden) * high) + ' ' + highUnit;

            const width = canvas.parentNode.clientWidth, tall = canvas.parentNode.clientHeight;
            if (width < 2 || tall < 2)
                return;
            const scale = window.devicePixelRatio || 1;
            canvas.width = Math.round(width * scale);
            canvas.height = Math.round(tall * scale);
            const context = canvas.getContext('2d');
            context.scale(scale, scale);
            const look = getComputedStyle(profile);
            const heights = [];
            for (let x = 0; x <= width; x++)
                heights.push(track.elevationAt(track.total * x / width));
            let low = Math.min.apply(null, heights), top = Math.max.apply(null, heights);
            if (top - low < MIN_RANGE_M) {
                low = (top + low - MIN_RANGE_M) / 2;
                top = low + MIN_RANGE_M;
            }
            // Room for the dot above the highest place and for the edge of the line below the lowest one
            const yOf = function (value) {
                return tall - 3 - (value - low) / (top - low) * (tall - 11);
            };
            // The fill below the line from x1 to x2
            const fill = function (x1, x2, alpha) {
                context.globalAlpha = alpha;
                context.beginPath();
                context.moveTo(x1, tall);
                context.lineTo(x1, yOf(track.elevationAt(track.total * x1 / width)));
                for (let x = Math.ceil(x1); x < x2; x++)
                    context.lineTo(x, yOf(heights[x]));
                context.lineTo(x2, yOf(track.elevationAt(track.total * x2 / width)));
                context.lineTo(x2, tall);
                context.fill();
                context.globalAlpha = 1;
            };
            const here = track.total > 0 ? ridden / track.total * width : 0;
            // The colour of the line on the 2D map in the classic look, the accent of the theme in the modern one
            context.fillStyle = context.strokeStyle = document.documentElement.classList.contains('modern') ?
                look.getPropertyValue('--qz-accent').trim() : '#1565C0';
            fill(0, here, 0.75);
            fill(here, width, 0.25);
            context.lineWidth = 1.5;
            context.beginPath();
            heights.forEach(function (value, x) {
                context.lineTo(x, yOf(value));
            });
            context.stroke();
            // The current place: a dot on a line down the chart, whole at both ends of the route too
            const dot = Math.max(7, Math.min(width - 7, here));
            context.strokeStyle = look.color;
            context.beginPath();
            context.moveTo(dot, 0);
            context.lineTo(dot, tall);
            context.stroke();
            context.fillStyle = '#FFA500';
            context.strokeStyle = '#FFFFFF';
            context.lineWidth = 2;
            context.beginPath();
            context.arc(dot, Math.max(7, Math.min(tall - 7, yOf(height))), 6, 0, 2 * Math.PI);
            context.fill();
            context.stroke();
        }

        function writeButton(button, on, name) {
            // The title is the name for a screen reader too: with aria-label next to aria-pressed WebView 159
            // gives Android a toggle button without a name
            button.title = name;
            button.setAttribute('aria-pressed', on ? 'true' : 'false');
        }

        // Shows or hides the element; true: it was hidden and is on the page now
        function show(element, on) {
            const appears = on && element.style.display === 'none';
            element.style.display = on ? '' : 'none';
            return appears;
        }

        // Before version 137 WebView keeps the children of the box it once gave to a screen reader, and a panel or a
        // button shown later stays out of the reach of TalkBack. From version 98 on it reads the box again when
        // something in it is deleted, so the panels move into a new row and the old one goes
        function renewRow() {
            const old = row;
            row = old.cloneNode(false);
            while (old.firstChild)
                row.appendChild(old.firstChild);
            box.replaceChild(row, old);
        }

        // After a button, a new size of the page, a new track, look or language
        function update() {
            const withProfile = hasProfile() && shown.profile;
            show(profileButton, hasProfile());
            const profileAppears = show(profile, withProfile), metricsAppear = show(metrics, shown.metrics);
            if (profileAppears || metricsAppear)
                renewRow();
            box.classList.toggle('qz-panels-both', withProfile && shown.metrics);
            // The page moves what the panels would cover (the attribution of the tiles on the 2D map)
            document.documentElement.classList.toggle('qz-panels-shown', withProfile || shown.metrics);
            writeButton(profileButton, shown.profile, t('map.elevationProfile', 'Elevation profile'));
            writeButton(metricsButton, shown.metrics, t('map.workoutMetrics', 'Workout metrics'));
            writeMetrics();
            drawProfile();
            const height = withProfile || shown.metrics ?
                window.innerHeight - Math.round(row.getBoundingClientRect().top) : 0;
            const free = Math.max(0, Math.min(height, window.innerHeight - FREE_PX));
            if (free !== lastCovered) {
                lastCovered = free;
                covered(free);
            }
        }
        window.addEventListener('resize', update);
        window.addEventListener('qzthemechange', update);
        document.addEventListener('qz-translations-updated', update);

        // The metrics of the workout: QZ sends them itself about once a second
        function nextMetrics() {
            new MainWSQueueElement(null, function (msg) {
                return msg.msg === 'workout' ? msg.content : null;
            }).enqueue().then(function (content) {
                lastContent = content;
                if (shown.metrics)
                    writeMetrics();
                nextMetrics();
            });
        }
        nextMetrics();

        // The map stays open for the whole run of the app, the unit can change in the settings meanwhile. Without an
        // answer the last one stays
        function askUnits() {
            window.qzMapSettings(['miles_unit']).then(function (settings) {
                const now = 'miles_unit' in settings ? window.qzSettingOn(settings.miles_unit) : miles;
                if (now !== miles) {
                    miles = now;
                    update();
                }
                setTimeout(askUnits, UNITS_MS);
            });
        }
        update();
        askUnits();

        return {
            // track: from qzGpxTrack(), or null
            setTrack: function (newTrack) {
                track = newTrack;
                update();
            },
            // track.progress() has found another place
            placeChanged: drawProfile
        };
    };
}());
