#include <gtest/gtest.h>

#include <QBluetoothUuid>
#include <QByteArray>

#include "Tools/testsettings.h"
#include "devices/horizontreadmill/horizontreadmill.h"
#include "devices/proformtreadmill/proformtreadmill.h"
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
};
struct Ypoo {
    using Device = ypootreadmill;
};
struct Proform {
    using Device = proformtreadmill;
};

template <class Driver> class TreadmillCadenceTest : public ::testing::Test {
  protected:
    TestSettings settings{QStringLiteral("QZTests"), QStringLiteral("TreadmillCadence")};
    void SetUp() override {
        settings.qsettings.clear();
        settings.activate();
    }
};
using Drivers = ::testing::Types<Horizon, Ypoo, Proform>;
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
