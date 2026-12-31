#include <gtest/gtest.h>

#include "homeform.h"
#include "tracklap.h"

// The laps of a running track in the recorded seconds of a workout (tracklap.h), and what the tile shows of them

namespace {

// a line per second at the same speed, from the second 1
QList<SessionLine> run(int seconds, double kmh, QList<SessionLine> session = {}) {
    const double from = session.isEmpty() ? 0 : session.last().distance;
    const uint32_t start = session.isEmpty() ? 0 : session.last().elapsedTime;
    for (int i = 1; i <= seconds; i++) {
        SessionLine line;
        line.distance = from + kmh * i / 3600.0;
        line.elapsedTime = start + i;
        session.append(line);
    }
    return session;
}

tracklap::Lap last(const QList<SessionLine> &session, int length) {
    return tracklap::at(session, session.last().elapsedTime, length);
}

} // namespace

TEST(TrackLap, BeforeTheStart) {
    const tracklap::Lap lap = tracklap::at({}, 0, 400);
    EXPECT_EQ(1, lap.number);
    EXPECT_EQ(0, lap.metres);
    EXPECT_EQ(0, lap.seconds);
    EXPECT_EQ(-1, lap.lastSeconds);
}

TEST(TrackLap, AnEvenPace) {
    // 12 km/h: 400 m in two minutes
    const tracklap::Lap lap = last(run(300, 12), 400);
    EXPECT_EQ(3, lap.number);
    EXPECT_NEAR(200, lap.metres, 0.01);
    EXPECT_EQ(60, lap.seconds);
    EXPECT_EQ(120, lap.lastSeconds);
}

TEST(TrackLap, TheLineStartsTheNextLap) {
    const tracklap::Lap lap = last(run(120, 12), 400);
    EXPECT_EQ(2, lap.number);
    EXPECT_NEAR(0, lap.metres, 0.01);
    EXPECT_EQ(0, lap.seconds);
    EXPECT_EQ(120, lap.lastSeconds);
}

TEST(TrackLap, EachLapHasItsOwnTime) {
    // a lap in 120 s, one in 96 s, then 30 s at 12 km/h
    const tracklap::Lap lap = last(run(30, 12, run(96, 15, run(120, 12))), 400);
    EXPECT_EQ(3, lap.number);
    EXPECT_EQ(30, lap.seconds);
    EXPECT_EQ(96, lap.lastSeconds);
}

TEST(TrackLap, AnotherLengthDuringTheWorkout) {
    // the same record: 1000 m in 300 s
    const QList<SessionLine> session = run(300, 12);
    EXPECT_EQ(6, last(session, 200).number);
    EXPECT_EQ(60, last(session, 200).lastSeconds);
    EXPECT_EQ(2, last(session, 1000).number);
    EXPECT_EQ(300, last(session, 1000).lastSeconds);
    EXPECT_EQ(1, last(session, 5000).number);
    EXPECT_EQ(300, last(session, 5000).seconds);
}

TEST(TrackLap, StandingBelongsToTheLap) {
    const tracklap::Lap lap = last(run(60, 0, run(60, 12)), 400);
    EXPECT_EQ(1, lap.number);
    EXPECT_NEAR(200, lap.metres, 0.01);
    EXPECT_EQ(120, lap.seconds);
}

TEST(TrackLap, TheClockIsAheadOfTheRecord) {
    // the line of this second is not there yet
    const tracklap::Lap lap = tracklap::at(run(130, 12), 131, 400);
    EXPECT_EQ(2, lap.number);
    EXPECT_EQ(11, lap.seconds);
    EXPECT_EQ(120, lap.lastSeconds);
}

TEST(TrackLap, AWorkoutThatDoesNotStartAtZero) {
    // the first line of a record may already have a distance
    QList<SessionLine> session = run(60, 12);
    session.removeFirst();
    const tracklap::Lap lap = last(session, 400);
    EXPECT_EQ(1, lap.number);
    EXPECT_EQ(60, lap.seconds);
}

TEST(TrackLap, ALengthOutOfRange) {
    const QList<SessionLine> session = run(60, 12);
    EXPECT_EQ(last(session, 0).number, last(session, tracklap::minimumLength).number);
    SessionLine broken;
    broken.distance = std::nan("");
    broken.elapsedTime = 60;
    EXPECT_EQ(1, last({broken}, 400).number);
}

TEST(TrackLapTile, Texts) {
    tracklap::Lap lap;
    lap.number = 7;
    lap.metres = 260.4;
    lap.seconds = 89;
    lap.lastSeconds = 137;
    const QVariantMap map = homeform::trackLapMap(lap, 400);
    EXPECT_EQ(7, map.value("number").toInt());
    EXPECT_EQ(QStringLiteral("260 m"), map.value("distance").toString());
    EXPECT_DOUBLE_EQ(0.65, map.value("part").toDouble());
    EXPECT_EQ(QStringLiteral("1:29"), map.value("time").toString());
    EXPECT_EQ(QStringLiteral("2:17"), map.value("last").toString());
    lap.lastSeconds = -1;
    EXPECT_EQ(QString(), homeform::trackLapMap(lap, 400).value("last").toString());
}
