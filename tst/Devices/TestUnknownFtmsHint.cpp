#include <gtest/gtest.h>

#include "devices/bluetooth.h"

// The bar "QZ found ... but doesn't know it": only for an FTMS machine QZ doesn't connect by its name.

namespace {
const QBluetoothUuid ftms(quint16(0x1826));
const QString any = QStringLiteral("Disabled"); // Manual Device
const QBluetoothUuid heartRate(QBluetoothUuid::HeartRate);

QBluetoothDeviceInfo device(const QString &name, const QBluetoothUuid &service, qint16 rssi) {
    QBluetoothDeviceInfo info(QBluetoothAddress(quint64(0x010203040506)), name, 0);
    info.setServiceUuids(QVector<QBluetoothUuid>{service});
    info.setRssi(rssi);
    return info;
}
} // namespace

TEST(UnknownFtmsHint, UnknownNameWithFtmsIsAskedAbout) {
    EXPECT_EQ(bluetooth::unknownFtmsMachine({device("TITAN-0001", ftms, -60)}, any), QStringLiteral("TITAN-0001"));
}

TEST(UnknownFtmsHint, NothingWithoutFtmsOrName) {
    EXPECT_TRUE(bluetooth::unknownFtmsMachine({}, any).isEmpty());
    EXPECT_TRUE(bluetooth::unknownFtmsMachine({device("TITAN-0001", heartRate, -60)}, any).isEmpty());
    EXPECT_TRUE(bluetooth::unknownFtmsMachine({device("", ftms, -60)}, any).isEmpty());
    EXPECT_TRUE(bluetooth::unknownFtmsMachine({device("  ", ftms, -60)}, any).isEmpty());
}

// Android: Qt gives only the first service of the advertisement, FtmsScan.java the addresses with FTMS in it
TEST(UnknownFtmsHint, FtmsNotTheFirstServiceOnAndroid) {
    const QBluetoothUuid fitshow(quint16(0xfff0));
    const QBluetoothDeviceInfo titan = device("TITAN-0001", fitshow, -60);
    EXPECT_TRUE(bluetooth::unknownFtmsMachine({titan}, any).isEmpty());
    EXPECT_TRUE(bluetooth::unknownFtmsMachine({titan}, any, {QStringLiteral("AA:BB:CC:DD:EE:FF")}).isEmpty());
    EXPECT_EQ(bluetooth::unknownFtmsMachine({titan}, any, {titan.address().toString()}), QStringLiteral("TITAN-0001"));
    EXPECT_TRUE(bluetooth::unknownFtmsMachine({device("WHIPR-0001", fitshow, -60)}, any,
                                              {titan.address().toString()}).isEmpty());
}

TEST(UnknownFtmsHint, KnownNameIsNotAskedAbout) {
    EXPECT_TRUE(bluetooth::unknownFtmsMachine({device("WHIPR-0001", ftms, -60)}, any).isEmpty());
}

TEST(UnknownFtmsHint, VirtualDevicesOfAnotherQZAreNot) {
    for (const char *name : {"QZ", "QZPI", "QZ SMART TRAINER", "DomyosBridge"})
        EXPECT_TRUE(bluetooth::unknownFtmsMachine({device(name, ftms, -40)}, any).isEmpty()) << name;
    // only the whole name
    EXPECT_EQ(bluetooth::unknownFtmsMachine({device("QZX-1", ftms, -40)}, any), QStringLiteral("QZX-1"));
}

TEST(UnknownFtmsHint, SmartSpin2kIsNotAMachine) {
    EXPECT_TRUE(bluetooth::unknownFtmsMachine({device("SmartSpin2k", ftms, -40)}, any).isEmpty());
    EXPECT_EQ(bluetooth::unknownFtmsMachine({device("SmartSpin2k", ftms, -40), device("TITAN-0001", ftms, -70)}, any),
              QStringLiteral("TITAN-0001"));
}

TEST(UnknownFtmsHint, TheStrongestOfTheNearOnes) {
    EXPECT_TRUE(bluetooth::unknownFtmsMachine({device("TITAN-0001", ftms, -81)}, any).isEmpty());
    EXPECT_FALSE(bluetooth::unknownFtmsMachine({device("TITAN-0001", ftms, -80)}, any).isEmpty());
    EXPECT_EQ(bluetooth::unknownFtmsMachine({device("TITAN-0001", ftms, -70), device("TITAN-0002", ftms, -50),
                                             device("TITAN-0003", ftms, -65)}, any),
              QStringLiteral("TITAN-0002"));
}

// The wizard saves the machine chosen there as the Manual Device
TEST(UnknownFtmsHint, OnlyTheManualDevice) {
    const QList<QBluetoothDeviceInfo> found = {device("TITAN-0001", ftms, -70), device("TITAN-0002", ftms, -50)};
    EXPECT_EQ(bluetooth::unknownFtmsMachine(found, QStringLiteral("titan-0001")), QStringLiteral("TITAN-0001"));
    EXPECT_TRUE(bluetooth::unknownFtmsMachine(found, QStringLiteral("TITAN-0003")).isEmpty());
    EXPECT_EQ(bluetooth::unknownFtmsMachine(found, QString()), QStringLiteral("TITAN-0002"));
}
