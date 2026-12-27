#include <gtest/gtest.h>

#include "devices/fitplusbike/fitplusbike.h"

TEST(FitPlusBikeResistance, ConvertsNativeLevelToPelotonScale) {
    EXPECT_NEAR(fitplusbike::pelotonResistanceFromBikeLevel(5, 16, 1.0, 0.0), 31.25, 0.0001);
    EXPECT_NEAR(fitplusbike::pelotonResistanceFromBikeLevel(8, 16, 1.0, 0.0), 50.0, 0.0001);
    EXPECT_NEAR(fitplusbike::pelotonResistanceFromBikeLevel(16, 16, 1.0, 0.0), 100.0, 0.0001);
}

// Frames of an FS-495B40 recorded without and with the hands on the sensors
TEST(FitPlusBikeHeart, ReadsHandSensorsFromStatusFrame) {
    EXPECT_EQ(fitplusbike::heartFromStatusFrame(QByteArray::fromHex("024202000012000000000000005203")), 0);
    EXPECT_EQ(fitplusbike::heartFromStatusFrame(QByteArray::fromHex("024202a2081232004a58020000da03")), 74);
    EXPECT_EQ(fitplusbike::heartFromStatusFrame(QByteArray::fromHex("024202640a123c005a200300007903")), 90);
}

TEST(FitPlusBikeHeart, IgnoresOtherFrames) {
    // 0xFF: no heart rate
    EXPECT_EQ(fitplusbike::heartFromStatusFrame(QByteArray::fromHex("024202a208123200ff58020000da03")), 0);
    // the 13-byte 02 43 01 data frame, a 15-byte frame of another protocol, an empty one
    EXPECT_EQ(fitplusbike::heartFromStatusFrame(QByteArray::fromHex("024301af00bc02f3000000a003")), 0);
    EXPECT_EQ(fitplusbike::heartFromStatusFrame(QByteArray::fromHex("aa4202a2081232004a58020000da03")), 0);
    EXPECT_EQ(fitplusbike::heartFromStatusFrame(QByteArray()), 0);
}
