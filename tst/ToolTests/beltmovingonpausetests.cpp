#include <gtest/gtest.h>

#include "beltmovingonpause.h"

TEST(BeltMovingOnPause, NeedsTheWholeTime) {
    BeltMovingOnPause belt;
    EXPECT_FALSE(belt.moving(8.0, 1000));
    EXPECT_FALSE(belt.moving(8.0, 3999));
    EXPECT_TRUE(belt.moving(8.0, 4000));
}

TEST(BeltMovingOnPause, StartsAtTheMinimumSpeed) {
    BeltMovingOnPause slow;
    BeltMovingOnPause fast;
    for (int second = 0; second <= 60; ++second)
        EXPECT_FALSE(slow.moving(1.9, second * 1000));
    EXPECT_FALSE(fast.moving(2.0, 0));
    EXPECT_TRUE(fast.moving(2.0, 3000));
}

// a push, then the belt coasts to a stop: one speed a second
TEST(BeltMovingOnPause, CoastingBeltDoesNotCount) {
    BeltMovingOnPause belt;
    const double speeds[] = {8.0, 5.87, 3.37, 1.43, 0.83, 0.0, 0.0};
    std::int64_t now = 0;
    for (double speed : speeds) {
        EXPECT_FALSE(belt.moving(speed, now));
        now += 1000;
    }
}

TEST(BeltMovingOnPause, SlowingDownStartsTheTimeAgain) {
    BeltMovingOnPause belt;
    EXPECT_FALSE(belt.moving(8.0, 0));
    EXPECT_FALSE(belt.moving(8.0, 2000));
    EXPECT_FALSE(belt.moving(1.0, 2500));
    EXPECT_FALSE(belt.moving(8.0, 3000));
    EXPECT_FALSE(belt.moving(8.0, 5999));
    EXPECT_TRUE(belt.moving(8.0, 6000));
}

TEST(BeltMovingOnPause, RemindsOncePerPause) {
    BeltMovingOnPause belt;
    EXPECT_TRUE(belt.takeReminder());
    EXPECT_FALSE(belt.takeReminder());
    // the belt stops and goes again in the same pause
    EXPECT_FALSE(belt.moving(0.0, 0));
    EXPECT_FALSE(belt.takeReminder());
    belt.reset();
    EXPECT_TRUE(belt.takeReminder());
}

TEST(BeltMovingOnPause, AllowedReminderComesAgain) {
    BeltMovingOnPause belt;
    EXPECT_TRUE(belt.takeReminder());
    belt.allowReminder();
    EXPECT_TRUE(belt.takeReminder());
}

TEST(BeltMovingOnPause, NextPauseCountsFromTheStart) {
    BeltMovingOnPause belt;
    EXPECT_FALSE(belt.moving(8.0, 0));
    EXPECT_TRUE(belt.moving(8.0, 3000));
    belt.reset();
    EXPECT_FALSE(belt.moving(8.0, 4000));
    EXPECT_TRUE(belt.moving(8.0, 7000));
}
