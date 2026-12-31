#ifndef TRACKLAP_H
#define TRACKLAP_H

#include "sessionline.h"
#include <QList>
#include <cmath>

// The distance of the workout as laps of a running track (the Track Lap tile). For display only: the laps of the saved
// file are those of the Lap button and of the autolap. Counted from the recorded seconds each time, so that another
// length of the track and a workout continued after a restart have the right laps too. The distance is that of the record
// too, not the odometer of the machine: the two may count apart, and a lap would begin in the one and end in the other
namespace tracklap {

// metres of the track in lane one
constexpr int minimumLength = 50;
constexpr int maximumLength = 10000;

struct Lap {
    // 1 - the first
    int number = 1;
    // done in this lap, 0 <= metres < length
    double metres = 0;
    // seconds of this lap, and of the one before it: -1 without one
    int seconds = 0;
    int lastSeconds = -1;
};

// The second of the workout in which its distance was reached, between the two lines around it. `now` for a distance the
// record does not have yet
inline double secondOf(const QList<SessionLine> &session, double km, double now) {
    if (km <= 0)
        return 0;
    int from = 0, to = session.size();
    while (from < to) {
        const int middle = (from + to) / 2;
        if (session.at(middle).distance < km)
            from = middle + 1;
        else
            to = middle;
    }
    if (from == session.size())
        return now;
    const SessionLine &after = session.at(from);
    if (from == 0)
        return qMin<double>(after.elapsedTime, now);
    const SessionLine &before = session.at(from - 1);
    const double way = after.distance - before.distance;
    const double part = way > 0 ? (km - before.distance) / way : 1;
    return qMin(before.elapsedTime + part * (double(after.elapsedTime) - before.elapsedTime), now);
}

// seconds: the time of the workout now, the last line may be a second behind it
inline Lap at(const QList<SessionLine> &session, int seconds, int length) {
    Lap lap;
    const double km = session.isEmpty() ? 0 : session.last().distance;
    length = qBound(minimumLength, length, maximumLength);
    const double metres = std::isfinite(km) ? qMax(0.0, km * 1000.0) : 0.0;
    // 0.4 km as a double is a little less than 400 m
    const int done = static_cast<int>(std::floor(metres / length + 1e-6));
    lap.number = done + 1;
    lap.metres = qMax(0.0, metres - double(done) * length);
    const double start = secondOf(session, done * length / 1000.0, seconds);
    lap.seconds = qMax(0, qRound(seconds - start));
    if (done > 0)
        lap.lastSeconds = qMax(0, qRound(start - secondOf(session, (done - 1) * length / 1000.0, seconds)));
    return lap;
}

} // namespace tracklap

#endif // TRACKLAP_H
