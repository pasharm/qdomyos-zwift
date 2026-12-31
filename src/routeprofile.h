#ifndef ROUTEPROFILE_H
#define ROUTEPROFILE_H

#include "trainprogram.h"
#include <QGeoCoordinate>
#include <QList>
#include <QPair>
#include <cmath>

// The loaded route (the rows of a GPX file) as a line to draw, and the place of the workout on it (the Route and the Elevation
// tile). The place is counted by the row of the training program and not by the nearest point: a route there and back passes a
// point twice
namespace routeprofile {

struct Point {
    // km to the east and to the north of the start: the longitude is already narrowed to the latitude
    double x = 0;
    double y = 0;
    // from the start, along the route
    double km = 0;
    // metres, 0 in a file without heights
    double altitude = 0;
};

// The points the rows start at and the end of the last one. Empty for a program that is not a route
inline QList<Point> points(const QList<trainrow> &rows) {
    QList<Point> list;
    double low = 90, high = -90;
    bool heights = false;
    for (const trainrow &row : rows) {
        if (!std::isfinite(row.latitude) || !std::isfinite(row.longitude))
            return list;
        low = qMin(low, row.latitude);
        high = qMax(high, row.latitude);
        heights = heights || (std::isfinite(row.altitude) && row.altitude != 0);
    }
    if (rows.isEmpty())
        return list;
    constexpr double degree = 111.32; // km
    const double narrow = std::cos((low + high) / 2 * 3.14159265358979 / 180);
    const auto add = [&](double latitude, double longitude, double km, double altitude) {
        Point p;
        double east = longitude - rows.first().longitude;
        // over the 180th meridian
        east += east > 180 ? -360 : east < -180 ? 360 : 0;
        p.x = east * narrow * degree;
        p.y = (latitude - rows.first().latitude) * degree;
        p.km = km;
        p.altitude = std::isfinite(altitude) ? altitude : 0;
        list.append(p);
    };
    list.reserve(rows.size() + 1);
    double km = 0;
    for (int i = 0; i < rows.size(); i++) {
        const trainrow &row = rows.at(i);
        add(row.latitude, row.longitude, km, row.altitude);
        const QGeoCoordinate here(row.latitude, row.longitude);
        const bool last = i + 1 == rows.size();
        if (row.distance > 0)
            km += row.distance;
        else if (!last)
            km += here.distanceTo(QGeoCoordinate(rows.at(i + 1).latitude, rows.at(i + 1).longitude)) / 1000.0;
        // no row starts at the finish: it is at the end of the last one
        if (last && row.distance > 0 && std::isfinite(row.azimuth)) {
            const QGeoCoordinate finish = here.atDistanceAndAzimuth(row.distance * 1000.0, row.azimuth);
            // its inclination leads to the height there, -200 - none. A program may have inclinations and no heights: no
            // hill out of nothing
            const double rise = heights && row.inclination > -100 ? row.inclination * row.distance * 10 : 0;
            add(finish.latitude(), finish.longitude(), km, row.altitude + rise);
        }
    }
    return list;
}

// The part of the row that is done, 0 - 1. The rows after the last one are the finish
inline double partOfRow(const QList<Point> &route, int row, double kmDone) {
    if (row < 0 || row + 1 >= route.size())
        return 0;
    const double length = route.at(row + 1).km - route.at(row).km;
    return length > 0 && std::isfinite(kmDone) ? qBound(0.0, kmDone / length, 1.0) : 0;
}

// Where the workout is: the row of the training program and the km done in it. Between two points of the file too, they
// may be far apart
inline Point place(const QList<Point> &route, int row, double kmDone) {
    if (route.isEmpty())
        return Point();
    if (row < 0)
        return route.first();
    if (row + 1 >= route.size())
        return route.last();
    const Point &from = route.at(row), &to = route.at(row + 1);
    const double part = partOfRow(route, row, kmDone);
    Point p;
    p.x = from.x + part * (to.x - from.x);
    p.y = from.y + part * (to.y - from.y);
    p.km = from.km + part * (to.km - from.km);
    p.altitude = from.altitude + part * (to.altitude - from.altitude);
    return p;
}

// The indexes of the points that keep the shape of a line (Ramer - Douglas - Peucker): a file has thousands of them, a
// tile a hundred or two of pixels
inline QList<int> shape(const QList<QPair<double, double>> &line, double tolerance) {
    QList<int> kept;
    if (line.isEmpty())
        return kept;
    QVector<bool> keep(line.size(), false);
    keep[0] = keep[line.size() - 1] = true;
    QList<QPair<int, int>> parts{{0, line.size() - 1}};
    while (!parts.isEmpty()) {
        const QPair<int, int> part = parts.takeLast();
        const QPair<double, double> &a = line.at(part.first), &b = line.at(part.second);
        const double dx = b.first - a.first, dy = b.second - a.second, length = dx * dx + dy * dy;
        double farthest = tolerance;
        int at = -1;
        for (int i = part.first + 1; i < part.second; i++) {
            const double ex = line.at(i).first - a.first, ey = line.at(i).second - a.second;
            const double t = length > 0 ? qBound(0.0, (ex * dx + ey * dy) / length, 1.0) : 0;
            const double distance = std::hypot(ex - t * dx, ey - t * dy);
            if (distance > farthest) {
                farthest = distance;
                at = i;
            }
        }
        if (at >= 0) {
            keep[at] = true;
            parts.append({part.first, at});
            parts.append({at, part.second});
        }
    }
    for (int i = 0; i < keep.size(); i++) {
        if (keep.at(i))
            kept.append(i);
    }
    return kept;
}

// The line of the route with as many points as a tile can show
inline QList<Point> drawn(const QList<Point> &route) {
    QList<QPair<double, double>> line;
    double left = 0, right = 0, low = 0, high = 0;
    for (const Point &p : route) {
        line.append({p.x, p.y});
        left = qMin(left, p.x);
        right = qMax(right, p.x);
        low = qMin(low, p.y);
        high = qMax(high, p.y);
    }
    QList<Point> list;
    for (int i : shape(line, qMax(right - left, high - low) / 1000))
        list.append(route.at(i));
    return list;
}

inline bool hasHeights(const QList<Point> &route) {
    for (const Point &p : route) {
        if (p.altitude != 0)
            return true;
    }
    return false;
}

// The climb up to each point, in metres: the sum of all that goes up. A point without a height is at 0 (gpx::open()), and
// a file with such points between others has too much of it
inline QList<double> climbs(const QList<Point> &route) {
    QList<double> list;
    for (int i = 0; i < route.size(); i++)
        list.append(i == 0 ? 0 : list.last() + qMax(0.0, route.at(i).altitude - route.at(i - 1).altitude));
    return list;
}

// The climb still ahead of a place in a row
inline double climbLeft(const QList<Point> &route, const QList<double> &climbs, int row, double altitude) {
    if (row + 1 >= route.size() || climbs.size() != route.size())
        return 0;
    row = qMax(0, row);
    return climbs.last() - climbs.at(row + 1) + qMax(0.0, route.at(row + 1).altitude - altitude);
}

// The profile of the route with as many points as a tile can show
inline QList<Point> drawnProfile(const QList<Point> &route) {
    QList<QPair<double, double>> line;
    if (route.isEmpty() || route.last().km <= 0)
        return QList<Point>();
    double low = route.first().altitude, high = low;
    for (const Point &p : route) {
        low = qMin(low, p.altitude);
        high = qMax(high, p.altitude);
    }
    for (const Point &p : route)
        line.append({p.km / route.last().km, (p.altitude - low) / qMax(60.0, high - low)});
    QList<Point> list;
    for (int i : shape(line, 0.004))
        list.append(route.at(i));
    return list;
}

} // namespace routeprofile

#endif // ROUTEPROFILE_H
