#include <gtest/gtest.h>
#include "devices/forcecurve.h"

namespace {
// A stroke on a Concept2 RowErg with a PM5, CE06003D, 27 Dec 2026
const char *const stroke[] = {
    "69 00 02 00 0c 00 0c 00 22 00 27 00 27 00 30 00 30 00 3b 00",
    "69 01 47 00 47 00 4d 00 54 00 54 00 5d 00 6b 00 6b 00 6c 00",
    "69 02 6e 00 6e 00 75 00 7c 00 78 00 78 00 7f 00 82 00 82 00",
    "69 03 82 00 85 00 7d 00 7a 00 81 00 81 00 7f 00 73 00 68 00",
    "69 04 5f 00 54 00 54 00 46 00 37 00 2b 00 23 00 1a 00 11 00",
    "62 05 11 00 06 00"};

// Sends the notifications from first to last, true when one of them completed a curve
bool send(ForceCurveReader &reader, int first, int last) {
    bool complete = false;
    for (int i = first; i <= last; i++)
        complete = reader.add(QByteArray::fromHex(stroke[i])) || complete;
    return complete;
}
}

TEST(ForceCurve, ReadsRecordedStroke) {
    ForceCurveReader reader;
    EXPECT_FALSE(send(reader, 0, 4));
    EXPECT_TRUE(reader.points().isEmpty());
    EXPECT_TRUE(send(reader, 5, 5));
    ASSERT_EQ(47, reader.points().size());
    EXPECT_NEAR(8.9, reader.points().at(0), 0.1);    // 2 lbf
    EXPECT_NEAR(591.6, reader.points().at(28), 0.1); // 133 lbf, the peak
    EXPECT_NEAR(26.7, reader.points().at(46), 0.1);  // 6 lbf
}

TEST(ForceCurve, ReadsHighByte) {
    ForceCurveReader reader;
    EXPECT_TRUE(reader.add(QByteArray::fromHex("15 00 01 00 02 00 2c 01 02 00 01 00")));
    ASSERT_EQ(5, reader.points().size());
    EXPECT_NEAR(1334.5, reader.points().at(2), 0.1); // 300 lbf
}

TEST(ForceCurve, DropsCurveWithLostNotificationAndKeepsTheLastOne) {
    ForceCurveReader reader;
    EXPECT_TRUE(send(reader, 0, 5));
    EXPECT_FALSE(send(reader, 0, 2));
    EXPECT_FALSE(send(reader, 4, 5));
    EXPECT_EQ(47, reader.points().size());
    EXPECT_TRUE(send(reader, 0, 5));
}

TEST(ForceCurve, StartsAgainWhenTheFirstNotificationComesAgain) {
    ForceCurveReader reader;
    EXPECT_FALSE(send(reader, 0, 3));
    EXPECT_TRUE(send(reader, 0, 5));
    EXPECT_EQ(47, reader.points().size());
}

TEST(ForceCurve, IgnoresDamagedAndEmptyNotifications) {
    ForceCurveReader reader;
    EXPECT_FALSE(reader.add(QByteArray()));
    EXPECT_FALSE(reader.add(QByteArray::fromHex("69")));
    EXPECT_FALSE(reader.add(QByteArray::fromHex("00 00")));
    EXPECT_FALSE(reader.add(QByteArray::fromHex("10 00")));
    EXPECT_FALSE(reader.add(QByteArray::fromHex("05 00 01 00 01 00 01 00 01 00 01 00")));
    EXPECT_FALSE(reader.add(QByteArray::fromHex("15 00 01 00 01 00 01 00 01 00 01")));
    // a tug at the handle: too few points
    EXPECT_FALSE(reader.add(QByteArray::fromHex("12 00 01 00 02 00")));
    EXPECT_TRUE(reader.points().isEmpty());
    // the rest of a curve whose start was before the connection
    EXPECT_FALSE(send(reader, 3, 5));
    EXPECT_TRUE(send(reader, 0, 5));
    reader.clear();
    EXPECT_TRUE(reader.points().isEmpty());
}
