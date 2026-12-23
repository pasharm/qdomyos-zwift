#pragma once

#include <gtest/gtest.h>
#include <QByteArray>

#include "devices/trxappgateusbbike/trxappgateusbbike.h"

// Captured from a PASYOU-0526 (discussion 4866): pedalling, then stopped.
TEST(TrxAppGateUsBikeFramesTest, PasyouCompactFrameCarriesTheCadence) {
    const QByteArray slow = QByteArray::fromHex("f0b200c800000000002b000000000000000095");
    const QByteArray fast = QByteArray::fromHex("f0b200c80000000000390000000000000000a3");
    const QByteArray stopped = QByteArray::fromHex("f0b200c800000000000000000000000000006a");

    ASSERT_TRUE(trxappgateusbbike::isCompactFrame(slow));
    ASSERT_TRUE(trxappgateusbbike::isCompactFrame(fast));
    ASSERT_TRUE(trxappgateusbbike::isCompactFrame(stopped));
    EXPECT_EQ(trxappgateusbbike::GetCompactCadenceFromPacket(slow), 43);
    EXPECT_EQ(trxappgateusbbike::GetCompactCadenceFromPacket(fast), 57);
    EXPECT_EQ(trxappgateusbbike::GetCompactCadenceFromPacket(stopped), 0);
}

TEST(TrxAppGateUsBikeFramesTest, OtherFramesAreNotCompact) {
    // the checksum of a captured frame changed by one
    EXPECT_FALSE(trxappgateusbbike::isCompactFrame(QByteArray::fromHex("f0b200c800000000002b000000000000000096")));
    // cut short
    EXPECT_FALSE(trxappgateusbbike::isCompactFrame(QByteArray::fromHex("f0b200c800000000002b0000000000000000")));
    // answers of the same console to the init
    EXPECT_FALSE(trxappgateusbbike::isCompactFrame(QByteArray::fromHex("f0b100c80750c0")));
    EXPECT_FALSE(trxappgateusbbike::isCompactFrame(QByteArray()));
    // the common 21-byte frame, captured from ICONSOLE+0003 (issue 4119)
    EXPECT_FALSE(trxappgateusbbike::isCompactFrame(QByteArray::fromHex("f0b22301013c036001500105010a02150b3d06022f")));
}

// Two frames in a row from the same ICONSOLE+0003 log: 0:59 is followed by 1:00.
TEST(TrxAppGateUsBikeFramesTest, ElapsedIsMinutesThenSeconds) {
    EXPECT_EQ(trxappgateusbbike::GetElapsedFromPacket(QByteArray::fromHex("f0b22301013c036001500105010a02150b3d06022f")), 59);
    EXPECT_EQ(trxappgateusbbike::GetElapsedFromPacket(QByteArray::fromHex("f0b223010201036001500105010b02150b3d0602f6")), 60);
}
