#ifndef BELTMOVINGONPAUSE_H
#define BELTMOVINGONPAUSE_H

#include <cstdint>

// Tells that the belt really moves again while the workout is paused. A belt pushed by hand or by a step coasts
// to a stop within the time below, so it does not count. The caller supplies the speed about once a second and
// monotonic milliseconds.
class BeltMovingOnPause {
  public:
    static constexpr double minimumSpeed = 2.0; // km/h
    static constexpr std::int64_t movingMs = 3000;

    bool moving(double speed, std::int64_t nowMs) {
        if (speed < minimumSpeed) {
            since_ = -1;
            return false;
        }
        if (since_ < 0)
            since_ = nowMs;
        return nowMs - since_ >= movingMs;
    }

    // One reminder per pause, however often the belt stops and goes in it
    bool takeReminder() {
        const bool first = !reminded_;
        reminded_ = true;
        return first;
    }

    void allowReminder() { reminded_ = false; }

    // The pause is over
    void reset() {
        since_ = -1;
        reminded_ = false;
    }

  private:
    std::int64_t since_ = -1;
    bool reminded_ = false;
};

#endif // BELTMOVINGONPAUSE_H
