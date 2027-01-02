#ifndef TARGETHINT_H
#define TARGETHINT_H

#include <QtGlobal>
#include <cmath>

// How a metric of a tile stands to the target of the training program: on it, or how much is missing or too much. For
// display only
namespace targethint {

enum class State { None, On, Low, High };

// How much either way of the target is still on it, and how much more is next to it: twice as much if not said
struct Room {
    double on;
    double beside;
    Room(double on) : on(on), beside(2 * on) {}
    Room(double on, double beside) : on(on), beside(beside) {}
};

struct Target {
    // on target from low to high, both included
    double low = NAN;
    double high = NAN;
    // the value to come back to: the target itself, NAN for a range - then its nearer end
    double aim = NAN;
    // a value out of the target by more than this is far from it, not only next to it
    double beside = NAN;
    // a value under the target may be far from it. Not the pulse: it follows the effort only after a minute or two
    bool farBelow = true;
    // after a new step a value is not called far for so many seconds: good trainers need 2 - 4 to a new power, slow ones 10 - 15
    int settle = 10;
    bool isValid() const { return !std::isnan(low) && !std::isnan(high); }
};

// 5 % either way, not less than 10 W: a small target would otherwise ask for more than anyone can hold
inline Target power(double watts) {
    const Room room = qMax(10.0, watts * 0.05);
    return watts > 0 ? Target{watts - room.on, watts + room.on, watts, room.beside} : Target();
}

// A rower makes 18 - 36 strokes a minute, where 5 would be another kind of workout: one stroke either way is on target,
// two are next to it
inline Room cadenceRoom(bool strokes) { return strokes ? Room(1, 1) : Room(5); }

inline Target cadence(double rpm, const Room &room) {
    return rpm > 0 ? Target{rpm - room.on, rpm + room.on, rpm, room.beside} : Target();
}

// A range of the program: at least `room` either way of its middle
inline Target range(double low, double high, const Room &room) {
    if (!(low > 0) || !(high >= low))
        return Target();
    const double middle = (low + high) / 2;
    if (high == low)
        return Target{low - room.on, high + room.on, middle, room.beside};
    return Target{qMin(low, middle - room.on), qMax(high, middle + room.on), NAN, room.beside};
}

// An easier step brings the pulse down by about two thirds in the first minute
constexpr int pulseSettle = 60;

// A pulse or a range of it
inline Target pulse(double low, double high) {
    Target target = range(low, high, 3);
    target.farBelow = false;
    target.settle = pulseSettle;
    return target;
}

// A heart rate zone from its first pulse to the first one of the next zone, both may have a fraction; NAN: the last zone, it
// has no upper end
inline Target pulseZone(double from, double next) {
    Target target;
    target.low = std::ceil(from);
    target.high = std::isnan(next) ? 1000 : std::ceil(next) - 1;
    target.beside = 6;
    target.farBelow = false;
    target.settle = pulseSettle;
    return target;
}

inline State stateOf(const Target &target, double value) {
    if (!target.isValid() || std::isnan(value))
        return State::None;
    return value < target.low ? State::Low : value > target.high ? State::High : State::On;
}

// How much to add or to take off, 0 on target
inline double missing(const Target &target, double value) {
    switch (stateOf(target, value)) {
    case State::Low:
        return (std::isnan(target.aim) ? target.low : target.aim) - value;
    case State::High:
        return value - (std::isnan(target.aim) ? target.high : target.aim);
    default:
        return 0;
    }
}

inline bool isFar(const Target &target, double value) {
    if (!target.isValid() || std::isnan(value) || std::isnan(target.beside))
        return false;
    return (target.farBelow && value < target.low - target.beside) || value > target.high + target.beside;
}

// The state of the line around a tile, asked once a second. The target is left only after three seconds out of it, so that the
// line does not blink at its edge: on recordings of bikes and rowers that halves the changes, five seconds add little. All the
// rest shows at once. The text does not wait, it says what the value of this second is (stateOf)
class Tracker {
  public:
    static constexpr int secondsToChange = 3;
    // far from the target shows after so many seconds, and not before the new step has settled
    static constexpr int secondsToFar = 5;
    State next(const Target &target, double value) {
        const State now = stateOf(target, value);
        // a ramp moves its target a little every second: only a step to another one begins anew
        const bool jumped = target.isValid() && m_target.isValid() && stateOf(target, (m_target.low + m_target.high) / 2) != State::On;
        m_stepSeconds = jumped || !m_target.isValid() ? 1 : m_stepSeconds + 1;
        m_target = target;
        m_farSeconds = isFar(target, value) && !jumped ? m_farSeconds + 1 : 0;
        if (m_shown != State::On || now == State::None || now == State::On || jumped || ++m_seconds > secondsToChange) {
            m_shown = now;
            m_seconds = 0;
        }
        return m_shown;
    }
    // Far from the target, not only next to it: for the state next() has just returned
    bool farOff() const { return m_shown != State::On && m_farSeconds > secondsToFar && m_stepSeconds > m_target.settle; }

  private:
    Target m_target;
    State m_shown = State::None;
    // out of the target while it is still shown as met
    int m_seconds = 0;
    int m_farSeconds = 0;
    // since the last new step
    int m_stepSeconds = 0;
};

} // namespace targethint

#endif // TARGETHINT_H
