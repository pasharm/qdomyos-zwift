#include "gtest/gtest.h"

#include "Tools/testsettings.h"
#include "bluetooth.h"
#include "devices/treadmill.h"
#include "discoveryoptions.h"
#include "qzsettings.h"
#include "trainprogram.h"

// The cadence of a training program step on a treadmill is a target to look at: the treadmill keeps it for the
// T.Cadence tile, and gets the same speed, inclination and power commands as without it.
class TreadmillTargetCadenceTests : public testing::Test {
  protected:
    TestSettings testSettings{"Roberto Viola", "QDomyos-Zwift Testing"};
    bluetooth *bt = nullptr;
    treadmill *device = nullptr;
    int commands = 0;

    void SetUp() override {
        testSettings.qsettings.clear();
        testSettings.activate();
        testSettings.qsettings.setValue(QZSettings::virtual_device_enabled, false);
        testSettings.qsettings.setValue(QZSettings::virtual_device_bluetooth, false);
        testSettings.qsettings.setValue(QZSettings::dircon_yes, false);
        testSettings.qsettings.setValue(QZSettings::fakedevice_treadmill, true);

        discoveryoptions options;
        options.startDiscovery = false;
        options.logs = false;
        bt = new bluetooth(options);
        // the fake treadmill is made while the list of the found devices is read: as in FakeDeviceTests
        for (int i = 1; i <= 6; ++i) {
            bt->homeformLoaded = i > 4;
            bt->deviceDiscovered(
                QBluetoothDeviceInfo(QBluetoothAddress(quint64(i)), QStringLiteral("QZ nearby %1").arg(i), 0));
        }
        bt->deviceDiscovered(QBluetoothDeviceInfo());
        ASSERT_NE(bt->device(), nullptr);
        ASSERT_EQ(bt->device()->deviceType(), TREADMILL);
        device = static_cast<treadmill *>(bt->device());
    }

    void TearDown() override {
        if (bt)
            bt->restart();
        delete bt;
        testSettings.qsettings.clear();
    }

    // the connections of homeform::trainProgramSignals() for a treadmill, and a count of the commands
    void connectProgram(trainprogram &program) {
        QObject::connect(&program, &trainprogram::changeSpeed, device, &treadmill::changeSpeed);
        QObject::connect(&program, &trainprogram::changeInclination, device, &treadmill::changeInclination);
        QObject::connect(&program, &trainprogram::changePower, device, &treadmill::changePower);
        QObject::connect(&program, &trainprogram::changeCadence, device, &treadmill::changeCadence);
        QObject::connect(&program, &trainprogram::changeSpeed, device, [this]() { ++commands; });
        QObject::connect(&program, &trainprogram::changeInclination, device, [this]() { ++commands; });
        QObject::connect(&program, &trainprogram::changePower, device, [this]() { ++commands; });
        QObject::connect(&program, &trainprogram::changeSpeedAndInclination, device, [this]() { ++commands; });
        QObject::connect(&program, &trainprogram::changeResistance, device, [this]() { ++commands; });
    }

    static trainrow step(double speed, double inclination, int cadence) {
        trainrow row;
        row.duration = QTime(0, 1, 0);
        row.speed = speed;
        row.forcespeed = speed > 0;
        row.inclination = inclination;
        row.cadence = cadence;
        return row;
    }

    double target() { return device->lastRequestedCadence().value(); }
};

TEST_F(TreadmillTargetCadenceTests, StepWithCadenceSetsTheTarget) {
    trainprogram program({step(8, 1, 160)}, bt);
    connectProgram(program);
    EXPECT_DOUBLE_EQ(target(), 0);

    program.applyCurrentStepSettings();

    EXPECT_DOUBLE_EQ(target(), 160);
    EXPECT_DOUBLE_EQ(device->lastRequestedSpeed().value(), 8);
    EXPECT_DOUBLE_EQ(device->lastRequestedInclination().value(), 1);
}

TEST_F(TreadmillTargetCadenceTests, StepWithoutCadenceTakesTheTargetAway) {
    trainprogram program({step(8, 1, 160)}, bt);
    connectProgram(program);
    program.applyCurrentStepSettings();

    program.rows[0].cadence = -1;
    program.applyCurrentStepSettings();

    EXPECT_DOUBLE_EQ(target(), 0);
    EXPECT_DOUBLE_EQ(device->lastRequestedSpeed().value(), 8);
    EXPECT_DOUBLE_EQ(device->lastRequestedInclination().value(), 1);
}

TEST_F(TreadmillTargetCadenceTests, CadenceAddsNoCommand) {
    trainprogram without({step(8, 1, -1)}, bt);
    connectProgram(without);
    without.applyCurrentStepSettings();
    const int expected = commands;
    EXPECT_EQ(expected, 2); // speed and inclination

    commands = 0;
    trainprogram with({step(8, 1, 160)}, bt);
    connectProgram(with);
    with.applyCurrentStepSettings();
    EXPECT_EQ(commands, expected);
}

TEST_F(TreadmillTargetCadenceTests, StepOfCadenceOnlyLeavesTheMachineAlone) {
    trainprogram program({step(8, 1, -1)}, bt);
    connectProgram(program);
    program.applyCurrentStepSettings();
    commands = 0;

    program.rows[0] = step(-1, -200, 170);
    program.applyCurrentStepSettings();

    EXPECT_EQ(commands, 0);
    EXPECT_DOUBLE_EQ(target(), 170);
    EXPECT_DOUBLE_EQ(device->lastRequestedSpeed().value(), 8);
    EXPECT_DOUBLE_EQ(device->lastRequestedInclination().value(), 1);
}

TEST_F(TreadmillTargetCadenceTests, StopTakesTheTargetAwayPauseAndLapKeepIt) {
    trainprogram program({step(8, 1, 160)}, bt);
    connectProgram(program);
    program.applyCurrentStepSettings();

    device->setPaused(true);
    device->setPaused(false);
    device->setLap();
    EXPECT_DOUBLE_EQ(target(), 160);

    program.clearRows(); // homeform::Stop()
    EXPECT_DOUBLE_EQ(target(), 0);
}
