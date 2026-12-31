#ifndef WORKOUTPROFILE_H
#define WORKOUTPROFILE_H

#include "trainprogram.h"
#include <QList>
#include <cmath>

// The training program as the blocks of a small chart (the Next Rows tile): how long each step takes and how high it is.
// For display only, the program itself is not touched
namespace workoutprofile {

// What the height of the blocks shows, one for the whole program
enum class Metric { None, Power, HeartZone, HeartRate, PelotonResistance, Resistance, Speed, Inclination };

struct Step {
    int firstRow = 0;
    int rows = 1;
    int seconds = 0;
    // The Lap button, a heart rate or a distance without a speed ends the step: its length is not known, even if the row
    // has a duration, and seconds is only its width on the chart
    bool open = false;
    // The target at the start and at the end of the step: they differ in a ramp. NAN: the step has no such target
    double from = NAN;
    double to = NAN;
};

constexpr int openStepSeconds = 60;
// More of them have no room on a tile
constexpr int maxSteps = 200;

inline bool sameTargets(const trainrow &a, const trainrow &b) {
    return a.power == b.power && a.zoneHR == b.zoneHR && a.HRmin == b.HRmin && a.HRmax == b.HRmax &&
           a.requested_peloton_resistance == b.requested_peloton_resistance && a.resistance == b.resistance &&
           a.speed == b.speed && a.inclination == b.inclination && a.cadence == b.cadence;
}

// A row of a second, as in the programs QZ saves of a workout
inline bool isSecond(const trainrow &row) {
    return row.duration == QTime(0, 0, 1) && row.distance == -1 && !trainprogram::isBlockingTransitionRow(row);
}

inline double target(const trainrow &row, Metric metric) {
    switch (metric) {
    case Metric::Power:
        return row.power != -1 ? row.power : NAN;
    case Metric::HeartZone:
        return row.zoneHR != -1 ? row.zoneHR : NAN;
    case Metric::HeartRate:
        return row.HRmin != -1 && row.HRmax != -1 ? (row.HRmin + row.HRmax) / 2.0 : NAN;
    case Metric::PelotonResistance:
        return row.requested_peloton_resistance != -1 ? row.requested_peloton_resistance : NAN;
    case Metric::Resistance:
        return row.resistance != -1 ? row.resistance : NAN;
    case Metric::Speed:
        return row.speed != -1 ? row.speed : NAN;
    case Metric::Inclination:
        return row.inclination != -200 ? row.inclination : NAN;
    case Metric::None:
        break;
    }
    return NAN;
}

// The target most of the time of the program has; of two with the same time the first of the enum
inline Metric mainMetric(const QList<trainrow> &rows) {
    Metric best = Metric::None;
    qint64 most = 0;
    for (Metric metric : {Metric::Power, Metric::HeartZone, Metric::HeartRate, Metric::PelotonResistance,
                          Metric::Resistance, Metric::Speed, Metric::Inclination}) {
        qint64 seconds = 0;
        for (const trainrow &row : rows) {
            if (std::isnan(target(row, metric)))
                continue;
            const int length = trainprogram::previewRowDurationSeconds(row);
            seconds += length > 0 ? length : openStepSeconds;
        }
        if (seconds > most) {
            most = seconds;
            best = metric;
        }
    }
    return best;
}

// The steps as trainprogram::logicalSteps() counts them: a ramp is one, whatever number of rows it is split in; rows of a
// second with the same targets are one too. Empty for what is not a list of steps: a route of a GPX file, a recorded
// workout with new targets every few seconds
inline QList<Step> steps(const QList<trainrow> &rows, Metric metric) {
    QList<Step> list;
    if (rows.isEmpty() || !std::isnan(rows.first().latitude))
        return list;
    for (int i = 0; i < rows.size(); i++) {
        const trainrow &row = rows.at(i);
        const int seconds = trainprogram::previewRowDurationSeconds(row);
        const double value = target(row, metric);
        if (!list.isEmpty() && row.rampElapsed != QTime(0, 0, 0)) {
            Step &ramp = list.last();
            ramp.rows++;
            ramp.seconds += seconds;
            ramp.to = value;
            continue;
        }
        if (i > 0 && isSecond(row) && isSecond(rows.at(i - 1)) && rows.at(i - 1).rampElapsed == QTime(0, 0, 0) &&
            row.rampDuration == QTime(0, 0, 0) && sameTargets(row, rows.at(i - 1))) {
            list.last().rows++;
            list.last().seconds += seconds;
            continue;
        }
        if (list.size() == maxSteps)
            return QList<Step>();
        Step step;
        step.firstRow = i;
        step.open = seconds <= 0 || trainprogram::isBlockingTransitionRow(row);
        step.seconds = seconds > 0 ? seconds : openStepSeconds;
        step.from = step.to = value;
        list.append(step);
    }
    return list;
}

// The step a row belongs to, -1 without one
inline int stepOfRow(const QList<Step> &steps, int row) {
    for (int i = 0; i < steps.size(); i++) {
        if (row >= steps.at(i).firstRow && row < steps.at(i).firstRow + steps.at(i).rows)
            return i;
    }
    return -1;
}

inline int totalSeconds(const QList<Step> &steps) {
    int total = 0;
    for (const Step &step : steps)
        total += step.seconds;
    return total;
}

// The place of the cursor in seconds from the start of the chart. A step that takes longer than its block holds the
// cursor at the end of the block: it never runs into the next step
inline int position(const QList<Step> &steps, int row, int secondsInStep) {
    const int current = stepOfRow(steps, row);
    if (current < 0)
        return 0;
    int before = 0;
    for (int i = 0; i < current; i++)
        before += steps.at(i).seconds;
    return before + qBound(0, secondsInStep, steps.at(current).seconds);
}

} // namespace workoutprofile

#endif // WORKOUTPROFILE_H
