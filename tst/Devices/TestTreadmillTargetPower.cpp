#include <gtest/gtest.h>

#include "Tools/testsettings.h"
#include "devices/treadmill.h"
#include "qzsettings.h"

// A target power becomes a speed of the belt (treadmill::changePower()): the speed at which the running model needs these
// watts at the current incline
namespace {
class TargetPowerTreadmill : public treadmill {
  public:
    double speedFor(int watts, double inclination) {
        Inclination = inclination;
        requestSpeed = -1;
        changePower(watts);
        return requestSpeed;
    }
};

class TreadmillTargetPowerTest : public ::testing::Test {
  protected:
    TestSettings settings{QStringLiteral("QZTests"), QStringLiteral("TreadmillTargetPower")};
    TargetPowerTreadmill device;

    void SetUp() override {
        settings.activate();
        settings.qsettings.clear();
        setWeight(80);
    }
    void TearDown() override {
        settings.qsettings.clear();
        settings.deactivate();
    }
    void setWeight(double kg) { settings.qsettings.setValue(QZSettings::weight, kg); }
};
} // namespace

// 80 kg at 15% need 117 W for the incline alone, at any speed: the belt got 15 km/h
TEST_F(TreadmillTargetPowerTest, ATargetBelowTheWattsOfTheInclineIsTheSlowestSpeed) {
    EXPECT_DOUBLE_EQ(0.1, device.speedFor(80, 15));
    EXPECT_DOUBLE_EQ(0.1, device.speedFor(0, 15));
    EXPECT_DOUBLE_EQ(0.1, device.speedFor(50, 10));
}

TEST_F(TreadmillTargetPowerTest, TheSpeedGrowsWithTheTarget) {
    for (double kg : {60.0, 80.0, 120.0, 260.0}) {
        setWeight(kg);
        for (double inclination : {-3.0, 0.0, 5.0, 15.0}) {
            double before = 0;
            for (int watts = 0; watts <= 400; watts++) {
                const double speed = device.speedFor(watts, inclination);
                // the search takes the first speed within 3 W
                EXPECT_GE(speed, before - 0.1) << kg << " kg, " << inclination << "%, " << watts << " W";
                EXPECT_LE(speed, before + 1.6) << kg << " kg, " << inclination << "%, " << watts << " W";
                // whole steps of the belt: a speed it cannot show would be sent again and again
                EXPECT_NEAR(qRound(speed * 10), speed * 10, 1e-6) << kg << " kg, " << inclination << "%, " << watts << " W";
                before = speed;
            }
        }
    }
}

TEST_F(TreadmillTargetPowerTest, AnOrdinaryTargetIsNotChanged) {
    EXPECT_DOUBLE_EQ(9.4, device.speedFor(200, 0));
    EXPECT_DOUBLE_EQ(7.6, device.speedFor(200, 5));
    // more than the model gives at the highest speed: as before
    EXPECT_DOUBLE_EQ(15, device.speedFor(1000, 0));
}
