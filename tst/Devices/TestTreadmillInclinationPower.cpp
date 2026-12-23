#include <gtest/gtest.h>

#include "Tools/testsettings.h"
#include "devices/treadmill.h"

// In the heart rate zone mode QZ keeps the effort when the inclination changes: homeform::update() asks the treadmill
// on every tick for the speed with the power of the previous tick. The runner stands on the belt, so the answer must
// never come from an old speed or from a power on another scale than the estimate.

namespace {
const double WEIGHT = 75;

class InclinationPowerTreadmill : public treadmill {
  public:
    InclinationPowerTreadmill() { m_watt.setType(metric::METRIC_WATT, deviceType()); }

    // one tick of homeform::update(); as a driver does, the estimate goes to m_watt before it
    double tick(double speed, double inclination) {
        Speed = speed;
        Inclination = inclination;
        m_watt = watts(WEIGHT);
        return speedAfterInclinationChange(WEIGHT);
    }
    double tickWithPower(double speed, double inclination, double power) {
        Speed = speed;
        Inclination = inclination;
        m_watt = power;
        return speedAfterInclinationChange(WEIGHT);
    }
};

class TreadmillInclinationPowerTest : public ::testing::Test {
  protected:
    TestSettings settings{QStringLiteral("QZTests"), QStringLiteral("TreadmillInclinationPower")};
    InclinationPowerTreadmill device;

    void SetUp() override {
        settings.activate();
        settings.qsettings.clear();
    }
    void TearDown() override { settings.qsettings.clear(); }
};
} // namespace

TEST_F(TreadmillInclinationPowerTest, KeepsThePowerWhenTheInclinationChanges) {
    EXPECT_DOUBLE_EQ(device.tick(10, 0), 0); // nothing to compare with yet
    EXPECT_DOUBLE_EQ(device.tick(10, 0), 0);
    EXPECT_DOUBLE_EQ(device.tick(10, 1), 9.6);
    EXPECT_DOUBLE_EQ(device.tick(9.6, 1), 0);
    EXPECT_DOUBLE_EQ(device.tick(9.6, 0), 10);
}

// 10 km/h at 10% is 270 W, which is 13.7 km/h on the flat
TEST_F(TreadmillInclinationPowerTest, ForgetsTheSpeedOfEarlierTicks) {
    device.tick(10, 10);
    device.tick(10, 10);
    // the zone mode is off here: homeform goes on asking and leaves the answer
    device.tick(4, 10);
    device.tick(4, 0);
    EXPECT_DOUBLE_EQ(device.tick(4, 0), 0);
    EXPECT_DOUBLE_EQ(device.tick(4, 1), 3.6);
}

TEST_F(TreadmillInclinationPowerTest, WattGainDoesNotRaiseTheSpeed) {
    settings.qsettings.setValue(QZSettings::watt_gain, 1.2);
    device.tick(10, 1);
    EXPECT_DOUBLE_EQ(device.tick(10, 0), 10.4);
}

TEST_F(TreadmillInclinationPowerTest, MeasuredPowerDoesNotRaiseTheSpeed) {
    device.tickWithPower(10, 1, 300);
    EXPECT_DOUBLE_EQ(device.tickWithPower(10, 0, 300), 10.4);
}

TEST_F(TreadmillInclinationPowerTest, SlowDescentLeavesTheSpeed) {
    // the estimate at 1 km/h and -3% is below zero
    device.tick(1, -3);
    EXPECT_DOUBLE_EQ(device.tick(1, 0), 0);
    device.tick(1, -3);
    EXPECT_DOUBLE_EQ(device.tick(1, -2.5), 0);
    EXPECT_DOUBLE_EQ(treadmill::speedAtSamePower(WEIGHT, 1, -3, 0), 0);
}

TEST_F(TreadmillInclinationPowerTest, SlowingDownIsNotUndone) {
    device.tick(10, 1);
    EXPECT_DOUBLE_EQ(device.tick(4, 0), 4.4); // not 10.4
    device.tick(10, 1);
    EXPECT_DOUBLE_EQ(device.tick(9, 0), 9.3);
    device.tick(10, 0);
    EXPECT_DOUBLE_EQ(device.tick(4, 1), 4); // uphill: not above the current speed
}

// uphill the belt slows down because of the requests themselves: the power to keep is still the one of the previous tick
TEST_F(TreadmillInclinationPowerTest, FollowsItsOwnRequestsUphill) {
    device.tick(10, 0);
    EXPECT_DOUBLE_EQ(device.tick(9.8, 1), 9.6);
}

TEST_F(TreadmillInclinationPowerTest, SpeedingUpKeepsThePowerOfThePreviousTick) {
    device.tick(4, 1);
    EXPECT_DOUBLE_EQ(device.tick(6, 0), 4.4);
}

TEST_F(TreadmillInclinationPowerTest, StoppedBeltIsNotStarted) {
    device.tick(10, 5);
    EXPECT_DOUBLE_EQ(device.tick(0, 0), 0);
    EXPECT_DOUBLE_EQ(device.tick(0, 5), 0);
}

TEST_F(TreadmillInclinationPowerTest, NoPowerNoRequest) {
    device.tickWithPower(10, 0, 0); // as while paused
    EXPECT_DOUBLE_EQ(device.tickWithPower(10, 5, 0), 0);
}
