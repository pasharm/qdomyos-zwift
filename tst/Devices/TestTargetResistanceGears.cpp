#include <gtest/gtest.h>

#include "Tools/testsettings.h"
#include "devices/bike.h"
#include "devices/bkoolbike/bkoolbike.h"
#include "devices/elliptical.h"
#include "devices/rower.h"
#include "devices/stagesbike/stagesbike.h"

// Target Resistance +/- (homeform::Plus/Minus) changes the difficulty by 0.03 and asks for the resistance again. It
// used to pass back the level the device reports, which already includes the gears and the old difficulty: with gears
// +8 and the bike on 17, "+" asked for 17 * 1.03 + 8 = 25.

namespace {
template <class T> class ReportingDevice : public T {
  public:
    void setReportedResistance(resistance_t level) { this->Resistance = level; }
    void setReportedLevel(double level) { this->Resistance = level; }
    resistance_t pendingResistance() const { return this->requestResistance; }
    void clearPending() { this->requestResistance = -1; }
    // the device applies the request and reports it back
    void applyRequest() {
        this->Resistance = this->requestResistance;
        this->requestResistance = -1;
    }
};

class NoGearBike : public ReportingDevice<bike> {
  public:
    bool applyGearModifier() const override { return false; }
};

class ReportingBkool : public bkoolbike {
  public:
    ReportingBkool() : bkoolbike(false, false) {}
    void setReportedResistance(resistance_t level) { Resistance = level; }
};

} // namespace

// stagesbike::update() writes to an Elite trainer when its service is there; the tests only need to know that it is
class TargetResistanceGearsTestAccess {
  public:
    static void setElite(stagesbike &bike, bool on) {
        static char service;
        bike.eliteService = on ? reinterpret_cast<QLowEnergyService *>(&service) : nullptr;
    }
};

namespace {
class ReportingStagesBike : public stagesbike {
  public:
    ReportingStagesBike() : stagesbike(false, false, false) {}
    void setReportedResistance(resistance_t level) { Resistance = level; }
    // what stagesbike::update() writes to an Elite trainer
    double writtenLevel() { return lastRawRequestedResistanceValue + gearsModifier(); }
    // what SmartSpin2k gets with resistanceChanged()
    resistance_t pendingResistance() const { return requestResistance; }
};

class NoGearElliptical : public ReportingDevice<elliptical> {
  public:
    bool currentResistanceIncludesGears() const override { return false; }
};

// what the tile does
void press(bluetoothdevice &device, double step) {
    const resistance_t request = device.currentResistanceRequest(step > 0);
    device.setDifficult(device.difficult() + step);
    device.changeResistance(request);
}

class TargetResistanceGears : public ::testing::Test {
  protected:
    TestSettings settings{QStringLiteral("QZTests"), QStringLiteral("TargetResistanceGears")};

    void SetUp() override {
        settings.activate();
        settings.qsettings.clear();
    }
};
} // namespace

TEST_F(TargetResistanceGears, BikeKeepsTheGearsOnce) {
    ReportingDevice<bike> device;
    device.setGears(8);
    device.changeResistance(9);
    device.applyRequest();
    ASSERT_EQ(device.currentResistance().value(), 17);

    press(device, 0.03);
    EXPECT_EQ(device.pendingResistance(), 17); // 9 * 1.03 + 8
    EXPECT_NEAR(device.lastRequestedResistance().value(), 17.27, 0.001);
}

TEST_F(TargetResistanceGears, FirstPressWithoutARequestStartsFromTheLevel) {
    ReportingDevice<bike> device;
    device.setGears(8);
    device.setReportedResistance(17);
    press(device, 0.03);
    EXPECT_EQ(device.pendingResistance(), 17);

    ReportingDevice<bike> negative;
    negative.setGears(-3);
    negative.setReportedResistance(5);
    press(negative, 0.03);
    EXPECT_EQ(negative.pendingResistance(), 5); // 8 * 1.03 - 3
}

TEST_F(TargetResistanceGears, PressMovesTheLevelItsOwnWay) {
    for (double difficult : {0.52, 0.76, 0.97, 1.0, 1.03, 1.3, 1.9}) {
        for (double gears : {-8.0, -3.0, 1.5, 8.0}) {
            for (int level = 8; level <= 40; level++) {
                ReportingDevice<bike> device;
                device.setDifficult(difficult);
                device.setGears(gears);
                device.setReportedResistance(level);
                press(device, 0.03);
                EXPECT_GE(device.pendingResistance(), level) << difficult << " " << gears;
                EXPECT_LE(device.pendingResistance(), level + 4) << difficult << " " << gears;

                device.setDifficult(difficult);
                press(device, -0.03);
                EXPECT_LE(device.pendingResistance(), level) << difficult << " " << gears;
                EXPECT_GE(device.pendingResistance(), level - 5) << difficult << " " << gears;
            }
        }
    }
}

TEST_F(TargetResistanceGears, AnsweredPressesFollowThePercentageOfTheRequest) {
    for (double gears : {-3.0, 8.0}) {
        ReportingDevice<bike> device;
        device.setGears(gears);
        device.changeResistance(20);
        device.applyRequest();
        for (int i = 0; i < 30; i++) {
            press(device, i < 10 ? 0.03 : -0.03);
            EXPECT_EQ(device.pendingResistance(), resistance_t(20 * device.difficult() + gears)) << gears;
            device.applyRequest();
        }
    }
}

TEST_F(TargetResistanceGears, NothingChangesWithoutGears) {
    for (double difficult : {0.76, 1.0, 1.24}) {
        for (double step : {-0.03, 0.03}) {
            ReportingDevice<bike> device;
            device.setDifficult(difficult);
            device.setReportedResistance(20);
            press(device, step);
            EXPECT_EQ(device.pendingResistance(), resistance_t(20 * (difficult + step))) << difficult;
        }
    }
}

TEST_F(TargetResistanceGears, QuickPressesAddUpWithoutGears) {
    // an estimated level is never still
    ReportingDevice<bike> device;
    for (int i = 0; i < 8; i++) {
        device.setReportedLevel(20.1 + i % 7 * 0.1);
        press(device, 0.03);
        device.clearPending();
    }
    press(device, 0.03);
    EXPECT_EQ(device.pendingResistance(), 25); // 20 * 1.27
}

TEST_F(TargetResistanceGears, PressOnTheWayToTheLevelStartsFromTheLevel) {
    ReportingDevice<bike> device;
    device.setReportedResistance(10);
    device.changeResistance(20);
    device.clearPending();
    device.setReportedResistance(14);
    press(device, -0.03);
    EXPECT_EQ(device.pendingResistance(), 13);
}

TEST_F(TargetResistanceGears, KnobTurnedBackBelowTheRequest) {
    // between the level at the moment of the request and the requested one, or right on the former
    for (double gears : {0.0, 8.0}) {
        for (int knob : {16, 10}) {
            for (double step : {-0.03, 0.03}) {
                ReportingDevice<bike> device;
                device.setGears(gears);
                device.setReportedResistance(10 + gears);
                device.changeResistance(20);
                device.applyRequest();
                device.setReportedResistance(knob + gears);
                press(device, step);
                EXPECT_EQ(device.pendingResistance(), knob + gears - (step < 0 ? 1 : 0)) << gears << knob;
            }
        }
    }
}

TEST_F(TargetResistanceGears, KnobTurnedBackToTheLevelOfThePresses) {
    ReportingDevice<bike> device;
    device.setGears(-8);
    device.setReportedResistance(17);
    for (int i = 0; i < 6; i++) {
        press(device, 0.03);
    }
    device.applyRequest();
    device.setReportedResistance(17);
    press(device, -0.03);
    EXPECT_LE(device.pendingResistance(), 17);
}

TEST_F(TargetResistanceGears, StoppedBikeStartsFromZero) {
    ReportingDevice<bike> device;
    device.changeResistance(20);
    device.applyRequest();
    device.setReportedResistance(0);
    press(device, -0.03);
    EXPECT_EQ(device.pendingResistance(), 0);
}

TEST_F(TargetResistanceGears, RequestIgnoredWithAutoResistanceOff) {
    ReportingDevice<bike> device;
    device.setReportedResistance(5);
    device.setAutoResistance(false);
    device.changeResistance(30);
    EXPECT_EQ(device.pendingResistance(), -1);

    // the tile turns Auto Resistance on for its press only
    device.setAutoResistance(true);
    press(device, -0.03);
    EXPECT_EQ(device.pendingResistance(), 4);
}

TEST_F(TargetResistanceGears, RequestOfAnAppBetweenThePresses) {
    ReportingDevice<bike> device;
    device.setReportedResistance(5);
    press(device, 0.03);
    device.clearPending();
    device.setAutoResistance(false);
    device.changeResistance(30);
    device.setAutoResistance(true);
    press(device, -0.03);
    EXPECT_EQ(device.pendingResistance(), 5);
}

TEST_F(TargetResistanceGears, LevelSetWithTheKnobIsNotLost) {
    ReportingDevice<bike> device;
    device.setReportedResistance(10);
    device.changeResistance(10);
    device.applyRequest();
    device.setReportedResistance(20);
    press(device, 0.03);
    EXPECT_EQ(device.pendingResistance(), 20);
    device.applyRequest();

    // the second press counts from the level of the knob too
    press(device, 0.03);
    EXPECT_EQ(device.pendingResistance(), 21);
}

TEST_F(TargetResistanceGears, BikeThatDoesNotAddTheGears) {
    NoGearBike device;
    device.setGears(8);
    device.setReportedResistance(17);
    press(device, 0.03);
    EXPECT_EQ(device.pendingResistance(), 17);
}

TEST_F(TargetResistanceGears, StagesBikeWithAnEliteTrainer) {
    // the driver writes the request without the difficulty
    for (double difficult : {0.76, 1.0, 1.24}) {
        ReportingStagesBike device;
        TargetResistanceGearsTestAccess::setElite(device, true);
        device.setGears(8);
        for (double step : {-0.03, 0.03}) {
            device.setDifficult(difficult);
            device.setReportedResistance(30);
            press(device, step);
            EXPECT_DOUBLE_EQ(device.writtenLevel(), 30) << difficult;
            device.changeResistanceByStep(step > 0 ? 1 : -1);
            EXPECT_DOUBLE_EQ(device.writtenLevel(), step > 0 ? 31 : 29) << difficult;
        }
        TargetResistanceGearsTestAccess::setElite(device, false);
    }
}

TEST_F(TargetResistanceGears, StagesBikeWithSmartSpin2k) {
    // it gets the level with the difficulty and the gears, as from any other bike
    for (double difficult : {0.76, 1.0, 1.24}) {
        ReportingStagesBike device;
        device.setGears(8);
        device.setDifficult(difficult);
        device.setReportedResistance(30);
        device.changeResistanceByStep(1);
        EXPECT_GE(device.pendingResistance(), 31) << difficult;
        EXPECT_LE(device.pendingResistance(), 32) << difficult;
        press(device, 0.03);
        EXPECT_GE(device.pendingResistance(), 30) << difficult;
        device.setDifficult(difficult);
        press(device, -0.03);
        EXPECT_LE(device.pendingResistance(), 30) << difficult;
    }
}

TEST_F(TargetResistanceGears, BikeThatReportsTheLevelWithoutGears) {
    ReportingBkool device;
    device.setGears(8);
    device.setReportedResistance(20);
    press(device, 0.06);
    EXPECT_NEAR(device.lastRequestedResistance().value(), 20 * 1.06 + 8, 0.001);
}

TEST_F(TargetResistanceGears, EllipticalKeepsTheLevel) {
    // the elliptical doesn't apply the difficulty: both buttons used to add the gears once more
    ReportingDevice<elliptical> device;
    device.setGears(8);
    device.changeResistance(9);
    device.applyRequest();
    press(device, 0.03);
    EXPECT_EQ(device.pendingResistance(), 17);
    device.applyRequest();
    press(device, -0.03);
    EXPECT_EQ(device.pendingResistance(), 17);
}

TEST_F(TargetResistanceGears, EllipticalTurnedDownOnTheConsole) {
    for (double gears : {0.0, 3.0}) {
        for (double step : {-0.03, 0.03}) {
            ReportingDevice<elliptical> device;
            device.setGears(gears);
            device.setReportedResistance(5);
            device.changeResistance(20);
            device.applyRequest();
            device.setReportedResistance(8);
            press(device, step);
            EXPECT_EQ(device.pendingResistance(), 8);
        }
    }
}

TEST_F(TargetResistanceGears, EllipticalMovesOneLevel) {
    ReportingDevice<elliptical> device;
    device.setGears(8);
    device.setReportedResistance(17);
    device.changeResistanceByStep(1);
    EXPECT_EQ(device.pendingResistance(), 18);
    device.changeResistanceByStep(-1);
    EXPECT_EQ(device.pendingResistance(), 16);

    // the lowest level the gears allow
    device.clearPending();
    device.setReportedResistance(8);
    device.changeResistanceByStep(-1);
    EXPECT_EQ(device.pendingResistance(), -1);

    NoGearElliptical raw;
    raw.setReportedResistance(17);
    raw.changeResistanceByStep(1);
    EXPECT_EQ(raw.pendingResistance(), 18);
    EXPECT_EQ(raw.currentResistanceRequest(true), 17);
}

TEST_F(TargetResistanceGears, RowerWithoutARequestStartsFromTheLevel) {
    for (double step : {-0.03, 0.03}) {
        ReportingDevice<rower> device;
        device.setGears(8);
        device.setReportedResistance(17);
        press(device, step);
        EXPECT_EQ(device.pendingResistance(), step < 0 ? 16 : 17); // 9 * 0.97 + 8, 9 * 1.03 + 8
    }
}

TEST_F(TargetResistanceGears, RowerStillPassesTheLevel) {
    // rower::changeResistance() puts the last request back when the difficulty changes
    ReportingDevice<rower> device;
    device.setGears(4);
    device.changeResistance(10);
    device.applyRequest();
    EXPECT_EQ(device.currentResistanceRequest(true), 14);
    press(device, 0.06);
    EXPECT_EQ(device.pendingResistance(), 14); // 10 * 1.06 + 4
}
