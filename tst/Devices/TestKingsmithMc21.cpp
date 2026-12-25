#include <gtest/gtest.h>

#include <QBluetoothDeviceInfo>
#include <QBluetoothUuid>
#include <QByteArray>

#include "Tools/testsettings.h"
#include "deviceregistry.h"
#include "devices/horizontreadmill/horizontreadmill.h"
#include "qzsettings.h"

// The KingSmith MC-21 takes an FTMS command only after its unlock code on d18d2c10. The code of KS-MC21-D06BFD is from
// Bluetooth captures of the KS Fit app; that it is the end of the name is from the code of the app.

class KingsmithMc21TestAccess {
  public:
    static bool moving(horizontreadmill &device, const char *frame) {
        device.processCharacteristic(QBluetoothUuid((quint16)0x2ACD), QByteArray::fromHex(frame));
        return device.kingsmithMoving;
    }
};

namespace {

const char *hexOf(const QString &name, QByteArray &hex) {
    hex = horizontreadmill::kingsmithUnlockFrame(name).toHex(' ');
    return hex.constData();
}

class KingsmithMc21Test : public ::testing::Test {
  protected:
    TestSettings settings{QStringLiteral("QZTests"), QStringLiteral("KingsmithMc21")};

    void SetUp() override {
        settings.qsettings.clear();
        settings.activate();
    }
    void TearDown() override { settings.qsettings.clear(); }

    void expectDriver(const QString &name, const char *driver) {
        const auto *entry = DeviceRegistry::match(QBluetoothDeviceInfo(QBluetoothUuid(), name, 0));
        ASSERT_NE(entry, nullptr) << qPrintable(name);
        EXPECT_STREQ(qPrintable(entry->id), driver) << qPrintable(name);
    }
};

} // namespace

TEST_F(KingsmithMc21Test, UnlockCodeIsTheEndOfTheName) {
    QByteArray hex;
    EXPECT_STREQ(hexOf(QStringLiteral("KS-MC21-D06BFD"), hex), "01 00 0d 00 06 0b 0f 0d"); // captured
    EXPECT_STREQ(hexOf(QStringLiteral("KS-MC21-58E786"), hex), "01 00 05 08 0e 07 08 06");
    EXPECT_STREQ(hexOf(QStringLiteral("ks-mc21-d06bfd"), hex), "01 00 0d 00 06 0b 0f 0d");
    EXPECT_STREQ(hexOf(QStringLiteral("KS-SMC21C-0123AB"), hex), "01 00 00 01 02 03 0a 0b");
    EXPECT_STREQ(hexOf(QStringLiteral("ZP-ZEALR1-0123AB"), hex), "01 00 00 01 02 03 0a 0b");
}

TEST_F(KingsmithMc21Test, NoUnlockCodeForOtherNames) {
    for (const QString &name :
         {QString(), QStringLiteral("KS-MC21"), QStringLiteral("KS-SMC21C"), QStringLiteral("ZP-ZEALR1"),
          QStringLiteral("KS-MC21-D06BFG"), QStringLiteral("KS-MC21-06BFD"), QStringLiteral("KS-MCX-D06BFD"),
          QStringLiteral("KS-HD-Z1D"), QStringLiteral("KS-AP-RQ3"), QStringLiteral("R-Q004"),
          QStringLiteral("YPOO-MINI PRO-038029"), QStringLiteral("HORIZON D06BFD")})
        EXPECT_TRUE(horizontreadmill::kingsmithUnlockFrame(name).isEmpty()) << qPrintable(name);
}

// With this setting QZ ignores the metrics during a pause. The driver must still know when the belt is at rest.
TEST_F(KingsmithMc21Test, BeltStateIsKnownWhileTheMetricsAreSuspended) {
    settings.qsettings.setValue(QZSettings::horizon_treadmill_suspend_stats_pause, true);
    settings.qsettings.sync();
    horizontreadmill device(false, false);
    device.deviceDiscovered(QBluetoothDeviceInfo(QBluetoothUuid(), QStringLiteral("KS-MC21-D06BFD"), 0));
    // captured frames: 6 km/h, then the belt at rest
    EXPECT_TRUE(KingsmithMc21TestAccess::moving(device, "8404580228000002000000002d00"));
    device.setPaused(true);
    EXPECT_FALSE(KingsmithMc21TestAccess::moving(device, "8404000028000002000000002d00"));
    EXPECT_DOUBLE_EQ(device.currentSpeed().value(), 6); // the setting keeps the metrics as before
}

TEST_F(KingsmithMc21Test, NamesGoToTheHorizonDriver) {
    expectDriver(QStringLiteral("KS-MC21-D06BFD"), "horizontreadmill");
    expectDriver(QStringLiteral("KS-SMC21C-0123AB"), "horizontreadmill");
    expectDriver(QStringLiteral("zp-zealr1-0123ab"), "horizontreadmill");
}

TEST_F(KingsmithMc21Test, ManualChoiceWinsOverTheNewNames) {
    struct Choice {
        QString key;
        const char *driver;
    };
    for (const QString &name : {QStringLiteral("KS-SMC21C-0123AB"), QStringLiteral("ZP-ZEALR1-0123AB")}) {
        for (const auto &choice :
             {Choice{QZSettings::ftms_bike, "ftmsbike"}, Choice{QZSettings::ftms_rower, "ftmsrower"},
              Choice{QZSettings::ftms_elliptical, "ypooelliptical"},
              Choice{QZSettings::ftms_treadmill, "horizontreadmill"}}) {
            settings.qsettings.clear();
            settings.qsettings.setValue(choice.key, name);
            settings.qsettings.sync();
            expectDriver(name, choice.driver);
        }
    }
}
