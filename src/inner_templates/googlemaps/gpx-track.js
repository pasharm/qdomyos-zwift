// The GPX route of the workout for both map pages (googlemaps/maps.htm and maps2d/maps.htm): its line, the
// current place on it, the distances and the elevations. Nothing here needs the map library of the page.
//
// The line is the one QZ rides (gpx::open in gpx.cpp): the trkpt points of the file in order, one line through
// all its segments, with what QZ adds itself - the way back with "gpx_loop", the piece from the finish to the
// start when they are less than 300 m apart (QZ does not add this piece with "treadmill_force_speed" on any
// device but a bike: the page does not know the device, and the piece then stays ahead). The routes (rte) and
// the waypoints QZ does not ride.
(function () {
    const EARTH_M = 6371008.8;
    const LOOP_LIMIT_M = 300;   // meter_limit_for_auto_loop of gpx.cpp
    const TRACK_AHEAD = 200;    // pieces looked at past the last one
    const TRACK_NEAR_M = 100;   // the current place is on the line when it is this near to it
    const SAME_M2 = 1;          // square metres: two pieces at the same distance from it

    function radians(degrees) {
        return degrees * Math.PI / 180;
    }

    // The distance between two [lon, lat, ...] points
    function metres(a, b) {
        const dLat = radians(b[1] - a[1]) / 2, dLon = radians(b[0] - a[0]) / 2;
        const h = Math.sin(dLat) * Math.sin(dLat) +
                  Math.sin(dLon) * Math.sin(dLon) * Math.cos(radians(a[1])) * Math.cos(radians(b[1]));
        return 2 * EARTH_M * Math.asin(Math.min(1, Math.sqrt(h)));
    }

    // "data:...;base64,<file>" of QZ as text
    function fileText(content) {
        const bytes = atob(content.substring(content.indexOf(',') + 1));
        // atob gives the bytes of the file one per character; the names in it are UTF-8
        try {
            return decodeURIComponent(escape(bytes));
        } catch (e) {
            return bytes;
        }
    }

    // The trkpt points as [lon, lat, elevation or null]
    function readPoints(text) {
        const nodes = new DOMParser().parseFromString(text, 'application/xml').getElementsByTagNameNS('*', 'trkpt');
        const points = [];
        for (let i = 0; i < nodes.length; i++) {
            const lon = parseFloat(nodes[i].getAttribute('lon')), lat = parseFloat(nodes[i].getAttribute('lat'));
            if (isNaN(lon) || isNaN(lat))
                continue;
            const ele = nodes[i].getElementsByTagNameNS('*', 'ele')[0];
            const height = ele ? parseFloat(ele.textContent) : NaN;
            points.push([lon, lat, isNaN(height) ? null : height]);
        }
        return points;
    }

    // Elevations the file does not have at some of its points: on the straight line between the neighbours that
    // have one, so that the profile does not fall to zero there. False when fewer than two points have it
    function fillElevations(points) {
        const known = [];
        points.forEach(function (point, i) {
            if (point[2] !== null)
                known.push(i);
        });
        if (known.length < 2)
            return false;
        let next = 0;
        points.forEach(function (point, i) {
            while (next < known.length && known[next] < i)
                next++;
            if (point[2] !== null)
                return;
            const a = points[known[Math.max(next - 1, 0)]], b = points[known[Math.min(next, known.length - 1)]];
            const from = known[Math.max(next - 1, 0)], to = known[Math.min(next, known.length - 1)];
            point[2] = to > from ? a[2] + (b[2] - a[2]) * (i - from) / (to - from) : a[2];
        });
        return true;
    }

    // content: the answer of QZ to "getgpxbase64"; gpxLoop: its "gpx_loop" setting. Null without a track
    window.qzGpxTrack = function (content, gpxLoop) {
        let points = readPoints(fileText(content));
        if (points.length < 2)
            return null;
        const hasElevation = fillElevations(points);
        const fileStart = points[0], fileFinish = points[points.length - 1];
        if (gpxLoop && points.length > 2 && metres(fileStart, fileFinish) >= LOOP_LIMIT_M)
            points = points.concat(points.slice(0, points.length - 1).reverse());
        if (metres(points[0], points[points.length - 1]) < LOOP_LIMIT_M)
            points.push(points[0]);

        // The metres from the start and the climb up to each point
        const distances = [0], climbs = [0];
        for (let i = 1; i < points.length; i++) {
            distances.push(distances[i - 1] + metres(points[i - 1], points[i]));
            climbs.push(climbs[i - 1] + (hasElevation ? Math.max(0, points[i][2] - points[i - 1][2]) : 0));
        }

        const track = {
            points: points,
            fileStart: fileStart,
            fileFinish: fileFinish,
            hasElevation: hasElevation,
            total: distances[distances.length - 1],
            index: -1,      // the piece where the current place was found last; -1 - not found yet
            place: null     // [lon, lat] on that piece
        };
        let part = 0;       // where on the piece, 0..1

        // The nearest place to p on the pieces from..to - 1: { index, part, dist2 }, or null. In metres around p
        function nearest(p, from, to) {
            const kx = radians(1) * EARTH_M * Math.cos(radians(p[1])), ky = radians(1) * EARTH_M;
            let best = null;
            for (let i = from; i < to; i++) {
                const ax = (points[i][0] - p[0]) * kx, ay = (points[i][1] - p[1]) * ky;
                const dx = (points[i + 1][0] - points[i][0]) * kx, dy = (points[i + 1][1] - points[i][1]) * ky;
                const len2 = dx * dx + dy * dy;
                // Not back on the piece of the last place: at the turn of "gpx_loop" the last piece there and the
                // first one back lie on one another, and the way back is the next piece
                const low = i === track.index ? part : 0;
                const t = Math.max(low, Math.min(1, len2 > 0 ? -(ax * dx + ay * dy) / len2 : 0));
                const x = ax + t * dx, y = ay + t * dy;
                // Of two pieces that lie on one another (the way there and the way back) the first one: their
                // distances differ by the rounding only
                if (!best || x * x + y * y < best.dist2 - SAME_M2)
                    best = { index: i, part: t, dist2: x * x + y * y };
            }
            return best;
        }

        // The current place of QZ. It is looked for on the pieces just past the last one found, so that the start
        // and the finish of a loop, or the two ways of an out-and-back route, are not mixed up; on the whole line
        // only when it is not there (a part of the workout skipped). False when nothing moved
        track.progress = function (lon, lat) {
            // "nan" from QZ before it has a place
            if (isNaN(lon) || isNaN(lat))
                return false;
            const near2 = TRACK_NEAR_M * TRACK_NEAR_M, last = points.length - 1, from = Math.max(track.index, 0);
            let found = nearest([lon, lat], from, Math.min(from + TRACK_AHEAD, last));
            if (!found || found.dist2 > near2) {
                found = nearest([lon, lat], 0, last);
                if (!found || found.dist2 > near2)
                    return false;
            }
            const a = points[found.index], b = points[found.index + 1];
            const place = [a[0] + found.part * (b[0] - a[0]), a[1] + found.part * (b[1] - a[1])];
            // The same place (a pause): everything stays as it is
            if (found.index === track.index && metres(place, track.place) < 1)
                return false;
            track.index = found.index;
            track.place = place;
            part = found.part;
            return true;
        };

        // The metres from the start to the current place
        track.ridden = function () {
            return track.index < 0 ? 0 :
                distances[track.index] + part * (distances[track.index + 1] - distances[track.index]);
        };

        // The last point not further than m
        function pointAt(m) {
            let low = 0, high = distances.length - 1;
            while (high - low > 1) {
                const middle = Math.floor((low + high) / 2);
                if (distances[middle] <= m)
                    low = middle;
                else
                    high = middle;
            }
            return low;
        }

        // The elevation m metres from the start
        track.elevationAt = function (m) {
            const i = pointAt(m), length = distances[i + 1] - distances[i];
            const t = length > 0 ? Math.max(0, Math.min(1, (m - distances[i]) / length)) : 0;
            return points[i][2] + t * (points[i + 1][2] - points[i][2]);
        };

        // The climb still ahead of m metres from the start
        track.climbAfter = function (m) {
            const i = pointAt(m);
            return climbs[climbs.length - 1] - climbs[i + 1] + Math.max(0, points[i + 1][2] - track.elevationAt(m));
        };
        return track;
    };

    // The settings of QZ with these keys, all undefined without an answer. A reply goes to every open page, so only
    // one with the first key is taken
    window.qzMapSettings = function (keys) {
        return new MainWSQueueElement({
            msg: 'getsettings',
            content: { keys: keys }
        }, function (msg) {
            return msg.msg === 'R_getsettings' && msg.content && keys[0] in msg.content ? msg.content : null;
        }, 15000, 3).enqueue().catch(function () {
            return {};
        });
    };

    // QSettings gives a bool or, from the settings file, the string "true"
    window.qzSettingOn = function (value) {
        return value === true || value === 'true';
    };

    // The GPX file QZ has open, asked once when the page opens; QZ sends the whole file
    window.qzRequestGpx = function () {
        return new MainWSQueueElement({
            msg: 'getgpxbase64'
        }, function (msg) {
            return msg.msg === 'R_getgpxbase64' ? msg.content : null;
        }, 15000, 3).enqueue();
    };
}());
