#pragma once

#include <gtest/gtest.h>
#include <QByteArray>
#include <QLowEnergyCharacteristic>

#include "Tools/testsettings.h"
#include "devices/pitpatbike/pitpatbike.h"

class PitpatBikeTestAccess {
  public:
    static void feed(pitpatbike &bike, const QByteArray &packet) {
        bike.characteristicChanged(QLowEnergyCharacteristic(), packet);
    }
    // QZ polls the bike (and sends resistance) only after initDone
    static bool polling(const pitpatbike &bike) { return bike.initDone; }
};

namespace {

// PitPat-S01 frames from the HCI snoop of the PitPat app attached to issue 2932.
// The 33-byte startup frame has no model byte (byte 31 is the CRC).
const QByteArray pitpatS01Startup =
    QByteArray::fromHex("6a1fb02c1a0001020300010020747348463136726f4c327354583232352001be43");
// Cadence 51, velocity field 131, 4 crank revolutions; the PitPat app shows 13.1 km/h.
const QByteArray pitpatS01Telemetry51Rpm =
    QByteArray::fromHex("6a1cb0021601000000060000000000000004000000000000833300000b43");
// Cadence 39, velocity field 100, 47 crank revolutions, distance field 2 (hundreds of meters).
const QByteArray pitpatS01Telemetry39Rpm =
    QByteArray::fromHex("6a1cb002160b000000330002001c0000002f00000000000064270000f243");
// PitPat-S01PRO 34-byte startup frame from PR 5010, model 2.
const QByteArray pitpatS01ProStartup =
    QByteArray::fromHex("6a20b02c1a0001020300010020743843393139664b6d6468717a363736200002eb43");

} // namespace

class PitpatBikeParserTest : public ::testing::Test {
  protected:
    TestSettings settings{QStringLiteral("QZTests"), QStringLiteral("PitpatBikeParser")};
    pitpatbike bike{false, false, 0, 1.0};

    void SetUp() override {
        settings.qsettings.clear();
        settings.activate();
    }
    void feed(const QByteArray &packet) { PitpatBikeTestAccess::feed(bike, packet); }
};

TEST_F(PitpatBikeParserTest, S01IsPolledRightAfterItsStartupFrame) {
    feed(pitpatS01Startup);
    EXPECT_TRUE(PitpatBikeTestAccess::polling(bike));
}

TEST_F(PitpatBikeParserTest, S01ProWaitsForTheHandshake) {
    feed(pitpatS01ProStartup);
    EXPECT_FALSE(PitpatBikeTestAccess::polling(bike));
    feed(QByteArray::fromHex("6a06b01b0100ac43"));
    EXPECT_TRUE(PitpatBikeTestAccess::polling(bike));
}

TEST_F(PitpatBikeParserTest, S01WithoutModelByteUsesTheModelOneVelocityScale) {
    feed(pitpatS01Startup);
    feed(pitpatS01Telemetry51Rpm);
    EXPECT_NEAR(bike.currentSpeed().value(), 13.1, 0.001);
    EXPECT_NEAR(bike.currentDistance().value(), 4 * 4.3 / 1000.0, 0.00001);
    EXPECT_DOUBLE_EQ(bike.currentCadence().value(), 51);

    feed(pitpatS01Telemetry39Rpm);
    EXPECT_NEAR(bike.currentSpeed().value(), 10.0, 0.001);
    // 47 revolutions are 202 m, as the distance field of the same frame says (2 hundreds of meters)
    EXPECT_NEAR(bike.currentDistance().value(), 47 * 4.3 / 1000.0, 0.00001);
    EXPECT_DOUBLE_EQ(bike.currentResistance().value(), 11);
}

TEST_F(PitpatBikeParserTest, S01ProModelTwoKeepsTheVelocityAndDistanceFields) {
    feed(pitpatS01ProStartup);
    // The same telemetry layout read as model 2: velocity in m/h, distance in m
    feed(pitpatS01Telemetry39Rpm);
    EXPECT_NEAR(bike.currentSpeed().value(), 0.1, 0.00001);
    EXPECT_NEAR(bike.currentDistance().value(), 0.002, 0.00001);
}
