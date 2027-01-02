#include <gtest/gtest.h>

#include "homeform.h"
#include "targethint.h"

// Whether a tile is on the target of the training program and how much is missing (targethint.h), and its texts

using targethint::State;

TEST(TargetHint, PowerHasFivePercent) {
    const targethint::Target target = targethint::power(265);
    EXPECT_EQ(State::On, targethint::stateOf(target, 265));
    EXPECT_EQ(State::On, targethint::stateOf(target, 252));
    EXPECT_EQ(State::Low, targethint::stateOf(target, 251));
    EXPECT_EQ(State::On, targethint::stateOf(target, 278));
    EXPECT_EQ(State::High, targethint::stateOf(target, 279));
    EXPECT_DOUBLE_EQ(29, targethint::missing(target, 236));
    EXPECT_DOUBLE_EQ(35, targethint::missing(target, 300));
    EXPECT_DOUBLE_EQ(0, targethint::missing(target, 260));
}

TEST(TargetHint, ASmallPowerHasTenWatts) {
    EXPECT_EQ(State::On, targethint::stateOf(targethint::power(100), 90));
    EXPECT_EQ(State::Low, targethint::stateOf(targethint::power(100), 89));
    EXPECT_EQ(State::None, targethint::stateOf(targethint::power(-1), 89));
    EXPECT_EQ(State::None, targethint::stateOf(targethint::power(0), 0));
}

TEST(TargetHint, ARangeGoesToItsNearerEnd) {
    const targethint::Target target = targethint::range(120, 139, 3);
    EXPECT_EQ(State::On, targethint::stateOf(target, 120));
    EXPECT_EQ(State::On, targethint::stateOf(target, 139));
    EXPECT_DOUBLE_EQ(5, targethint::missing(target, 115));
    EXPECT_DOUBLE_EQ(6, targethint::missing(target, 145));
}

TEST(TargetHint, ANarrowRangeGetsRoom) {
    EXPECT_EQ(State::On, targethint::stateOf(targethint::range(140, 140, 3), 143));
    EXPECT_EQ(State::High, targethint::stateOf(targethint::range(140, 140, 3), 144));
    EXPECT_DOUBLE_EQ(4, targethint::missing(targethint::range(140, 140, 3), 144));
    EXPECT_EQ(State::On, targethint::stateOf(targethint::range(140, 142, 3), 138));
    EXPECT_FALSE(targethint::range(-1, -1, 3).isValid());
    EXPECT_FALSE(targethint::range(150, 140, 3).isValid());
}

TEST(TargetHint, TheTargetIsLeftAfterThreeSeconds) {
    targethint::Tracker tracker;
    const targethint::Target target = targethint::power(200);
    EXPECT_EQ(State::Low, tracker.next(target, 150)); // the first one at once
    EXPECT_EQ(State::On, tracker.next(target, 200)); // the target too
    // a second out of it and back
    EXPECT_EQ(State::On, tracker.next(target, 230));
    EXPECT_EQ(State::On, tracker.next(target, 200));
    for (int i = 0; i < 3; i++)
        EXPECT_EQ(State::On, tracker.next(target, 230)) << i;
    EXPECT_EQ(State::High, tracker.next(target, 230));
    // the end of the target and a lost value at once
    EXPECT_EQ(State::None, tracker.next(targethint::Target(), 230));
    EXPECT_EQ(State::On, tracker.next(target, 200));
    EXPECT_EQ(State::None, tracker.next(target, std::nan("")));
}

TEST(TargetHint, TheOtherSideShowsAtOnce) {
    targethint::Tracker tracker;
    const targethint::Target target = targethint::power(200);
    EXPECT_EQ(State::High, tracker.next(target, 230));
    EXPECT_EQ(State::Low, tracker.next(target, 186));
    EXPECT_EQ(State::On, tracker.next(target, 192));
    // out of it on both sides: the seconds go on
    EXPECT_EQ(State::On, tracker.next(target, 185));
    EXPECT_EQ(State::On, tracker.next(target, 220));
    EXPECT_EQ(State::On, tracker.next(target, 186));
    EXPECT_EQ(State::High, tracker.next(target, 220));
}

TEST(TargetHint, ANewStepShowsAtOnceARampDoesNot) {
    targethint::Tracker tracker;
    EXPECT_EQ(State::On, tracker.next(targethint::power(150), 150));
    EXPECT_EQ(State::Low, tracker.next(targethint::power(265), 150));
    // a ramp from there: 3 W a second, the power stays behind it
    targethint::Tracker ramp;
    EXPECT_EQ(State::On, ramp.next(targethint::power(100), 95));
    EXPECT_EQ(State::On, ramp.next(targethint::power(103), 95));
    EXPECT_EQ(State::On, ramp.next(targethint::power(106), 95)); // low since this second
    EXPECT_EQ(State::On, ramp.next(targethint::power(109), 95));
    EXPECT_EQ(State::On, ramp.next(targethint::power(112), 95));
    EXPECT_EQ(State::Low, ramp.next(targethint::power(115), 95));
}

// "17 W more" under a value above the target would be wrong: the text fits the value of every second, while the line may be
// on target for three seconds more
TEST(TargetHintTile, TheTextFitsTheValueOfEverySecond) {
    targethint::Tracker tracker;
    const targethint::Target target = targethint::power(150);
    const QString w = QStringLiteral("%1 W");
    int more = 0, less = 0, held = 0;
    for (double value : {133., 161., 158., 133., 134., 133., 133., 150., 161., 162., 163., 164., 139., 140., 165.}) {
        const State line = tracker.next(target, value);
        const State state = targethint::stateOf(target, value);
        const double missing = targethint::missing(target, value);
        const QVariantMap hint = homeform::targetHintMap(state, line, tracker.farOff(), missing, w, QStringLiteral("150 W"));
        const QString spoken = hint.value(QStringLiteral("spoken")).toString();
        EXPECT_EQ(line == State::On, hint.value(QStringLiteral("state")).toString() == QStringLiteral("on")) << value;
        // the colour of the text goes by it, not by the line (targetTextInk)
        EXPECT_EQ(state != State::On, hint.contains(QStringLiteral("far"))) << value;
        held += line == State::On && state != State::On;
        if (state == State::Low) {
            more++;
            EXPECT_LT(value, target.low);
            EXPECT_EQ(QStringLiteral("%1 W more").arg(150 - value), spoken);
        } else if (state == State::High) {
            less++;
            EXPECT_GT(value, target.high);
            EXPECT_EQ(QStringLiteral("%1 W less").arg(value - 150), spoken);
        } else {
            EXPECT_EQ(State::On, state);
            EXPECT_EQ(QStringLiteral("On target, 150 W"), spoken);
        }
    }
    EXPECT_EQ(6, more);
    EXPECT_EQ(6, less);
    EXPECT_EQ(7, held);
}

TEST(TargetHint, TheStrokesOfARowerHaveLessRoom) {
    const targethint::Target strokes = targethint::cadence(24, targethint::cadenceRoom(true)); // 23 - 25
    EXPECT_EQ(State::On, targethint::stateOf(strokes, 23));
    EXPECT_EQ(State::Low, targethint::stateOf(strokes, 22));
    EXPECT_EQ(State::On, targethint::stateOf(strokes, 25));
    EXPECT_EQ(State::High, targethint::stateOf(strokes, 26));
    EXPECT_FALSE(targethint::isFar(strokes, 22));
    EXPECT_TRUE(targethint::isFar(strokes, 21));
    EXPECT_FALSE(targethint::isFar(strokes, 26));
    EXPECT_TRUE(targethint::isFar(strokes, 27));
    // a range of the program: its own ends
    const targethint::Target pair = targethint::range(22, 24, targethint::cadenceRoom(true));
    EXPECT_EQ(State::On, targethint::stateOf(pair, 22));
    EXPECT_EQ(State::Low, targethint::stateOf(pair, 21));
    EXPECT_TRUE(targethint::isFar(pair, 20));
    // a bike keeps five
    EXPECT_EQ(State::On, targethint::stateOf(targethint::cadence(24, targethint::cadenceRoom(false)), 19));
}

TEST(TargetHint, FarIsMoreThanTwoRoomsOut) {
    const targethint::Target target = targethint::power(200); // 190 - 210, room 10
    EXPECT_FALSE(targethint::isFar(target, 170));
    EXPECT_TRUE(targethint::isFar(target, 169));
    EXPECT_FALSE(targethint::isFar(target, 230));
    EXPECT_TRUE(targethint::isFar(target, 231));
    EXPECT_FALSE(targethint::isFar(target, std::nan("")));
    EXPECT_FALSE(targethint::isFar(targethint::Target(), 100));
    EXPECT_TRUE(targethint::isFar(targethint::cadence(80, 5), 64));
    EXPECT_FALSE(targethint::isFar(targethint::cadence(80, 5), 65));
    // the pulse under its target is on its way there
    const targethint::Target pulse = targethint::pulse(130, 140);
    EXPECT_FALSE(targethint::isFar(pulse, 90));
    EXPECT_FALSE(targethint::isFar(pulse, 146));
    EXPECT_TRUE(targethint::isFar(pulse, 147));
}

TEST(TargetHint, AHeartRateZoneEndsBeforeTheNextOne) {
    const targethint::Target zone = targethint::pulseZone(129.2, 147.6); // 130 - 147
    EXPECT_EQ(State::Low, targethint::stateOf(zone, 129));
    EXPECT_EQ(State::On, targethint::stateOf(zone, 130));
    EXPECT_EQ(State::On, targethint::stateOf(zone, 147));
    EXPECT_EQ(State::High, targethint::stateOf(zone, 148));
    EXPECT_FALSE(targethint::isFar(zone, 153));
    EXPECT_TRUE(targethint::isFar(zone, 154));
    EXPECT_FALSE(targethint::isFar(zone, 80));
    // a limit without a fraction is the first pulse of the next zone
    EXPECT_EQ(State::High, targethint::stateOf(targethint::pulseZone(130, 148), 148));
    const targethint::Target last = targethint::pulseZone(167, std::nan(""));
    EXPECT_EQ(State::On, targethint::stateOf(last, 210));
    EXPECT_DOUBLE_EQ(7, targethint::missing(last, 160));
}

TEST(TargetHint, FarShowsAfterFiveSeconds) {
    targethint::Tracker tracker;
    const targethint::Target target = targethint::power(200);
    for (int i = 0; i < 10; i++)
        tracker.next(target, 180);
    for (int i = 0; i < 5; i++) {
        EXPECT_EQ(State::Low, tracker.next(target, 100));
        EXPECT_FALSE(tracker.farOff()) << i;
    }
    EXPECT_EQ(State::Low, tracker.next(target, 100));
    EXPECT_TRUE(tracker.farOff());
    // nearer and on target at once
    EXPECT_EQ(State::Low, tracker.next(target, 180));
    EXPECT_FALSE(tracker.farOff());
    // another step begins anew
    for (int i = 0; i < 6; i++)
        tracker.next(target, 100);
    EXPECT_TRUE(tracker.farOff());
    EXPECT_EQ(State::Low, tracker.next(targethint::power(300), 100));
    EXPECT_FALSE(tracker.farOff());
    // a new step has ten seconds to settle, although it is far all the time
    for (int i = 1; i < 10; i++) {
        tracker.next(targethint::power(300), 100);
        EXPECT_FALSE(tracker.farOff()) << i;
    }
    tracker.next(targethint::power(300), 100);
    EXPECT_TRUE(tracker.farOff());
    // never while the target is still shown as met
    targethint::Tracker met;
    met.next(target, 200);
    for (int i = 0; i < 3; i++) {
        EXPECT_EQ(State::On, met.next(target, 100));
        EXPECT_FALSE(met.farOff()) << i;
    }
}

// The pulse goes down slowly: an easier step is not red for its first minute, also the first step of a program
TEST(TargetHint, ThePulseHasAMinuteToSettle) {
    targethint::Tracker tracker;
    tracker.next(targethint::pulse(150, 160), 155);
    for (int i = 0; i < 60; i++) {
        EXPECT_EQ(State::High, tracker.next(targethint::pulse(110, 120), 150));
        EXPECT_FALSE(tracker.farOff()) << i;
    }
    tracker.next(targethint::pulse(110, 120), 150);
    EXPECT_TRUE(tracker.farOff());
    targethint::Tracker first;
    for (int i = 0; i < 60; i++)
        first.next(targethint::pulseZone(110, 120), 150);
    EXPECT_FALSE(first.farOff());
    first.next(targethint::pulseZone(110, 120), 150);
    EXPECT_TRUE(first.farOff());
}

TEST(TargetHintTile, Texts) {
    const QVariantMap on = homeform::targetHintMap(State::On, State::On, false, 0, QStringLiteral("%1 W"), QStringLiteral("265 W"));
    EXPECT_EQ(QStringLiteral("on"), on.value("state").toString());
    EXPECT_EQ(QStringLiteral("On target \u00b7 265 W"), on.value("line").toString());
    EXPECT_EQ(QStringLiteral("265 W"), on.value("maximum").toString());
    const QVariantMap low = homeform::targetHintMap(State::Low, State::Low, false, 28.6, QStringLiteral("%1 W"), QStringLiteral("265 W"));
    EXPECT_EQ(QStringLiteral("low"), low.value("state").toString());
    EXPECT_EQ(QStringLiteral("\u25b2 29 W more"), low.value("line").toString());
    EXPECT_EQ(QStringLiteral("29 W more"), low.value("spoken").toString());
    const QVariantMap high = homeform::targetHintMap(State::High, State::High, false, 5, QStringLiteral("%1 bpm"), QStringLiteral("Z3"));
    EXPECT_EQ(QStringLiteral("\u25bc 5 bpm less"), high.value("line").toString());
    EXPECT_TRUE(homeform::targetHintMap(State::None, State::None, false, 5, QString(), QString()).isEmpty());
}
