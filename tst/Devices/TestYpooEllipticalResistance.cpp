#include <gtest/gtest.h>

#include <QBluetoothUuid>
#include <QByteArray>

#include "Tools/testsettings.h"
#include "devices/ypooelliptical/ypooelliptical.h"

// Resistance of the Feier / YOSUDA ellipticals (FED Fitness app): 0.1 units in both notifications and in the FTMS
// "set target resistance level" command, up to level 32. The other models of this driver must stay as they are.

class YpooEllipticalResistanceTestAccess {
  public:
    static void selectFeier(ypooelliptical &device) { device.FEIER = true; }
    static void selectE35(ypooelliptical &device) { device.E35 = true; }
    static void selectSoleE25(ypooelliptical &device) { device.SOLE_E25 = true; }
    static void feed(ypooelliptical &device, const QBluetoothUuid &uuid, const QByteArray &packet) {
        device.processCharacteristic(uuid, packet);
    }
    static void forceResistance(ypooelliptical &device, resistance_t level) { device.forceResistance(level); }
};

namespace {

using Access = YpooEllipticalResistanceTestAccess;

// Records the command: a service to write it to cannot be created without a controller.
class RecordingElliptical : public ypooelliptical {
  public:
    QByteArray command;

  private:
    void writeCharacteristic(QLowEnergyCharacteristic *, QLowEnergyService *, uint8_t *data, uint8_t data_len,
                             const QString &, bool, bool) override {
        command = QByteArray((const char *)data, data_len);
    }
};

// Notifications of a FEIER-EM console at levels 1 to 4, one pair for each level, as captured.
struct Capture {
    int level;
    const char *crossTrainerData; // 0x2ACE
    const char *indoorBikeData;   // 0x2AD2
};
const Capture captures[] = {
    {1, "fe7f000000000000000000000000000000000000" "0a000000" "0a00" "000000000000000000000000000000",
     "fe1f0000000000000000000000" "0a00" "000000000000000000000000000000"},
    {2, "fe7f000000000000000000000000000000000000" "0a000000" "1400" "000000000000000000000000000000",
     "fe1f0000000000000000000000" "1400" "000000000000000000000000000000"},
    {3, "fe7f000000000000000000000000000000000000" "0a000000" "1e00" "000000000000000000000000000000",
     "fe1f0000000000000000000000" "1e00" "000000000000000000000000000000"},
    {4, "fe7f000000000000000000000000000000000000" "0a000000" "2800" "000000000000000000000000000000",
     "fe1f0000000000000000000000" "2800" "000000000000000000000000000000"},
};

class YpooEllipticalResistanceTest : public ::testing::Test {
  protected:
    TestSettings settings{QStringLiteral("QZTests"), QStringLiteral("YpooEllipticalResistance")};
    RecordingElliptical device;

    void SetUp() override {
        settings.qsettings.clear();
        settings.activate();
    }

    void feedCrossTrainerData(const Capture &capture) {
        Access::feed(device, QBluetoothUuid((quint16)0x2ACE), QByteArray::fromHex(capture.crossTrainerData));
    }
    void feedIndoorBikeData(const Capture &capture) {
        Access::feed(device, QBluetoothUuid((quint16)0x2AD2), QByteArray::fromHex(capture.indoorBikeData));
    }
    double resistance() { return device.currentResistance().value(); }
    QByteArray command(resistance_t level) {
        device.command.clear();
        Access::forceResistance(device, level);
        return device.command.toHex();
    }
};

} // namespace

TEST_F(YpooEllipticalResistanceTest, FeierLevelIsTheOneOfTheConsoleInCrossTrainerData) {
    Access::selectFeier(device);
    for (const Capture &capture : captures) {
        feedCrossTrainerData(capture);
        EXPECT_DOUBLE_EQ(resistance(), capture.level);
    }
    // the raw value (10 to 40) must not reach the statistics; 6 is the level the driver starts with
    EXPECT_DOUBLE_EQ(device.currentResistance().max(), 6);
}

TEST_F(YpooEllipticalResistanceTest, FeierLevelIsTheOneOfTheConsoleInIndoorBikeData) {
    Access::selectFeier(device);
    for (const Capture &capture : captures) {
        feedIndoorBikeData(capture);
        EXPECT_DOUBLE_EQ(resistance(), capture.level);
    }
    // the raw value (10 to 40) must not reach the statistics; 6 is the level the driver starts with
    EXPECT_DOUBLE_EQ(device.currentResistance().max(), 6);
}

TEST_F(YpooEllipticalResistanceTest, FeierLevelAbove25UsesBothBytes) {
    Access::selectFeier(device);
    // not captured: the frames above with level 32 (320 = 0x0140) in them
    const Capture level32 = {
        32, "fe7f000000000000000000000000000000000000" "0a000000" "4001" "000000000000000000000000000000",
        "fe1f0000000000000000000000" "4001" "000000000000000000000000000000"};
    feedCrossTrainerData(level32);
    EXPECT_DOUBLE_EQ(resistance(), 32);
    feedIndoorBikeData(captures[0]);
    EXPECT_DOUBLE_EQ(resistance(), 1);
    feedIndoorBikeData(level32);
    EXPECT_DOUBLE_EQ(resistance(), 32);
}

TEST_F(YpooEllipticalResistanceTest, FeierCommandHasTwoBytesAndStopsAtLevel32) {
    Access::selectFeier(device);
    EXPECT_EQ(command(1), QByteArray("040a00"));
    EXPECT_EQ(command(16), QByteArray("04a000"));
    EXPECT_EQ(command(25), QByteArray("04fa00"));
    EXPECT_EQ(command(26), QByteArray("040401"));
    EXPECT_EQ(command(32), QByteArray("044001"));
    EXPECT_EQ(command(33), QByteArray("044001"));
    EXPECT_EQ(command(72), QByteArray("044001"));
    EXPECT_EQ(device.maxResistance(), 32);
}

TEST_F(YpooEllipticalResistanceTest, OtherModelsKeepTheirLevelAndCommand) {
    Access::selectE35(device);
    for (const Capture &capture : captures) {
        feedCrossTrainerData(capture);
        EXPECT_DOUBLE_EQ(resistance(), capture.level * 10);
        feedIndoorBikeData(capture);
        EXPECT_DOUBLE_EQ(resistance(), capture.level * 10);
    }
    EXPECT_EQ(command(1), QByteArray("040a"));
    EXPECT_EQ(command(25), QByteArray("04fa"));
    EXPECT_EQ(command(26), QByteArray("0404"));
    EXPECT_EQ(command(32), QByteArray("0440"));
    EXPECT_EQ(device.maxResistance(), 100);
}

TEST_F(YpooEllipticalResistanceTest, SoleCommandIsStillCappedAtOneByte) {
    Access::selectSoleE25(device);
    EXPECT_EQ(command(25), QByteArray("04fa"));
    EXPECT_EQ(command(26), QByteArray("04ff"));
}
