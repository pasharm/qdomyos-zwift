#pragma once

#include <gtest/gtest.h>

#include "devices/soleelliptical/soleelliptical.h"

TEST(SoleEllipticalUserDataTest, SendsPoundsByDefault) {
    // weights from the QZ logs of issue 1595 and 1120: 88 kg -> 0xc2, 90 kg -> 0xc6
    EXPECT_EQ(soleelliptical::userDataWeight(88.0, false), 0xc2);
    EXPECT_EQ(soleelliptical::userDataWeight(90.0, false), 0xc6);
    EXPECT_EQ(soleelliptical::userDataWeight(81.0, false), 178);
}

TEST(SoleEllipticalUserDataTest, SendsKgWhenTheConsoleIsInKg) {
    EXPECT_EQ(soleelliptical::userDataWeight(81.0, true), 81);
    EXPECT_EQ(soleelliptical::userDataWeight(75.5, true), 75);
}

TEST(SoleEllipticalUserDataTest, ClampsToOneByte) {
    // 117 kg = 257.9 lb: one byte overflowed before the clamp
    EXPECT_EQ(soleelliptical::userDataWeight(117.0, false), 255);
    EXPECT_EQ(soleelliptical::userDataWeight(150.0, false), 255);
    EXPECT_EQ(soleelliptical::userDataWeight(300.0, true), 255);
    EXPECT_EQ(soleelliptical::userDataWeight(-1.0, true), 0);
}
