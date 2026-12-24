#pragma once

#include <QByteArray>
#include <gtest/gtest.h>

#include "Tools/testsettings.h"
#include "devices/wahookickruntreadmill/wahookickruntreadmill.h"

TEST(WahooKickrRunFtmsRegressionTest, ParsesActualInclinationFromStephanLoggedTreadmillData) {
    const auto onePercent = wahookickruntreadmill::parseFtmsTreadmillData(
        QByteArray::fromHex("0c002c018d00000a00ff7f"));
    const auto twoPercent = wahookickruntreadmill::parseFtmsTreadmillData(
        QByteArray::fromHex("0c002c018f00001400ff7f"));

    ASSERT_TRUE(onePercent.hasInclination);
    EXPECT_NEAR(onePercent.inclination, 1.0, 0.001);
    ASSERT_TRUE(twoPercent.hasInclination);
    EXPECT_NEAR(twoPercent.inclination, 2.0, 0.001);
}

TEST(WahooKickrRunFtmsRegressionTest, HandlesTreadmillDataWithoutAnInclinationField) {
    const auto data = wahookickruntreadmill::parseFtmsTreadmillData(
        QByteArray::fromHex("00002c01"));

    EXPECT_FALSE(data.hasInclination);
}

TEST(WahooKickrRunFtmsRegressionTest, EncodesSignedInclinationWithinKickrRunRange) {
    EXPECT_EQ(wahookickruntreadmill::encodeFtmsInclination(-3.0), QByteArray::fromHex("03e2ff"));
    EXPECT_EQ(wahookickruntreadmill::encodeFtmsInclination(-2.0), QByteArray::fromHex("03ecff"));
    EXPECT_EQ(wahookickruntreadmill::encodeFtmsInclination(15.0), QByteArray::fromHex("039600"));
}

class WahooKickrRunPendingSpeed : public wahookickruntreadmill {
  public:
    WahooKickrRunPendingSpeed() : wahookickruntreadmill(true, true) {}
    double pendingSpeed() const { return requestSpeed; }
    void setBeltSpeed(double speed) { Speed = speed; }
};

class WahooKickrRunPendingSpeedTest : public ::testing::Test {
  protected:
    TestSettings settings{QStringLiteral("QZTests"), QStringLiteral("WahooKickrRun")};
    WahooKickrRunPendingSpeed device;

    void SetUp() override {
        settings.activate();
        settings.qsettings.clear();
    }
};

TEST_F(WahooKickrRunPendingSpeedTest, IgnoresAppSpeedWhilePendingWithAutoResistanceOff) {
    device.setAutoResistance(true);
    device.changeSpeed(8.5);
    ASSERT_NEAR(device.pendingSpeed(), 8.5, 0.001);

    device.setAutoResistance(false);
    device.changeSpeed(12.0);
    EXPECT_NEAR(device.pendingSpeed(), 8.5, 0.001);
}

// The Speed tile counts its step from the pending speed, so the second press already carries the first one
TEST_F(WahooKickrRunPendingSpeedTest, SecondPressOfTheSpeedTileAddsOneStep) {
    device.setBeltSpeed(8.0);
    device.changeSpeed(8.5);
    ASSERT_NEAR(device.requestedSpeed(), 8.5, 0.001);

    device.changeSpeed(device.requestedSpeed() + 0.5);
    EXPECT_NEAR(device.pendingSpeed(), 9.0, 0.001);
    EXPECT_NEAR(device.lastRequestedSpeed().value(), 9.0, 0.001);
    EXPECT_NEAR(device.lastRawSpeedRequested(), 9.0, 0.001);
}

// A preset, an app and a training program send the speed itself, not a step
TEST_F(WahooKickrRunPendingSpeedTest, AbsoluteSpeedReplacesThePendingOne) {
    device.changeSpeed(8.0);
    device.changeSpeed(8.0);
    EXPECT_NEAR(device.pendingSpeed(), 8.0, 0.001);

    device.changeSpeed(5.0);
    EXPECT_NEAR(device.pendingSpeed(), 5.0, 0.001);
}

// A negative request is not sent, so it must not replace a pending stop
TEST_F(WahooKickrRunPendingSpeedTest, MinusOverAPendingStopKeepsTheStop) {
    device.setBeltSpeed(0.5);
    device.changeSpeed(0.0);
    device.changeSpeed(device.requestedSpeed() - 0.5);
    EXPECT_NEAR(device.pendingSpeed(), 0.0, 0.001);
}

TEST_F(WahooKickrRunPendingSpeedTest, StopWithANegativeTileOffsetReplacesThePendingSpeed) {
    device.setBeltSpeed(8.0);
    device.setDifficultOffset(-0.1);
    device.changeSpeed(5.0);
    device.changeSpeed(0.0);
    EXPECT_NEAR(device.pendingSpeed(), 0.0, 0.001);
    EXPECT_NEAR(device.lastRequestedSpeed().value(), 0.0, 0.001);
}

TEST_F(WahooKickrRunPendingSpeedTest, StopWithAPositiveTileOffsetReplacesThePendingSpeed) {
    device.setBeltSpeed(8.0);
    device.setDifficultOffset(0.1);
    device.changeSpeed(5.0);
    device.changeSpeed(0.0);
    EXPECT_NEAR(device.pendingSpeed(), 0.0, 0.001);
}

// 0 minus an offset of 1 is -1, the value that means "no request"
TEST_F(WahooKickrRunPendingSpeedTest, StopWithASpeedOffsetReplacesThePendingSpeed) {
    settings.qsettings.setValue(QZSettings::speed_offset, 1.0);
    device.setBeltSpeed(8.0);
    device.changeSpeed(5.0);
    device.changeSpeed(0.0);
    EXPECT_NEAR(device.pendingSpeed(), 0.0, 0.001);
}

TEST_F(WahooKickrRunPendingSpeedTest, StopWithAutoResistanceOffMakesNoRequest) {
    device.setAutoResistance(false);
    device.changeSpeed(0.0);
    EXPECT_NEAR(device.pendingSpeed(), -1.0, 0.001);
}

// The heart rate control counts its step from the belt speed, not from the pending stop
TEST_F(WahooKickrRunPendingSpeedTest, StepFromTheBeltSpeedKeepsThePendingStop) {
    device.setBeltSpeed(10.0);
    device.changeSpeed(0.0);
    device.changeSpeed(10.2);
    EXPECT_NEAR(device.pendingSpeed(), 0.0, 0.001);
    EXPECT_NEAR(device.lastRequestedSpeed().value(), 0.0, 0.001);
}

TEST_F(WahooKickrRunPendingSpeedTest, PendingStopOfAStandingBeltDoesNotBlockTheStart) {
    device.changeSpeed(0.0);
    device.changeSpeed(8.0);
    EXPECT_NEAR(device.pendingSpeed(), 8.0, 0.001);
}

TEST_F(WahooKickrRunPendingSpeedTest, MaxSpeedLimitsARequestOverAPendingOne) {
    settings.qsettings.setValue(QZSettings::treadmill_speed_max, 12.0);
    device.changeSpeed(10.0);
    device.changeSpeed(20.0);
    EXPECT_NEAR(device.pendingSpeed(), 12.0, 0.001);
}
