#include <gtest/gtest.h>

#include "devices/bluetooth.h"

// The heart rate sensor bar offers a device advertising Heart Rate (0x180D), but not a fitness machine that
// advertises it next to its own service: QZ's virtual devices and most machines do. And it offers one only when
// the user asked with a tap or turned the background search on.

namespace {
const QBluetoothUuid heartRate(QBluetoothUuid::HeartRate);
const QBluetoothUuid ftms(quint16(0x1826));
const QBluetoothUuid runningSpeedAndCadence(QBluetoothUuid::RunningSpeedAndCadence);
} // namespace

TEST(HeartRateSensorOffer, HeartRateOnlyIsASensor) {
    EXPECT_FALSE(bluetooth::advertisesFitnessMachine({heartRate}));
    EXPECT_FALSE(bluetooth::advertisesFitnessMachine({}));
}

TEST(HeartRateSensorOffer, RunningSpeedAndCadenceIsStillASensor) {
    EXPECT_FALSE(bluetooth::advertisesFitnessMachine({heartRate, runningSpeedAndCadence}));
}

TEST(HeartRateSensorOffer, FitnessMachineServicesAreNotSensors) {
    // QZ's virtual bike, treadmill and rower with FTMS
    EXPECT_TRUE(bluetooth::advertisesFitnessMachine({ftms, heartRate}));
    // the virtual bike in power or cadence mode, and the Tacx mode
    EXPECT_TRUE(bluetooth::advertisesFitnessMachine({QBluetoothUuid(QBluetoothUuid::CyclingPower), heartRate}));
    EXPECT_TRUE(
        bluetooth::advertisesFitnessMachine({QBluetoothUuid(QBluetoothUuid::CyclingSpeedAndCadence), heartRate}));
    // the virtual rower in PM5 mode
    EXPECT_TRUE(bluetooth::advertisesFitnessMachine(
        {QBluetoothUuid(QStringLiteral("CE060000-43E5-11E4-916C-0800200C9A66")), heartRate}));
    // the virtual Echelon bike, treadmill and rower
    EXPECT_TRUE(bluetooth::advertisesFitnessMachine(
        {QBluetoothUuid(QStringLiteral("0bf669f0-45f2-11e7-9598-0800200c9a66")), heartRate}));
}

// heartRateSensorOffered(onTap, backgroundSearch, sensorChosen, heartRateComes, dismissed)

TEST(HeartRateSensorOffer, TapOffersWithTheBackgroundSearchOff) {
    // the background search is off by default: a tap on the heart rate tile or the Bluetooth icon still offers
    EXPECT_TRUE(bluetooth::heartRateSensorOffered(true, false, false, false, false));
    EXPECT_TRUE(bluetooth::heartRateSensorOffered(true, true, false, false, false));
}

TEST(HeartRateSensorOffer, BackgroundSearchOffersOnlyWhenOn) {
    EXPECT_FALSE(bluetooth::heartRateSensorOffered(false, false, false, false, false));
    EXPECT_TRUE(bluetooth::heartRateSensorOffered(false, true, false, false, false));
}

TEST(HeartRateSensorOffer, NothingToOffer) {
    for (bool onTap : {false, true}) {
        // a sensor chosen: Connect on the bar would replace that choice
        EXPECT_FALSE(bluetooth::heartRateSensorOffered(onTap, true, true, false, false));
        // the heart rate comes from elsewhere (the machine, a watch app)
        EXPECT_FALSE(bluetooth::heartRateSensorOffered(onTap, true, false, true, false));
        // hidden with Not now (a tap clears that list before its search)
        EXPECT_FALSE(bluetooth::heartRateSensorOffered(onTap, true, false, false, true));
    }
}

TEST(HeartRateSensorOffer, UuidCaseAndOrderDoNotMatter) {
    EXPECT_TRUE(bluetooth::advertisesFitnessMachine(
        {heartRate, runningSpeedAndCadence, QBluetoothUuid(QStringLiteral("{ce060000-43e5-11e4-916c-0800200c9a66}"))}));
}

// chooseHeartRateBelt(devices, heartRateBeltName, lastAddress): two Forerunner watches nearby, both broadcasting
// heart rate as "Forerunner"; the user's own was connected last

namespace {
const QBluetoothDeviceInfo otherWatch(QBluetoothAddress(QStringLiteral("0C:7E:24:33:A7:F0")),
                                      QStringLiteral("Forerunner"), 0);
const QBluetoothDeviceInfo ownWatch(QBluetoothAddress(QStringLiteral("38:F9:F5:11:23:1D")),
                                    QStringLiteral("Forerunner"), 0);
const QBluetoothDeviceInfo strap(QBluetoothAddress(QStringLiteral("C0:11:22:33:44:55")), QStringLiteral("Polar H10"),
                                 0);
} // namespace

TEST(HeartRateSensorChoice, TheOneConnectedLastOfTwoWithTheSameName) {
    // found first or second, the own watch is taken
    EXPECT_EQ(bluetooth::chooseHeartRateBelt({otherWatch, ownWatch}, QStringLiteral("Forerunner"),
                                             QStringLiteral("38:F9:F5:11:23:1D")),
              1);
    EXPECT_EQ(bluetooth::chooseHeartRateBelt({ownWatch, otherWatch}, QStringLiteral("Forerunner"),
                                             QStringLiteral("38:F9:F5:11:23:1D")),
              0);
}

TEST(HeartRateSensorChoice, AnotherOneWhenTheOneConnectedLastIsNotSeen) {
    EXPECT_EQ(bluetooth::chooseHeartRateBelt({strap, otherWatch}, QStringLiteral("Forerunner"),
                                             QStringLiteral("38:F9:F5:11:23:1D")),
              1);
}

TEST(HeartRateSensorChoice, TheFirstByNameWithNoneConnectedYet) {
    EXPECT_EQ(bluetooth::chooseHeartRateBelt({strap, otherWatch, ownWatch}, QStringLiteral("Forerunner"), QString()), 1);
    // the saved name may be the start of the full name
    EXPECT_EQ(bluetooth::chooseHeartRateBelt({strap, otherWatch}, QStringLiteral("Polar"), QString()), 0);
}

TEST(HeartRateSensorChoice, NoneOfThatName) {
    EXPECT_EQ(bluetooth::chooseHeartRateBelt({strap}, QStringLiteral("Forerunner"), QStringLiteral("38:F9:F5:11:23:1D")),
              -1);
    EXPECT_EQ(bluetooth::chooseHeartRateBelt({}, QStringLiteral("Forerunner"), QString()), -1);
    // the address of a sensor with another name does not count
    EXPECT_EQ(bluetooth::chooseHeartRateBelt({strap}, QStringLiteral("Forerunner"), QStringLiteral("C0:11:22:33:44:55")),
              -1);
}

TEST(HeartRateSensorChoice, ADeviceUuidOnApplePlatforms) {
    const QBluetoothDeviceInfo own(QBluetoothUuid(QStringLiteral("{8a1f0c2e-1111-4a5b-9c3d-38f9f511231d}")),
                                   QStringLiteral("Forerunner"), 0);
    const QBluetoothDeviceInfo other(QBluetoothUuid(QStringLiteral("{0c7e2433-2222-4a5b-9c3d-0c7e2433a7f0}")),
                                     QStringLiteral("Forerunner"), 0);
    EXPECT_EQ(bluetooth::chooseHeartRateBelt({other, own}, QStringLiteral("Forerunner"), own.deviceUuid().toString()),
              1);
}
