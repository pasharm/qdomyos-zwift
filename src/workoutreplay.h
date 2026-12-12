#ifndef WORKOUTREPLAY_H
#define WORKOUTREPLAY_H

// personal (T-1009): replay of a recorded FIT workout through the fake bike or rower, so that an
// app on the virtual device (Zwift, EXR) records it as a live ride. Beta only, not for upstream.

#include <QString>
#include <QVector>

class WorkoutReplay {
  public:
    enum Kind { KIND_BIKE, KIND_ROWER };

    // one second of the file; -1 – the field is not in the file
    struct Sample {
        double watt = -1;
        double cadence = -1;
        double heart = -1;
        double speed = -1; // km/h
    };

    enum State { INACTIVE, RUNNING, FINISHED_NOW };

    static WorkoutReplay *instance();

    // Reads the file; on success the replay is armed and runs whenever the workout is not paused.
    // error – what to show the user on failure
    bool load(const QString &filePath, QString *error);
    bool active() const { return m_active; }
    Kind kind() const { return m_kind; }
    // replay time and length, seconds
    int durationSec() const;
    int positionSec() const { return int(m_posMs / 1000); }
    QString summary() const { return m_summary; }

    // Advances the replay by elapsedMs (not while paused) and gives the values for the current second.
    // FINISHED_NOW – once, at the end of the file: the device sets its values to zero
    State next(qint64 elapsedMs, bool paused, Sample *out);

    // Stop of the workout: the replay ends
    void stop();
    // true once after a workout that had a replay in it: its own FIT is not uploaded anywhere
    bool takeUsedInSession();

    // pure helpers, tested on their own
    static double rowerSpeedFromWatt(double watt);  // km/h, Concept2: P = 2.80 * v^3
    static double rowerWattFromSpeed(double speed); // speed in km/h
    // seconds of the replay for each record: pauses of the file longer than maxGapSec shrink to 1 s
    static QVector<double> timeline(const QVector<qint64> &timestamps, int maxGapSec = 5);

  private:
    WorkoutReplay() = default;
    QVector<Sample> m_samples;
    QVector<double> m_time;
    qint64 m_posMs = 0;
    int m_cursor = 0;
    bool m_active = false;
    bool m_usedInSession = false;
    Kind m_kind = KIND_BIKE;
    QString m_summary;
};

#endif // WORKOUTREPLAY_H
