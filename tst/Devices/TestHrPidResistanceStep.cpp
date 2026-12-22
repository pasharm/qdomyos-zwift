#include <gtest/gtest.h>

#include "Tools/testsettings.h"
#include "devices/bike.h"
#include "devices/bkoolbike/bkoolbike.h"
#include "devices/rower.h"

// The heart rate PID (homeform::update()) moves the resistance by one level from the one the device reports. That
// level already includes the gears, and changeResistance() adds them again: with gears +8 and the bike on 17 a step
// of +1 asked for 26 instead of 18.

namespace {
template <class T> class ReportingDevice : public T {
  public:
    void setReportedResistance(resistance_t level) { this->Resistance = level; }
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

class HrPidResistanceStep : public ::testing::Test {
  protected:
    TestSettings settings{QStringLiteral("QZTests"), QStringLiteral("HrPidResistanceStep")};

    void SetUp() override {
        settings.activate();
        settings.qsettings.clear();
    }
};
} // namespace

TEST_F(HrPidResistanceStep, BikeMovesOneLevelWithGears) {
    ReportingDevice<bike> device;
    device.setGears(8);
    device.setReportedResistance(17);
    device.changeResistanceByStep(1);
    EXPECT_EQ(device.pendingResistance(), 18);

    device.setReportedResistance(17);
    device.changeResistanceByStep(-1);
    EXPECT_EQ(device.pendingResistance(), 16);
}

TEST_F(HrPidResistanceStep, BikeWithoutGearsIsUnchanged) {
    ReportingDevice<bike> device;
    for (int level = 1; level <= 32; level++) {
        device.setReportedResistance(level);
        device.changeResistanceByStep(1);
        EXPECT_EQ(device.pendingResistance(), level + 1);
        device.changeResistanceByStep(-1);
        EXPECT_EQ(device.pendingResistance(), level - 1);
    }
}

TEST_F(HrPidResistanceStep, BikeCountsTheGearsOffset) {
    settings.qsettings.setValue(QZSettings::gears_offset, 3.0);
    ReportingDevice<bike> device;
    device.setReportedResistance(10);
    device.changeResistanceByStep(1);
    EXPECT_EQ(device.pendingResistance(), 11);
}

TEST_F(HrPidResistanceStep, BikeWithNegativeGears) {
    ReportingDevice<bike> device;
    device.setGears(-3);
    device.setReportedResistance(5);
    device.changeResistanceByStep(1);
    EXPECT_EQ(device.pendingResistance(), 6);
    device.changeResistanceByStep(-1);
    EXPECT_EQ(device.pendingResistance(), 4);
}

TEST_F(HrPidResistanceStep, BikeThatDoesNotAddTheGears) {
    NoGearBike device;
    device.setGears(8);
    device.setReportedResistance(17);
    device.changeResistanceByStep(1);
    EXPECT_EQ(device.pendingResistance(), 18);
}

TEST_F(HrPidResistanceStep, BikeThatReportsTheLevelWithoutGears) {
    // BKOOL shows the requested level, before the gears: 17 stands for 25 on the bike
    ReportingBkool device;
    device.setGears(8);
    device.setReportedResistance(17);
    device.changeResistanceByStep(1);
    EXPECT_DOUBLE_EQ(device.lastRequestedResistance().value(), 26);
    device.changeResistanceByStep(-1);
    EXPECT_DOUBLE_EQ(device.lastRequestedResistance().value(), 24);
}

TEST_F(HrPidResistanceStep, DifficultyNextToZeroIsIgnored) {
    EXPECT_EQ(bluetoothdevice::resistanceRequestForStep(10, 1, 1e-16, 0), 11);
    EXPECT_EQ(bluetoothdevice::resistanceRequestForStep(10, -1, 0, 0), 9);
}

TEST_F(HrPidResistanceStep, StepDownNeverRaisesTheLevel) {
    // the knob of the bike is below the gears: the lowest request would be 8, above the level it is on
    ReportingDevice<bike> device;
    device.setGears(8);
    device.clearPending();
    device.setReportedResistance(5);
    device.changeResistanceByStep(-1);
    EXPECT_EQ(device.pendingResistance(), -1);

    // the lowest level the gears allow
    device.setReportedResistance(9);
    device.changeResistanceByStep(-1);
    EXPECT_EQ(device.pendingResistance(), 8);
    device.applyRequest();
    device.changeResistanceByStep(-1);
    EXPECT_EQ(device.pendingResistance(), -1);
}

TEST_F(HrPidResistanceStep, LevelAlwaysMovesWithDifficultyAndGears) {
    // changeResistance() drops the fraction, so rounding the request could leave the level where it was
    const double difficulties[] = {0.52, 0.97, 1.0, 1.03, 1.3};
    const double gears[] = {-2, 0, 1.5, 8};
    for (double difficult : difficulties) {
        for (double gear : gears) {
            ReportingDevice<bike> device;
            device.setDifficult(difficult);
            device.setGears(gear);
            for (int level = 12; level <= 40; level++) {
                device.setReportedResistance(level);
                device.changeResistanceByStep(1);
                EXPECT_GT(device.pendingResistance(), level) << difficult << " " << gear;
                EXPECT_LE(device.pendingResistance(), level + 2) << difficult << " " << gear;
                device.changeResistanceByStep(-1);
                EXPECT_LT(device.pendingResistance(), level) << difficult << " " << gear;
                EXPECT_GE(device.pendingResistance(), level - 2) << difficult << " " << gear;
            }
        }
    }
}

TEST_F(HrPidResistanceStep, RowerMovesOneLevelWithGears) {
    ReportingDevice<rower> device;
    device.setGears(4);
    device.setReportedResistance(10);
    device.changeResistanceByStep(1);
    EXPECT_EQ(device.pendingResistance(), 11);
    device.changeResistanceByStep(-1);
    EXPECT_EQ(device.pendingResistance(), 9);

    device.clearPending();
    device.setReportedResistance(3);
    device.changeResistanceByStep(-1);
    EXPECT_EQ(device.pendingResistance(), -1);
}
