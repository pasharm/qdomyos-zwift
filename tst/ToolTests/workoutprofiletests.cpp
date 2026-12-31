#include <gtest/gtest.h>

#include "workoutprofile.h"

// The training program as the blocks of the chart on the Next Rows tile (workoutprofile.h)

using workoutprofile::Metric;
using workoutprofile::Step;

namespace {

trainrow timed(int seconds, int power = -1) {
    trainrow row;
    row.duration = QTime(0, 0, 0).addSecs(seconds);
    row.power = power;
    return row;
}

// QZ splits a ramp into rows of a second each
QList<trainrow> ramp(int seconds, int from, int to) {
    QList<trainrow> rows;
    for (int i = 0; i < seconds; i++) {
        trainrow row = timed(1, from + (to - from) * i / (seconds - 1));
        row.rampElapsed = QTime(0, 0, 0).addSecs(i);
        row.rampDuration = QTime(0, 0, 0).addSecs(seconds - 1 - i);
        rows.append(row);
    }
    return rows;
}

} // namespace

TEST(WorkoutProfile, StepsWithATime) {
    const QList<trainrow> rows = {timed(300, 120), timed(240, 265)};
    const QList<Step> steps = workoutprofile::steps(rows, Metric::Power);
    ASSERT_EQ(2, steps.size());
    EXPECT_EQ(300, steps.at(0).seconds);
    EXPECT_EQ(120, steps.at(0).from);
    EXPECT_EQ(120, steps.at(0).to);
    EXPECT_FALSE(steps.at(0).open);
    EXPECT_EQ(1, steps.at(1).firstRow);
    EXPECT_EQ(540, workoutprofile::totalSeconds(steps));
}

TEST(WorkoutProfile, ARampIsOneStep) {
    QList<trainrow> rows = {timed(60, 100)};
    rows.append(ramp(10, 100, 200));
    rows.append(ramp(5, 200, 100));
    rows.append(timed(60, 100));
    const QList<Step> steps = workoutprofile::steps(rows, Metric::Power);
    ASSERT_EQ(trainprogram::logicalSteps(rows, rows.size()), steps.size());
    EXPECT_EQ(10, steps.at(1).seconds);
    EXPECT_EQ(10, steps.at(1).rows);
    EXPECT_EQ(100, steps.at(1).from);
    EXPECT_EQ(200, steps.at(1).to);
    // two ramps one after another stay two
    EXPECT_EQ(5, steps.at(2).seconds);
    EXPECT_EQ(200, steps.at(2).from);
    EXPECT_EQ(100, steps.at(2).to);
    // the last row of the first ramp and the first one of the second
    EXPECT_EQ(1, workoutprofile::stepOfRow(steps, 10));
    EXPECT_EQ(2, workoutprofile::stepOfRow(steps, 11));
    EXPECT_EQ(3, workoutprofile::stepOfRow(steps, 16));
    EXPECT_EQ(-1, workoutprofile::stepOfRow(steps, 17));
}

TEST(WorkoutProfile, StepsWithoutATimeHaveAWidth) {
    trainrow lap = timed(0, 100);
    lap.waitForLap = true;
    trainrow heart = timed(0, 100);
    heart.HRabove = 140;
    trainrow distance = timed(0, 100);
    distance.distance = 1.0;
    trainrow distanceAndSpeed = distance;
    distanceAndSpeed.speed = 10.0;
    const QList<Step> steps =
        workoutprofile::steps({lap, heart, distance, distanceAndSpeed}, Metric::Power);
    ASSERT_EQ(4, steps.size());
    for (int i = 0; i < 3; i++) {
        EXPECT_TRUE(steps.at(i).open) << i;
        EXPECT_EQ(workoutprofile::openStepSeconds, steps.at(i).seconds) << i;
    }
    // 1 km at 10 km/h
    EXPECT_FALSE(steps.at(3).open);
    EXPECT_EQ(360, steps.at(3).seconds);
}

TEST(WorkoutProfile, TheHeightIsTheTargetOfMostOfTheTime) {
    EXPECT_EQ(Metric::None, workoutprofile::mainMetric({}));
    EXPECT_EQ(Metric::None, workoutprofile::mainMetric({timed(60)}));

    trainrow walk = timed(300);
    walk.speed = 5.0;
    walk.inclination = 1.0;
    // of two with the same time the speed
    EXPECT_EQ(Metric::Speed, workoutprofile::mainMetric({walk}));

    trainrow level = timed(60);
    level.resistance = 12;
    EXPECT_EQ(Metric::Speed, workoutprofile::mainMetric({walk, level}));
    EXPECT_EQ(Metric::Resistance, workoutprofile::mainMetric({level, level, level, level, level, level, walk}));

    // an inclination of 0 and below is a target
    trainrow down = timed(60);
    down.inclination = -2.0;
    EXPECT_EQ(Metric::Inclination, workoutprofile::mainMetric({down}));
    EXPECT_EQ(-2.0, workoutprofile::steps({down}, Metric::Inclination).first().from);
}

TEST(WorkoutProfile, AStepWithoutTheTargetHasNoHeight) {
    const QList<Step> steps = workoutprofile::steps({timed(60, 100), timed(30)}, Metric::Power);
    ASSERT_EQ(2, steps.size());
    EXPECT_TRUE(std::isnan(steps.at(1).from));
    EXPECT_TRUE(std::isnan(steps.at(1).to));
    EXPECT_EQ(30, steps.at(1).seconds);
}

TEST(WorkoutProfile, TheMiddleOfAHeartRateRange) {
    trainrow row = timed(60);
    row.HRmin = 120;
    row.HRmax = 139;
    EXPECT_EQ(Metric::HeartRate, workoutprofile::mainMetric({row}));
    EXPECT_EQ(129.5, workoutprofile::steps({row}, Metric::HeartRate).first().from);
}

TEST(WorkoutProfile, ARouteHasNoProfile) {
    trainrow point = timed(5);
    point.inclination = 2.0;
    point.latitude = 45.0;
    point.longitude = 9.0;
    EXPECT_TRUE(workoutprofile::steps({point, point}, Metric::Inclination).isEmpty());
}

TEST(WorkoutProfile, TheCursorStaysInItsStep) {
    trainrow lap = timed(0, 150);
    lap.waitForLap = true;
    const QList<Step> steps = workoutprofile::steps({timed(300, 120), lap, timed(240, 265)}, Metric::Power);
    EXPECT_EQ(0, workoutprofile::position(steps, 0, 0));
    EXPECT_EQ(120, workoutprofile::position(steps, 0, 120));
    EXPECT_EQ(300, workoutprofile::position(steps, 1, 0));
    // five minutes before the Lap button: at the end of its block, not in the next one
    EXPECT_EQ(360, workoutprofile::position(steps, 1, 300));
    EXPECT_EQ(370, workoutprofile::position(steps, 2, 10));
    EXPECT_EQ(300, workoutprofile::position(steps, 1, -5));
    EXPECT_EQ(0, workoutprofile::position(steps, 9, 10));
    EXPECT_EQ(0, workoutprofile::position({}, 0, 10));
}

TEST(WorkoutProfile, ARecordingOfAWorkout) {
    // a program saved by QZ: a row for every second
    QList<trainrow> rows;
    for (int i = 0; i < 600; i++)
        rows.append(timed(1, i < 300 ? 100 : 200));
    QList<Step> steps = workoutprofile::steps(rows, Metric::Power);
    ASSERT_EQ(2, steps.size());
    EXPECT_EQ(300, steps.at(0).seconds);
    EXPECT_EQ(1, workoutprofile::stepOfRow(steps, 300));
    EXPECT_EQ(310, workoutprofile::position(steps, 310, 10));

    // new targets every second are no steps
    rows.clear();
    for (int i = 0; i < 600; i++)
        rows.append(timed(1, 100 + i % 7));
    EXPECT_TRUE(workoutprofile::steps(rows, Metric::Power).isEmpty());

    // two steps of a workout with the same target stay two
    EXPECT_EQ(2, workoutprofile::steps({timed(300, 100), timed(300, 100)}, Metric::Power).size());
}

TEST(WorkoutProfile, ALongRampIsStillOneStep) {
    EXPECT_EQ(1, workoutprofile::steps(ramp(1200, 100, 300), Metric::Power).size());
}

TEST(WorkoutProfile, ARampAfterRowsOfASecond) {
    QList<trainrow> rows = {timed(1, 100), timed(1, 100), timed(1, 100)};
    rows.append(ramp(10, 100, 200));
    rows.append({timed(1, 200), timed(1, 200)});
    const QList<Step> steps = workoutprofile::steps(rows, Metric::Power);
    ASSERT_EQ(3, steps.size());
    EXPECT_EQ(3, steps.at(0).seconds);
    EXPECT_EQ(100, steps.at(0).to);
    EXPECT_EQ(10, steps.at(1).seconds);
    EXPECT_EQ(200, steps.at(1).to);
    EXPECT_EQ(2, steps.at(2).seconds);
}

TEST(WorkoutProfile, NoMoreStepsThanATileHasRoomFor) {
    QList<trainrow> rows;
    for (int i = 0; i < workoutprofile::maxSteps; i++)
        rows.append(timed(20, 100 + i % 2));
    EXPECT_EQ(workoutprofile::maxSteps, workoutprofile::steps(rows, Metric::Power).size());
    rows.append(timed(20, 100));
    EXPECT_TRUE(workoutprofile::steps(rows, Metric::Power).isEmpty());
}
