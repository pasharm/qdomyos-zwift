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
const QBluetoothDeviceInfo otherWatch(QBluetoothAddress(QStringLiteral("C0:FF:EE:00:12:02")),
                                      QStringLiteral("Forerunner"), 0);
const QBluetoothDeviceInfo ownWatch(QBluetoothAddress(QStringLiteral("C0:FF:EE:00:12:01")),
                                    QStringLiteral("Forerunner"), 0);
const QBluetoothDeviceInfo strap(QBluetoothAddress(QStringLiteral("C0:11:22:33:44:55")), QStringLiteral("Polar H10"),
                                 0);
} // namespace

TEST(HeartRateSensorChoice, TheOneConnectedLastOfTwoWithTheSameName) {
    // found first or second, the own watch is taken
    EXPECT_EQ(bluetooth::chooseHeartRateBelt({otherWatch, ownWatch}, QStringLiteral("Forerunner"),
                                             QStringLiteral("C0:FF:EE:00:12:01")),
              1);
    EXPECT_EQ(bluetooth::chooseHeartRateBelt({ownWatch, otherWatch}, QStringLiteral("Forerunner"),
                                             QStringLiteral("C0:FF:EE:00:12:01")),
              0);
}

TEST(HeartRateSensorChoice, AnotherOneWhenTheOneConnectedLastIsNotSeen) {
    EXPECT_EQ(bluetooth::chooseHeartRateBelt({strap, otherWatch}, QStringLiteral("Forerunner"),
                                             QStringLiteral("C0:FF:EE:00:12:01")),
              1);
}

TEST(HeartRateSensorChoice, TheFirstByNameWithNoneConnectedYet) {
    EXPECT_EQ(bluetooth::chooseHeartRateBelt({strap, otherWatch, ownWatch}, QStringLiteral("Forerunner"), QString()), 1);
    // the saved name may be the start of the full name
    EXPECT_EQ(bluetooth::chooseHeartRateBelt({strap, otherWatch}, QStringLiteral("Polar"), QString()), 0);
}

TEST(HeartRateSensorChoice, NoneOfThatName) {
    EXPECT_EQ(bluetooth::chooseHeartRateBelt({strap}, QStringLiteral("Forerunner"), QStringLiteral("C0:FF:EE:00:12:01")),
              -1);
    EXPECT_EQ(bluetooth::chooseHeartRateBelt({}, QStringLiteral("Forerunner"), QString()), -1);
    // the address of a sensor with another name does not count
    EXPECT_EQ(bluetooth::chooseHeartRateBelt({strap}, QStringLiteral("Forerunner"), QStringLiteral("C0:11:22:33:44:55")),
              -1);
}

TEST(HeartRateSensorChoice, AmbiguousOnlyWithTwoAddressesOfTheName) {
    EXPECT_TRUE(bluetooth::heartRateBeltsAmbiguous({otherWatch, strap, ownWatch}, QStringLiteral("Forerunner")));
    // the same sensor found twice (the list of a scan and the one of the machine search)
    EXPECT_FALSE(bluetooth::heartRateBeltsAmbiguous({otherWatch, strap, otherWatch}, QStringLiteral("Forerunner")));
    EXPECT_FALSE(bluetooth::heartRateBeltsAmbiguous({strap}, QStringLiteral("Forerunner")));
    EXPECT_FALSE(bluetooth::heartRateBeltsAmbiguous({}, QStringLiteral("Forerunner")));
}

// rememberHeartRateBelt(chosenAddress, lastAddress, sensorAddress, ambiguous)

TEST(HeartRateSensorChoice, ChosenInTheBarIsAlwaysSaved) {
    // the user picks the other watch on purpose, also with the own one saved and two of the name seen
    EXPECT_TRUE(bluetooth::rememberHeartRateBelt(QStringLiteral("C0:FF:EE:00:12:02"), QString(),
                                                 QStringLiteral("C0:FF:EE:00:12:02"), true));
}

TEST(HeartRateSensorChoice, AnotherOneTakenForWantOfTheSavedOneIsNotSaved) {
    // the own watch not broadcasting yet, the friend's is: the own one stays saved, even when the friend's is the
    // only one seen
    EXPECT_FALSE(bluetooth::rememberHeartRateBelt(QString(), QStringLiteral("C0:FF:EE:00:12:01"),
                                                  QStringLiteral("C0:FF:EE:00:12:02"), false));
    EXPECT_TRUE(bluetooth::rememberHeartRateBelt(QString(), QStringLiteral("C0:FF:EE:00:12:01"),
                                                 QStringLiteral("C0:FF:EE:00:12:01"), true));
}

TEST(HeartRateSensorChoice, NoneSavedOnlyTheOnlyOneOfTheName) {
    EXPECT_TRUE(bluetooth::rememberHeartRateBelt(QString(), QString(), QStringLiteral("C0:FF:EE:00:12:01"), false));
    // two of the name, none saved: which one is the user's is not known
    EXPECT_FALSE(bluetooth::rememberHeartRateBelt(QString(), QString(), QStringLiteral("C0:FF:EE:00:12:01"), true));
}

// lastHeartRateBeltAddress(heartRateBeltName, hrm_lastdevice_name, hrm_lastdevice_address)

TEST(HeartRateSensorChoice, TheSavedAddressWhileTheNameIsStillChosen) {
    EXPECT_EQ(bluetooth::lastHeartRateBeltAddress(QStringLiteral("Forerunner"), QStringLiteral("Forerunner"),
                                                  QStringLiteral("C0:FF:EE:00:12:01")),
              QStringLiteral("C0:FF:EE:00:12:01"));
    // the saved name may be the start of the full name
    EXPECT_EQ(bluetooth::lastHeartRateBeltAddress(QStringLiteral("Polar"), QStringLiteral("Polar H10 1A2B3C4D"),
                                                  QStringLiteral("C0:11:22:33:44:55")),
              QStringLiteral("C0:11:22:33:44:55"));
}

TEST(HeartRateSensorChoice, NoSavedAddressForAnotherNameOrNone) {
    // another sensor chosen in the settings: the one connected last is not that one
    EXPECT_TRUE(bluetooth::lastHeartRateBeltAddress(QStringLiteral("Forerunner"), QStringLiteral("Polar H10"),
                                                    QStringLiteral("C0:11:22:33:44:55"))
                    .isEmpty());
    EXPECT_TRUE(bluetooth::lastHeartRateBeltAddress(QStringLiteral("Disabled"), QStringLiteral("Forerunner"),
                                                    QStringLiteral("C0:FF:EE:00:12:01"))
                    .isEmpty());
    EXPECT_TRUE(bluetooth::lastHeartRateBeltAddress(QString(), QStringLiteral("Forerunner"),
                                                    QStringLiteral("C0:FF:EE:00:12:01"))
                    .isEmpty());
    EXPECT_TRUE(
        bluetooth::lastHeartRateBeltAddress(QStringLiteral("Forerunner"), QString(), QString()).isEmpty());
    // saved on macOS before: no address there
    EXPECT_TRUE(bluetooth::lastHeartRateBeltAddress(QStringLiteral("Forerunner"), QStringLiteral("Forerunner"),
                                                    QStringLiteral("00:00:00:00:00:00"))
                    .isEmpty());
}

TEST(HeartRateSensorChoice, ADeviceUuidOnApplePlatforms) {
    const QBluetoothDeviceInfo own(QBluetoothUuid(QStringLiteral("{8a1f0c2e-1111-4a5b-9c3d-c0ffee001201}")),
                                   QStringLiteral("Forerunner"), 0);
    const QBluetoothDeviceInfo other(QBluetoothUuid(QStringLiteral("{5b2e9d41-2222-4a5b-9c3d-c0ffee001202}")),
                                     QStringLiteral("Forerunner"), 0);
    EXPECT_EQ(bluetooth::chooseHeartRateBelt({other, own}, QStringLiteral("Forerunner"), own.deviceUuid().toString()),
              1);
}
