#include <gtest/gtest.h>

#include "homeform.h"

// What the chart of the Next Rows tile gets: homeform::workoutProfile()

namespace {

const double ftp = 250.0;

trainrow timed(int seconds, int power = -1) {
    trainrow row;
    row.duration = QTime(0, 0, 0).addSecs(seconds);
    row.power = power;
    return row;
}

homeform::WorkoutPlace at(int row, int remaining, int elapsed = 0, double distance = 0) {
    homeform::WorkoutPlace place;
    place.row = row;
    place.remainingSeconds = remaining;
    place.elapsedSeconds = elapsed;
    place.distanceDone = distance;
    return place;
}

QString text(const QVariant &step, const char *key) { return step.toMap().value(QLatin1String(key)).toString(); }


} // namespace

TEST(WorkoutProfileTile, PowerIntervals) {
    const QList<trainrow> rows = {timed(300, 120), timed(240, 265), timed(180, 140), timed(240, 265), timed(300, 110)};
    const QVariantMap profile = homeform::workoutProfile(rows, at(1, 200), ftp, false);
    EXPECT_EQ(QStringLiteral("watt"), profile.value("metric").toString());
    EXPECT_EQ(5, profile.value("steps").toList().size());
    EXPECT_EQ(1260, profile.value("total").toInt());
    EXPECT_EQ(340, profile.value("position").toInt());
    EXPECT_EQ(2, profile.value("step").toInt());
    EXPECT_EQ(QStringLiteral("3:20"), profile.value("left").toString());
    EXPECT_EQ(QStringLiteral("15:20"), profile.value("leftTotal").toString());
    EXPECT_EQ(QStringLiteral("Z5"), text(profile.value("now"), "zone"));
    EXPECT_EQ(QStringLiteral("265 W"), text(profile.value("now"), "target"));
    const QVariantList next = profile.value("next").toList();
    ASSERT_EQ(3, next.size());
    EXPECT_EQ(QStringLiteral("140 W"), text(next.at(0), "target"));
    EXPECT_EQ(QStringLiteral("3:00"), text(next.at(0), "end"));

    // the last step
    EXPECT_TRUE(homeform::workoutProfile(rows, at(4, 10), ftp, false).value("next").toList().isEmpty());
}

TEST(WorkoutProfileTile, WithoutAnFtpThereAreNoZones) {
    const QVariantMap profile = homeform::workoutProfile({timed(300, 120)}, at(0, 300), 0, false);
    EXPECT_EQ(QString(), text(profile.value("now"), "zone"));
    EXPECT_EQ(QStringLiteral("120 W"), text(profile.value("now"), "target"));
}

TEST(WorkoutProfileTile, ARampShowsTheTargetOfNow) {
    QList<trainrow> rows;
    for (int i = 0; i < 10; i++) {
        trainrow row = timed(1, 100 + 10 * i);
        row.rampElapsed = QTime(0, 0, 0).addSecs(i);
        row.rampDuration = QTime(0, 0, 0).addSecs(9 - i);
        rows.append(row);
    }
    rows.append(timed(60, 100));
    const QVariantMap profile = homeform::workoutProfile(rows, at(5, 1), ftp, false);
    EXPECT_EQ(2, profile.value("steps").toList().size());
    EXPECT_EQ(QStringLiteral("150 W"), text(profile.value("now"), "target"));
    EXPECT_EQ(5, profile.value("position").toInt());
    EXPECT_EQ(QStringLiteral("0:05"), profile.value("left").toString());
    const QVariantMap ramp = profile.value("steps").toList().first().toMap();
    EXPECT_EQ(100, ramp.value("from").toInt());
    EXPECT_EQ(190, ramp.value("to").toInt());
}

TEST(WorkoutProfileTile, ADistanceMovesWithTheDistance) {
    trainrow row = timed(0);
    row.speed = 10.0;
    row.distance = 1.0;
    // the belt stands: no time left is known, and the cursor stays where it is
    const QVariantMap profile = homeform::workoutProfile({row, row}, at(0, 0, 400, 0.25), ftp, false);
    EXPECT_EQ(90, profile.value("position").toInt());
    EXPECT_EQ(QStringLiteral("0.75 km"), profile.value("left").toString());
    EXPECT_EQ(QString(), profile.value("metric").toString());
}

TEST(WorkoutProfileTile, TheLapButtonEndsAStep) {
    trainrow lap = timed(0, 150);
    lap.waitForLap = true;
    const QVariantMap profile = homeform::workoutProfile({lap, timed(60, 100)}, at(0, 0, 20), ftp, false);
    EXPECT_EQ(QStringLiteral("Lap"), profile.value("left").toString());
    EXPECT_EQ(20, profile.value("position").toInt());
    // nobody knows when the button is pressed
    EXPECT_EQ(QString(), profile.value("leftTotal").toString());
    EXPECT_TRUE(profile.value("steps").toList().first().toMap().value("open").toBool());
}

TEST(WorkoutProfileTile, TheLapButtonEndsAStepWithADurationToo) {
    // from the file, or written by the program when the button was pressed
    trainrow lap = timed(300, 150);
    lap.waitForLap = true;
    const QVariantMap now = homeform::workoutProfile({lap, timed(60, 100)}, at(0, 0, 20), ftp, false);
    EXPECT_EQ(QStringLiteral("Lap"), now.value("left").toString());
    EXPECT_EQ(QString(), now.value("leftTotal").toString());
    const QVariantMap ahead = homeform::workoutProfile({timed(60, 100), lap}, at(0, 40), ftp, false);
    EXPECT_EQ(QString(), ahead.value("leftTotal").toString());
    // the block is as wide as the duration
    EXPECT_EQ(300, ahead.value("steps").toList().last().toMap().value("seconds").toInt());
    EXPECT_TRUE(ahead.value("steps").toList().last().toMap().value("open").toBool());
}

TEST(WorkoutProfileTile, AStepWithoutATargetHasNoBlock) {
    const QVariantMap profile = homeform::workoutProfile({timed(60, 100), timed(30)}, at(1, 30), ftp, false);
    EXPECT_FALSE(profile.value("steps").toList().at(1).toMap().contains("from"));
    EXPECT_EQ(QString(), text(profile.value("now"), "target"));
}

TEST(WorkoutProfileTile, NothingWithoutAProgramOrOnARoute) {
    EXPECT_TRUE(homeform::workoutProfile({}, at(0, 0), ftp, false).isEmpty());
    trainrow point = timed(5);
    point.inclination = 2.0;
    point.latitude = 45.0;
    EXPECT_TRUE(homeform::workoutProfile({point}, at(0, 5), ftp, false).isEmpty());
}

TEST(WorkoutProfileTile, HeartRateTargetsHaveTheirZones) {
    trainrow zone = timed(60);
    zone.zoneHR = 3;
    EXPECT_EQ(QStringLiteral("heart_zone"), homeform::workoutProfile({zone}, at(0, 60), ftp, false).value("metric").toString());
    trainrow range = timed(60);
    range.HRmin = 120;
    range.HRmax = 139;
    EXPECT_EQ(QStringLiteral("heart"), homeform::workoutProfile({range}, at(0, 60), ftp, false).value("metric").toString());
}

TEST(WorkoutProfileTile, MilesInTheTargets) {
    trainrow row = timed(60);
    row.speed = 10.0;
    EXPECT_EQ(QStringLiteral("6.2 mph"), text(homeform::workoutProfile({row}, at(0, 60), ftp, true).value("now"), "target"));
}

TEST(WorkoutProfileTile, TheTimeLeftIsThatOfTheStepTheProgramIsIn) {
    trainprogram program({timed(300, 100), timed(60, 200)}, nullptr);
    trainprogram::State state;
    state.rows = {timed(300, 100), timed(60, 200)};
    state.loadedRows = state.rows;
    state.currentStep = 1;
    state.ticks = 310;
    program.resume(state);
    EXPECT_EQ(50, program.currentRowSecondsLeft());
    // shifted back: still the second step, later
    state.ticks = 280;
    program.resume(state);
    EXPECT_EQ(1, program.currentRowIndex());
    EXPECT_EQ(80, program.currentRowSecondsLeft());
    const QVariantMap profile =
        homeform::workoutProfile(program.rows, at(program.currentRowIndex(), program.currentRowSecondsLeft()), ftp, false);
    EXPECT_EQ(QStringLiteral("1:20"), profile.value("left").toString());
    EXPECT_EQ(QStringLiteral("1:20"), profile.value("leftTotal").toString());
    EXPECT_EQ(300, profile.value("position").toInt());
    // waiting for the start
    state.currentStep = 0;
    state.ticks = -20;
    program.resume(state);
    EXPECT_EQ(320, program.currentRowSecondsLeft());
}
