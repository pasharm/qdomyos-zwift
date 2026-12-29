#include <gtest/gtest.h>

#include "devices/fitplusbike/fitplusbike.h"

// FitShow bikes with the Virtufit Etappe layout: QZ enables "Virtufit Etappe 2.0 Bike" on their data frame.

namespace {

bool detected(const char *hex) { return fitplusbike::isVirtufitLayoutFrame(QByteArray::fromHex(hex)); }

} // namespace

// from the debug logs of an FS-495B40
TEST(FitPlusBikeVirtufitLayout, RunningWorkout) {
    // the pedals are still
    EXPECT_TRUE(detected("02420200000a000000000000004a03"));
    // riding
    EXPECT_TRUE(detected("02420270030b14000082000000ae03"));
    EXPECT_TRUE(detected("0242028c0a0a3d0000720100008203"));
}

TEST(FitPlusBikeVirtufitLayout, OtherFrames) {
    // the same bike: the counters and the stopped workout
    EXPECT_FALSE(detected("02430100000000000000004203"));
    EXPECT_FALSE(detected("0242004203"));
    // made up: 15 bytes with another status or command, and 14 bytes, the length the default layout reads
    EXPECT_FALSE(detected("02420100000a000000000000004903"));
    EXPECT_FALSE(detected("02430200000a000000000000004b03"));
    EXPECT_FALSE(detected("02420200000a0000000000004a03"));
    EXPECT_FALSE(detected(""));
}
