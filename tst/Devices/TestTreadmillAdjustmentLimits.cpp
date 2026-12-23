#include <gtest/gtest.h>

#include "Tools/testsettings.h"
#include "devices/treadmill.h"
#include "qzsettings.h"

namespace {
class AdjustmentTestTreadmill : public treadmill {
  public:
    double sentSpeed() const { return requestSpeed; }
    double sentInclination() const { return requestInclination; }
};

class TreadmillAdjustmentLimitsTest : public ::testing::Test {
  protected:
    TestSettings settings{QStringLiteral("QZTests"), QStringLiteral("TreadmillAdjustmentLimits")};
    AdjustmentTestTreadmill treadmill;

    void SetUp() override {
        settings.qsettings.clear();
        settings.activate();
    }

    void TearDown() override { settings.qsettings.clear(); }

    void set(const QString &key, double value) {
        settings.qsettings.setValue(key, value);
        settings.qsettings.sync();
    }
};
} // namespace

TEST_F(TreadmillAdjustmentLimitsTest, AdjustedSpeedDoesNotPassTheMaximum) {
    set(QZSettings::treadmill_speed_max, 12);
    treadmill.setDifficult(1.5);

    treadmill.changeSpeed(10);
    EXPECT_DOUBLE_EQ(treadmill.sentSpeed(), 12);
    EXPECT_DOUBLE_EQ(treadmill.lastRequestedSpeed().value(), 12);
    EXPECT_TRUE(treadmill.speedAdjustmentAboveMax());

    // a slower target gets the whole adjustment again
    treadmill.changeSpeed(6);
    EXPECT_DOUBLE_EQ(treadmill.sentSpeed(), 9);
    EXPECT_FALSE(treadmill.speedAdjustmentAboveMax());
}

TEST_F(TreadmillAdjustmentLimitsTest, SpeedOffsetDoesNotPassTheMaximum) {
    set(QZSettings::treadmill_speed_max, 12);
    treadmill.setDifficultOffset(3);

    treadmill.changeSpeed(10);
    EXPECT_DOUBLE_EQ(treadmill.sentSpeed(), 12);
    EXPECT_TRUE(treadmill.speedAdjustmentAboveMax());
}

// A request to stop must not become the minimum speed because of the offset
TEST_F(TreadmillAdjustmentLimitsTest, OffsetDoesNotRaiseAStopToTheMinimumSpeed) {
    set(QZSettings::treadmill_speed_max, 12);
    set(QZSettings::treadmill_speed_min, 3);
    treadmill.setDifficultOffset(0.1);

    treadmill.changeSpeed(0);
    EXPECT_DOUBLE_EQ(treadmill.sentSpeed(), 0.1);
}

TEST_F(TreadmillAdjustmentLimitsTest, AdjustedInclinationDoesNotPassTheMaximum) {
    set(QZSettings::treadmill_incline_max, 10);
    treadmill.setInclinationDifficult(2);

    treadmill.changeInclination(8, 8);
    EXPECT_DOUBLE_EQ(treadmill.sentInclination(), 10);
    EXPECT_TRUE(treadmill.inclinationAdjustmentAboveMax());

    treadmill.changeInclination(-2, -2);
    EXPECT_DOUBLE_EQ(treadmill.sentInclination(), -4);
    EXPECT_FALSE(treadmill.inclinationAdjustmentAboveMax());

    treadmill.changeInclination(4, 4);
    EXPECT_DOUBLE_EQ(treadmill.sentInclination(), 8);
}

TEST_F(TreadmillAdjustmentLimitsTest, DefaultLimitsKeepTheAdjustmentAsItWas) {
    treadmill.setDifficult(1.5);
    treadmill.changeSpeed(10);
    EXPECT_DOUBLE_EQ(treadmill.sentSpeed(), 15);
    EXPECT_FALSE(treadmill.speedAdjustmentAboveMax());

    treadmill.setInclinationDifficultOffset(2);
    treadmill.changeInclination(8, 8);
    EXPECT_DOUBLE_EQ(treadmill.sentInclination(), 10);
    EXPECT_FALSE(treadmill.inclinationAdjustmentAboveMax());
}

// The maximum itself, without an adjustment, is not "above": the first press on + still counts
TEST_F(TreadmillAdjustmentLimitsTest, SpeedAtTheMaximumIsNotAboveIt) {
    set(QZSettings::treadmill_speed_max, 12);
    treadmill.changeSpeed(20);
    EXPECT_DOUBLE_EQ(treadmill.sentSpeed(), 12);
    EXPECT_FALSE(treadmill.speedAdjustmentAboveMax());
}
