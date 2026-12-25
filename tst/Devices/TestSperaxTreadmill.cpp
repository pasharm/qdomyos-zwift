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
