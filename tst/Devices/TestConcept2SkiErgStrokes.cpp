#include <gtest/gtest.h>
#include "devices/concept2skierg/concept2skierg.h"

namespace {
class ReplaySkiErg : public concept2skierg {
public:
    ReplaySkiErg() : concept2skierg(true, true) {}
    void stroke(const QByteArray &packet) { parseStrokeData(packet); }
    void status(const QByteArray &packet) { parseDragFactor(packet); }
};

// The layout of ce060080 from the one of ce060035: the number of the packet first, no work per stroke (bytes 16-17)
QByteArray multiplexed(const char *ce060035) {
    const auto packet = QByteArray::fromHex(ce060035);
    return QByteArray(1, 0x35) + packet.left(16) + packet.mid(18, 2);
}

// drive and recovery in 0.01 s, distance in 0.01 m
QByteArray strokePacket(int drive, int recovery, int distance, int count) {
    QByteArray packet(19, '\0');
    packet[0] = 0x35;
    packet[8] = static_cast<char>(drive);
    packet[9] = static_cast<char>(recovery & 0xff);
    packet[10] = static_cast<char>(recovery >> 8);
    packet[11] = static_cast<char>(distance & 0xff);
    packet[12] = static_cast<char>(distance >> 8);
    packet[17] = static_cast<char>(count & 0xff);
    packet[18] = static_cast<char>(count >> 8);
    return packet;
}
}

// Strokes 4 and 5 of a rower, from the log of issue 1481: there is no log of a SkiErg with these values
TEST(Concept2SkiErgStrokes, TakesTheRecoveryOfTheSameStroke) {
    ReplaySkiErg device;
    const auto drive4 = multiplexed("f4 03 00 e1 00 00 55 59 89 00 89 02 4e 02 70 01 0c 05 04 00");
    ASSERT_EQ(19, drive4.length());
    device.stroke(drive4);
    device.stroke(drive4); // duplicate notification
    EXPECT_DOUBLE_EQ(0, device.currentStrokesRatio().value());
    EXPECT_NEAR(6.49, device.currentStrokesDistance().value(), 1e-9);
    device.stroke(multiplexed("9b 04 00 0d 01 00 55 59 9b 00 89 02 4e 02 70 01 0c 05 04 00"));
    EXPECT_NEAR(155.0 / 89.0, device.currentStrokesRatio().value(), 1e-9);

    device.stroke(multiplexed("08 05 00 2b 01 00 64 68 9b 00 e5 02 3a 02 6c 01 d9 05 05 00"));
    EXPECT_NEAR(155.0 / 89.0, device.currentStrokesRatio().value(), 1e-9);
    EXPECT_NEAR(7.41, device.currentStrokesDistance().value(), 1e-9);
    device.stroke(multiplexed("a3 05 00 54 01 00 64 68 8f 00 e5 02 3a 02 6c 01 d9 05 05 00"));
    EXPECT_NEAR(143.0 / 104.0, device.currentStrokesRatio().value(), 1e-9);

    // one sample for every stroke
    EXPECT_NEAR((155.0 / 89.0 + 143.0 / 104.0) / 2.0, device.currentStrokesRatio().average(), 1e-9);
    EXPECT_NEAR((6.49 + 7.41) / 2.0, device.currentStrokesDistance().average(), 1e-9);
}

TEST(Concept2SkiErgStrokes, HasNoRangeForTheRatio) {
    ReplaySkiErg device;
    device.stroke(strokePacket(60, 80, 400, 1));
    device.stroke(strokePacket(60, 75, 400, 1));
    EXPECT_NEAR(1.25, device.currentStrokesRatio().value(), 1e-9);
    // the tile then has no target and no color
    EXPECT_DOUBLE_EQ(0, device.currentStrokesRatioRange().low);
    EXPECT_DOUBLE_EQ(0, device.currentStrokesRatioRange().high);
}

TEST(Concept2SkiErgStrokes, NoRatioWithoutTheDriveOrTheRecoveryTime) {
    ReplaySkiErg device;
    device.stroke(strokePacket(60, 80, 400, 1));
    device.stroke(strokePacket(60, 75, 400, 1));
    device.stroke(strokePacket(0, 75, 410, 2));
    device.stroke(strokePacket(0, 90, 410, 2));
    EXPECT_DOUBLE_EQ(0, device.currentStrokesRatio().value());
    EXPECT_NEAR(1.25, device.currentStrokesRatio().average(), 1e-9);
    device.stroke(strokePacket(50, 0, 420, 3));
    device.stroke(strokePacket(51, 0, 420, 3));
    EXPECT_DOUBLE_EQ(0, device.currentStrokesRatio().value());
    EXPECT_NEAR(4.2, device.currentStrokesDistance().value(), 1e-9);
}

// The third packet is the one of a BikeErg from the log of issue 3376: no length, times or distance
TEST(Concept2SkiErgStrokes, IgnoresEmptyAndShortPackets) {
    ReplaySkiErg device;
    device.stroke(QByteArray());
    device.stroke(QByteArray(19, '\0'));
    device.stroke(QByteArray::fromHex("35 42 29 00 c6 15 00 00 00 00 00 00 00 00 00 00 00 64 00"));
    device.stroke(strokePacket(60, 80, 400, 1).left(18));
    EXPECT_DOUBLE_EQ(0, device.currentStrokesRatio().value());
    EXPECT_DOUBLE_EQ(0, device.currentStrokesDistance().value());
}

TEST(Concept2SkiErgStrokes, ReadsBothBytesAndNoSign) {
    ReplaySkiErg device;
    device.stroke(strokePacket(144, 200, 700, 1));
    device.stroke(strokePacket(144, 400, 700, 1));
    EXPECT_NEAR(400.0 / 144.0, device.currentStrokesRatio().value(), 1e-9);
    EXPECT_NEAR(7.0, device.currentStrokesDistance().value(), 1e-9);
    // only the high byte of the count changes: another stroke
    device.stroke(strokePacket(100, 400, 800, 257));
    EXPECT_NEAR(400.0 / 144.0, device.currentStrokesRatio().value(), 1e-9);
    EXPECT_NEAR(8.0, device.currentStrokesDistance().value(), 1e-9);
}

TEST(Concept2SkiErgStrokes, KeepsTheDragFactorWhenThePm5HasNone) {
    ReplaySkiErg device;
    QByteArray status(20, '\0');
    status[0] = 0x31;
    device.status(status);
    EXPECT_DOUBLE_EQ(0, device.currentDragFactor().value());
    status[19] = static_cast<char>(190);
    device.status(status);
    EXPECT_DOUBLE_EQ(190, device.currentDragFactor().value());
    status[19] = 0;
    device.status(status);
    device.status(status.left(19));
    EXPECT_DOUBLE_EQ(190, device.currentDragFactor().value());
}
