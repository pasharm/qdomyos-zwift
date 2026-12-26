#include <gtest/gtest.h>

#include <QBluetoothUuid>
#include <QByteArray>
#include <string>

#include "Tools/testsettings.h"
#include "characteristics/characteristicnotifier2a53.h"
#include "characteristics/characteristicnotifier2ad2.h"
#include "devices/bike.h"
#include "devices/elliptical.h"
#include "devices/horizontreadmill/horizontreadmill.h"
#include "devices/proformtreadmill/proformtreadmill.h"
#include "devices/rower.h"
#include "devices/ypootreadmill/ypootreadmill.h"
#include "qzsettings.h"

// Regression tests for the cadence sources of the treadmill drivers that estimate the cadence from speed. An external
// cadence sensor calls treadmill::cadenceSensor() between the packets of the treadmill: the estimate (and, in
// horizontreadmill, the RSC cadence) must not replace its value while the sensor sends, and must come back when the
// sensor goes silent. A treadmill without an external sensor keeps getting the estimate on every packet.
//
// The watch cadence is read in treadmill::cadenceFromAppleWatch() under Q_OS_IOS / Q_OS_ANDROID only, so it is not
// covered here.

class TreadmillCadenceTestAccess {
  public:
    // A treadmill data packet at 6 km/h without cadence, as each driver gets it.
    static void feedSpeed(horizontreadmill &device) {
        device.processCharacteristic(QBluetoothUuid((quint16)0x2ACD), QByteArray::fromHex("00005802"));
    }
    static void feedSpeed(ypootreadmill &device) {
        // Instantaneous speed, inclination and ramp angle.
        device.processTelemetry(QByteArray::fromHex("0800580200000000"), 0);
    }
    static void feedSpeed(proformtreadmill &device) {
        if (device.genericMode) {
            // Verified telemetry frame of PETL59716.0 (issue 6104): target 6.00, actual 6.13 km/h, running.
            const std::string frame =
                "0431020258020000000030000000000000000231006502310000001d5c04002c0100000000b400000000000000000000ec";
            FitProProtocol::Bytes bytes;
            for (std::size_t i = 0; i + 1 < frame.size(); i += 2)
                bytes.push_back(static_cast<uint8_t>(std::stoul(frame.substr(i, 2), nullptr, 16)));
            device.genericExpectedOpcode = 2;
            device.genericMaxSpeed = 20;
            device.genericMinGrade = -3;
            device.genericMaxGrade = 15;
            device.genericHandleReply(proformtreadmill::GenericStep::Poll, bytes);
            return;
        }
        device.initDone = true;
        // Speed in bytes 10-11, inclination 0, watts 0.
        device.characteristicChanged(QLowEnergyCharacteristic(),
                                     QByteArray::fromHex("0012010402310000000058020000000000000000"));
    }
    static void feedRsc(horizontreadmill &device, uint8_t cadence) {
        device.processCharacteristic(QBluetoothUuid((quint16)0x2A53),
                                     QByteArray::fromHex("00aa01") + QByteArray(1, char(cadence)));
    }
    // Moves the last value of the external sensor back in time, instead of waiting for the 3 s window to expire.
    template <class Device> static void ageSensor(Device &device, qint64 ms) { device.lastCadenceSensorMs -= ms; }
};

namespace {
using Access = TreadmillCadenceTestAccess;

struct Horizon {
    using Device = horizontreadmill;
    static constexpr bool generic = false;
};
struct Ypoo {
    using Device = ypootreadmill;
    static constexpr bool generic = false;
};
struct Proform {
    using Device = proformtreadmill;
    static constexpr bool generic = false;
};
struct ProformGeneric {
    using Device = proformtreadmill;
    static constexpr bool generic = true;
};

template <class Driver> class TreadmillCadenceTest : public ::testing::Test {
  protected:
    TestSettings settings{QStringLiteral("QZTests"), QStringLiteral("TreadmillCadence")};
    void SetUp() override {
        settings.qsettings.clear();
        settings.activate();
        // read in the constructor of proformtreadmill
        settings.qsettings.setValue(QZSettings::proform_treadmill_generic, Driver::generic);
    }
};
using Drivers = ::testing::Types<Horizon, Ypoo, Proform, ProformGeneric>;
TYPED_TEST_SUITE(TreadmillCadenceTest, Drivers);

class HorizonRscCadenceTest : public TreadmillCadenceTest<Horizon> {
  protected:
    void selectSensor() { settings.qsettings.setValue(QZSettings::cadence_sensor_name, QStringLiteral("CADENCE 1")); }
};
} // namespace

TYPED_TEST(TreadmillCadenceTest, WithoutASensorTheCadenceIsEstimatedFromSpeed) {
    typename TypeParam::Device device(false, false);
    Access::feedSpeed(device);
    const double estimate = device.calculateCadenceFromSpeed(6.0);
    ASSERT_GT(estimate, 100);
    // the generic ProForm frame has 6.13 km/h
    EXPECT_NEAR(device.currentCadence().value(), estimate, estimate * 0.03);
}

TYPED_TEST(TreadmillCadenceTest, SensorCadenceIsNotReplacedByTheEstimate) {
    typename TypeParam::Device device(false, false);
    Access::feedSpeed(device);
    for (uint8_t cadence : {84, 85, 86}) {
        device.cadenceSensor(cadence);
        Access::feedSpeed(device);
        Access::feedSpeed(device);
        EXPECT_DOUBLE_EQ(device.currentCadence().value(), cadence);
    }
}

TYPED_TEST(TreadmillCadenceTest, SensorZeroIsNotReplacedByTheEstimate) {
    typename TypeParam::Device device(false, false);
    device.cadenceSensor(0);
    Access::feedSpeed(device);
    ASSERT_GT(device.currentSpeed().value(), 0);
    EXPECT_DOUBLE_EQ(device.currentCadence().value(), 0);
}

TYPED_TEST(TreadmillCadenceTest, EstimateComesBackWhenTheSensorGoesSilent) {
    typename TypeParam::Device device(false, false);
    device.cadenceSensor(85);
    Access::ageSensor(device, 2000);
    Access::feedSpeed(device);
    EXPECT_DOUBLE_EQ(device.currentCadence().value(), 85);
    Access::ageSensor(device, 1500);
    Access::feedSpeed(device);
    EXPECT_GT(device.currentCadence().value(), 100);
}

TEST_F(HorizonRscCadenceTest, SelectedSensorThatSendsWinsOverRsc) {
    selectSensor();
    horizontreadmill device(false, false);
    device.cadenceSensor(85);
    Access::feedRsc(device, 70);
    Access::feedSpeed(device);
    EXPECT_DOUBLE_EQ(device.currentCadence().value(), 85);
}

TEST_F(HorizonRscCadenceTest, RscIsUsedWhenTheSelectedSensorIsSilentOrNotThere) {
    selectSensor();
    horizontreadmill device(false, false);
    Access::feedRsc(device, 70);
    Access::feedSpeed(device);
    EXPECT_DOUBLE_EQ(device.currentCadence().value(), 70);

    device.cadenceSensor(85);
    Access::ageSensor(device, 3500);
    Access::feedRsc(device, 71);
    Access::feedSpeed(device);
    EXPECT_DOUBLE_EQ(device.currentCadence().value(), 71);
}

TEST_F(HorizonRscCadenceTest, EstimateDoesNotGetInBetweenTheSensorAndTheNextRsc) {
    selectSensor();
    horizontreadmill device(false, false);
    device.cadenceSensor(85);
    Access::feedRsc(device, 70);
    Access::ageSensor(device, 3500);
    Access::feedSpeed(device);
    EXPECT_DOUBLE_EQ(device.currentCadence().value(), 85);
    Access::feedRsc(device, 70);
    EXPECT_DOUBLE_EQ(device.currentCadence().value(), 70);
}

// The running power sensor (Stryd) calls cadenceSensor() too. Its cadence replaces the one of the treadmill only with
// "power_sensor_cadence_instead_treadmill", which parseCadence() checks.
TEST_F(HorizonRscCadenceTest, WithoutASelectedSensorRscIsUsedAsBefore) {
    horizontreadmill device(false, false);
    device.cadenceSensor(85);
    Access::feedRsc(device, 70);
    EXPECT_DOUBLE_EQ(device.currentCadence().value(), 70);
}

// --- Doubling Cadence for Run offered when the cadence does not match the speed (CadenceHint.qml) ---

TEST(TreadmillCadenceMismatch, HalfAndTwiceTheUsualCadence) {
    // a real walk at 6.1 km/h: RSC sent 60 for about 120 steps per minute
    EXPECT_EQ(treadmill::cadenceMismatch(6.1, 60), treadmill::HalfCadence);
    EXPECT_EQ(treadmill::cadenceMismatch(6.1, 120), treadmill::NoCadenceMismatch);
    EXPECT_EQ(treadmill::cadenceMismatch(6.1, 240), treadmill::DoubleCadence);
    // a slow walk and a run
    EXPECT_EQ(treadmill::cadenceMismatch(3.0, 45), treadmill::HalfCadence);
    EXPECT_EQ(treadmill::cadenceMismatch(3.0, 90), treadmill::NoCadenceMismatch);
    EXPECT_EQ(treadmill::cadenceMismatch(10.0, 85), treadmill::HalfCadence);
    EXPECT_EQ(treadmill::cadenceMismatch(10.0, 170), treadmill::NoCadenceMismatch);
    EXPECT_EQ(treadmill::cadenceMismatch(10.0, 340), treadmill::DoubleCadence);
    // 340 as it arrives from a running power sensor
    EXPECT_EQ(treadmill::cadenceMismatch(10.0, 255), treadmill::DoubleCadence);
    // jogging slowly with quick short steps, and a sprint
    EXPECT_EQ(treadmill::cadenceMismatch(4.0, 185), treadmill::NoCadenceMismatch);
    EXPECT_EQ(treadmill::cadenceMismatch(20.0, 230), treadmill::NoCadenceMismatch);
    // standing, stepping on the belt, no cadence
    EXPECT_EQ(treadmill::cadenceMismatch(0, 60), treadmill::NoCadenceMismatch);
    EXPECT_EQ(treadmill::cadenceMismatch(2.9, 20), treadmill::NoCadenceMismatch);
    EXPECT_EQ(treadmill::cadenceMismatch(6.1, 0), treadmill::NoCadenceMismatch);
}

TEST_F(HorizonRscCadenceTest, HalfTheCadenceIsReportedAfterThirtySeconds) {
    horizontreadmill device(false, false);
    Access::feedSpeed(device);
    Access::feedRsc(device, 58);
    EXPECT_TRUE(device.cadenceFromRsc());
    EXPECT_FALSE(device.cadenceDoubled());
    for (int second = 1; second < 30; ++second)
        EXPECT_EQ(device.checkCadenceAgainstSpeed(), treadmill::NoCadenceMismatch) << second;
    EXPECT_EQ(device.checkCadenceAgainstSpeed(), treadmill::HalfCadence);
    // a matching cadence in between starts the count again
    Access::feedRsc(device, 116);
    EXPECT_EQ(device.checkCadenceAgainstSpeed(), treadmill::NoCadenceMismatch);
    Access::feedRsc(device, 58);
    EXPECT_EQ(device.checkCadenceAgainstSpeed(), treadmill::NoCadenceMismatch);
}

TEST_F(HorizonRscCadenceTest, DoublingFixesTheCadenceAndIsNotOfferedAgain) {
    settings.qsettings.setValue(QZSettings::powr_sensor_running_cadence_double, true);
    horizontreadmill device(false, false);
    Access::feedSpeed(device);
    Access::feedRsc(device, 58);
    EXPECT_DOUBLE_EQ(device.currentCadence().value(), 116);
    EXPECT_TRUE(device.cadenceDoubled());
    for (int second = 0; second < 40; ++second)
        EXPECT_EQ(device.checkCadenceAgainstSpeed(), treadmill::NoCadenceMismatch);
    // the sensor counts both legs already: turning it off is offered
    Access::feedRsc(device, 116);
    for (int second = 1; second < 30; ++second)
        EXPECT_EQ(device.checkCadenceAgainstSpeed(), treadmill::NoCadenceMismatch);
    EXPECT_EQ(device.checkCadenceAgainstSpeed(), treadmill::DoubleCadence);
}

TEST_F(HorizonRscCadenceTest, OtherSourcesAreNotOfferedTheRscSetting) {
    horizontreadmill device(false, false);
    Access::feedSpeed(device);
    device.cadenceSensor(58); // a cadence sensor, not RSC: the setting does not change it
    EXPECT_FALSE(device.cadenceFromRsc());
    for (int second = 0; second < 40; ++second)
        EXPECT_EQ(device.checkCadenceAgainstSpeed(), treadmill::NoCadenceMismatch);
}

// A running power sensor is a device of its own: its cadence comes by the signal, as bluetooth.cpp connects it
TEST_F(HorizonRscCadenceTest, RscOfARunningPowerSensorIsOfferedTheSetting) {
    horizontreadmill sensor(false, false);
    Access::feedRsc(sensor, 58);
    ASSERT_TRUE(sensor.cadenceFromRsc());
    horizontreadmill device(false, false);
    Access::feedSpeed(device);
    QObject::connect(&sensor, &bluetoothdevice::cadenceChanged, &device, &bluetoothdevice::cadenceSensor);
    emit sensor.cadenceChanged(58);
    EXPECT_DOUBLE_EQ(device.currentCadence().value(), 58);
    EXPECT_TRUE(device.cadenceFromRsc());
    for (int second = 1; second < 30; ++second)
        EXPECT_EQ(device.checkCadenceAgainstSpeed(), treadmill::NoCadenceMismatch) << second;
    EXPECT_EQ(device.checkCadenceAgainstSpeed(), treadmill::HalfCadence);
}

// 0x2A53 to a Garmin watch, which doubles the cadence it gets
TEST_F(HorizonRscCadenceTest, GarminWatchGetsADoubledCadenceOnce) {
    settings.qsettings.setValue(QZSettings::powr_sensor_running_cadence_double, true);
    horizontreadmill device(false, false);
    // 6.1 km/h: below 120 the cadence is taken for the one of one leg
    device.speedSensor(6.1);
    Access::feedRsc(device, 58);
    device.speedSensor(6.1);
    ASSERT_DOUBLE_EQ(device.currentCadence().value(), 116);
    CharacteristicNotifier2A53 notifier(&device, nullptr, true);
    QByteArray value;
    notifier.notify(value);
    EXPECT_EQ(uint8_t(value.at(3)), 58);

    // without the setting the cadence of one leg goes on as before
    settings.qsettings.setValue(QZSettings::powr_sensor_running_cadence_double, false);
    Access::feedRsc(device, 58);
    device.speedSensor(6.1);
    value.clear();
    notifier.notify(value);
    EXPECT_EQ(uint8_t(value.at(3)), 58);
}

// an elliptical does not take the cadence of an external sensor
class ellipticalWithCadence : public elliptical {
  public:
    void cadenceSensor(uint8_t cadence) override { Cadence.setValue(cadence); }
};

template <class Device> void expectCadenceOfIndoorBikeData(int cadence, int expected) {
    Device device;
    device.cadenceSensor(cadence);
    ASSERT_DOUBLE_EQ(device.currentCadence().value(), cadence);
    CharacteristicNotifier2AD2 notifier(&device);
    QByteArray value;
    notifier.notify(value);
    EXPECT_EQ(uint8_t(value.at(4)) | (uint8_t(value.at(5)) << 8), expected);
}

// Indoor Bike Data (0x2AD2) has the cadence in half revolutions: Doubling Cadence for Run changes it for a run only
TEST_F(HorizonRscCadenceTest, DoublingForARunLeavesTheCadenceOfOtherMachines) {
    for (bool doubling : {false, true}) {
        SCOPED_TRACE(doubling);
        settings.qsettings.setValue(QZSettings::powr_sensor_running_cadence_double, doubling);
        expectCadenceOfIndoorBikeData<bike>(90, 180);
        expectCadenceOfIndoorBikeData<ellipticalWithCadence>(60, 120);
        expectCadenceOfIndoorBikeData<rower>(25, 50);
    }
}
