#include <gtest/gtest.h>

#include <QByteArray>

#include "devices/iconsolebike/iconsolebike.h"

namespace {
// F0 B2 frame with only the two cadence bytes and the level set, the rest idle (every byte is sent + 1)
QByteArray frame(quint8 hundreds, quint8 rpm, quint8 level) {
    QByteArray packet(21, 0x01);
    packet[0] = static_cast<char>(0xf0);
    packet[1] = static_cast<char>(0xb2);
    packet[8] = static_cast<char>(hundreds);
    packet[9] = static_cast<char>(rpm);
    packet[18] = static_cast<char>(level);
    return packet;
}
} // namespace

TEST(IConsoleBike, CadenceContinuesAbove100Rpm) {
    EXPECT_EQ(iconsolebike::GetCadenceFromPacket(frame(1, 1, 9)), 0);
    EXPECT_EQ(iconsolebike::GetCadenceFromPacket(frame(1, 58, 9)), 58);
    EXPECT_EQ(iconsolebike::GetCadenceFromPacket(frame(1, 97, 9)), 97);
    // consecutive cadence bytes in the log of issue 3728 (an iConsole bike over BLE, the same frame)
    EXPECT_EQ(iconsolebike::GetCadenceFromPacket(frame(1, 100, 9)), 100);
    EXPECT_EQ(iconsolebike::GetCadenceFromPacket(frame(2, 2, 9)), 102);
    EXPECT_EQ(iconsolebike::GetCadenceFromPacket(frame(2, 5, 9)), 105);
}

TEST(IConsoleBike, ErgLevelMatchesPowerSurface) {
    const int cadences[] = {60, 80, 100};
    for (int cadence : cadences) {
        for (int level = 1; level <= 32; level++) {
            const uint16_t watts = iconsolebike::powerFromLevel(level, cadence);
            EXPECT_EQ(iconsolebike::powerFromLevel(iconsolebike::levelFromPower(watts, cadence), cadence), watts)
                << "level " << level << " at " << cadence << " rpm";
        }
    }
    EXPECT_EQ(iconsolebike::levelFromPower(150, 80), 7);
    EXPECT_EQ(iconsolebike::levelFromPower(200, 80), 9);
}

TEST(IConsoleBike, ErgLevelStaysReasonableOutsideTheMeasuredRange) {
    EXPECT_EQ(iconsolebike::levelFromPower(150, 0), iconsolebike::levelFromPower(150, 60));
    EXPECT_EQ(iconsolebike::levelFromPower(150, 20), iconsolebike::levelFromPower(150, 60));
    EXPECT_EQ(iconsolebike::levelFromPower(0, 80), 1);
    EXPECT_EQ(iconsolebike::levelFromPower(5000, 80), 32);
}
