#include <gtest/gtest.h>
#include <QByteArray>

#include "devices/speraxtreadmill/speraxtreadmill.h"

// Frames sent by a real SPERAX_RM01, copied from the QZ log in issue 3757.

TEST(SperaxTreadmillTest, ReadsAPlainStatusFrame) {
    const QByteArray frame =
        speraxtreadmill::statusFrame(QByteArray::fromHex("f51800190000100000017f00290031024328000000d065fa"));
    ASSERT_EQ(frame.length(), 24);
    EXPECT_EQ((uint8_t)frame.at(17), 40); // 4.0 km/h
    EXPECT_EQ((uint8_t)frame.at(15) * 256 + (uint8_t)frame.at(16), 579);
}

TEST(SperaxTreadmillTest, AStuffedChecksumDoesNotMoveTheSpeed) {
    // the checksum byte 0xFD is sent as F0 0D: the frame is 25 bytes, the speed is still at 17
    const QByteArray frame =
        speraxtreadmill::statusFrame(QByteArray::fromHex("f5190019000010000001500025002b020427000000f00deafa"));
    ASSERT_EQ(frame.length(), 24);
    EXPECT_EQ((uint8_t)frame.at(17), 39);
    EXPECT_EQ((uint8_t)frame.at(15) * 256 + (uint8_t)frame.at(16), 516);
}

TEST(SperaxTreadmillTest, AStuffedStepCounterIsRestored) {
    // the low byte of the steps, 0xF2, is sent as F0 02
    const QByteArray frame =
        speraxtreadmill::statusFrame(QByteArray::fromHex("f5190019000010000003e2006d008205f00228000000d055fa"));
    ASSERT_EQ(frame.length(), 24);
    EXPECT_EQ((uint8_t)frame.at(17), 40);
    EXPECT_EQ((uint8_t)frame.at(15) * 256 + (uint8_t)frame.at(16), 0x05f2);
}

TEST(SperaxTreadmillTest, OtherPacketsAreNotAStatus) {
    // the hello response has the length of a status
    EXPECT_TRUE(speraxtreadmill::statusFrame(QByteArray::fromHex("f5180001000600a827100200033c0226000a010400eb1cfa"))
                    .isEmpty());
    // a stop acknowledgement
    EXPECT_TRUE(speraxtreadmill::statusFrame(QByteArray::fromHex("f50a00d01500006a3cfa")).isEmpty());
    // a status split in two notifications
    EXPECT_TRUE(speraxtreadmill::statusFrame(QByteArray::fromHex("f519001900001000")).isEmpty());
    EXPECT_TRUE(
        speraxtreadmill::statusFrame(QByteArray::fromHex("00019e002d0035027328000000cff005fa")).isEmpty());
    EXPECT_TRUE(speraxtreadmill::statusFrame(QByteArray()).isEmpty());
}

// Run commands of a real SPERAX_P3MAX, from the vendor app captures in mcdax/hass-walkingpad issue 3.

static QByteArray p3MaxStatus(int state, int speed, int incline) {
    QByteArray frame = QByteArray::fromHex("f51800190000100000001600000000000e05030000e45cfa");
    frame[6] = (char)state;
    frame[17] = (char)speed;
    frame[18] = (char)incline;
    return frame;
}

TEST(SperaxTreadmillTest, P3MaxRunFrameMatchesTheCapturedCommands) {
    struct {
        int speed;
        int incline;
        const char *frame;
    } const captured[] = {
        {0x02, 0, "f50a0015010200be98fa"},   {0x06, 0, "f50b00150106003bf004fa"}, // a stuffed high byte
        {0x17, 0, "f50b0015011700f005e9fa"},                                      // a stuffed low byte
        {0x1e, 0, "f50a0015011e006ad9fa"},   {0x1e, 1, "f50a0015011e019eb7fa"},
        {0x1e, 2, "f50a0015011e028204fa"},   {0x05, 5, "f50a0015010505a01bfa"},
        {0x05, 10, "f50a001501050a52e8fa"},
    };
    for (const auto &c : captured) {
        const QByteArray frame = speraxtreadmill::p3MaxRunFrame(c.speed, p3MaxStatus(0x10, 5, c.incline));
        EXPECT_STREQ(frame.toHex().constData(), c.frame);
    }
}

TEST(SperaxTreadmillTest, P3MaxSpeedChangeKeepsTheInclineOfTheLastStatus) {
    EXPECT_EQ((int)speraxtreadmill::p3MaxRunFrame(60, p3MaxStatus(0x10, 30, 7)).at(6), 7);
    // the status while the belt slows down after a pause: incline 0, it was 2 before
    const QByteArray paused = QByteArray::fromHex("f518001900000f0000002b00030002003d1c00000083dcfa");
    EXPECT_STREQ(speraxtreadmill::p3MaxRunFrame(2, paused).toHex().constData(), "f50a0015010200be98fa");
}

TEST(SperaxTreadmillTest, P3MaxHasNoRunFrameBeforeTheFirstStatus) {
    EXPECT_TRUE(speraxtreadmill::p3MaxRunFrame(30, QByteArray()).isEmpty());
}
