#include <gtest/gtest.h>

#include <QBluetoothDeviceInfo>
#include <QBluetoothUuid>
#include <QByteArray>

#include "Tools/testsettings.h"
#include "devices/deviceregistry.h"
#include "devices/horizontreadmill/horizontreadmill.h"
#include "qzsettings.h"

// The Merach UltraWalk W60 sets bit 0 (More Data) in the Treadmill Data (0x2ACD) and sends the speed anyway. For any
// other treadmill the bit means that the frame has no speed, as FTMS says.
// The 22-byte layout (flags 0x258C, bit 0 clear) was observed on a W60 Plus, which advertises MR-W60.2- too; the values
// here are made up. A W60 owner and the author of another app report bit 0 set, without a raw frame: here it is the W60
// Plus layout with the bit set.

class MerachW60TestAccess {
  public:
    static void feed(horizontreadmill &device, const char *frame) {
        device.processCharacteristic(QBluetoothUuid((quint16)0x2ACD), QByteArray::fromHex(frame));
    }
};

namespace {

// 3.70 km/h, 10000 m, 9%, 100 kcal, heart rate 90, 2400 s, 3840 steps
const char bitClear[] = "8c25 7201 102700 5a000000 6400c80004 5a 6009 000f00";
const char bitSet[] = "8d25 7201 102700 5a000000 6400c80004 5a 6009 000f00";
// the standard split: everything but the speed, then the speed (2.50 km/h)
const char splitFields[] = "8d25 102700 5a000000 6400c80004 5a 6009 000f00";
const char splitSpeed[] = "0000 fa00";

class MerachW60Test : public ::testing::Test {
  protected:
    TestSettings settings{QStringLiteral("QZTests"), QStringLiteral("MerachW60")};
    horizontreadmill device{false, false};

    void SetUp() override {
        settings.qsettings.clear();
        settings.activate();
    }
    void connectTo(const QString &name) {
        device.deviceDiscovered(QBluetoothDeviceInfo(QBluetoothUuid(), name, 0));
    }
    void feed(const char *frame) { MerachW60TestAccess::feed(device, frame); }
    void expect(double speed, double incline, double heart) {
        EXPECT_DOUBLE_EQ(device.currentSpeed().value(), speed);
        EXPECT_DOUBLE_EQ(device.currentInclination().value(), incline);
        EXPECT_DOUBLE_EQ(device.currentHeart().value(), heart);
    }
};

} // namespace

TEST_F(MerachW60Test, SpeedIsReadWithBit0Set) {
    connectTo(QStringLiteral("MR-W60.2-0093"));
    feed(bitSet);
    expect(3.7, 9, 90);
    feed("8d25 0000 102700 5a000000 6400c80004 5a 6009 000f00"); // the belt stops
    expect(0, 9, 90);
    feed("0100 2c01"); // speed only
    expect(3, 9, 90);
}

TEST_F(MerachW60Test, SpeedIsReadWithBit0Clear) {
    connectTo(QStringLiteral("mr-w60.4-0001"));
    feed(bitClear);
    expect(3.7, 9, 90);
}

TEST_F(MerachW60Test, StandardSplitKeepsTheSpeed) {
    connectTo(QStringLiteral("MR-W60.2-0093"));
    feed("0000 2c01"); // 3 km/h
    feed(splitFields);
    expect(3, 9, 90);
    feed(splitSpeed);
    expect(2.5, 9, 90);
}

TEST_F(MerachW60Test, OtherTreadmillsHaveNoSpeedWithBit0Set) {
    connectTo(QStringLiteral("T318_0001"));
    feed("0000 2c01");
    feed(splitFields);
    expect(3, 9, 90);
    // the W60 frame: no speed, and the fields after it start two bytes early, as before
    feed(bitSet);
    EXPECT_DOUBLE_EQ(device.currentSpeed().value(), 3);
    EXPECT_DOUBLE_EQ(device.currentInclination().value(), 3.9);
    feed(bitClear);
    expect(3.7, 9, 90);
}

TEST_F(MerachW60Test, InclineStepIsOnePercent) {
    EXPECT_DOUBLE_EQ(device.minStepInclination(), 0.5);
    connectTo(QStringLiteral("MR-W60.2-0093"));
    EXPECT_DOUBLE_EQ(device.minStepInclination(), 1);
}

TEST_F(MerachW60Test, ManualChoiceWinsOverTheName) {
    const QString name = QStringLiteral("MR-W60.2-0093");
    const QBluetoothDeviceInfo info(QBluetoothUuid(), name, 0);
    const auto *entry = DeviceRegistry::match(info);
    ASSERT_NE(entry, nullptr);
    EXPECT_STREQ(qPrintable(entry->id), "horizontreadmill");

    struct Choice {
        QString key;
        const char *driver;
    };
    for (const auto &choice : {Choice{QZSettings::ftms_bike, "ftmsbike"}, Choice{QZSettings::ftms_rower, "ftmsrower"},
                               Choice{QZSettings::ftms_elliptical, "ypooelliptical"},
                               Choice{QZSettings::ftms_treadmill, "horizontreadmill"}}) {
        settings.qsettings.clear();
        settings.qsettings.setValue(choice.key, name);
        settings.qsettings.sync();
        entry = DeviceRegistry::match(info);
        ASSERT_NE(entry, nullptr) << qPrintable(choice.key);
        EXPECT_STREQ(qPrintable(entry->id), choice.driver) << qPrintable(choice.key);
    }
}
