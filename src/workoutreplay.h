#ifndef WORKOUTREPLAY_H
#define WORKOUTREPLAY_H

// personal (T-1009): replay of a recorded FIT workout through the fake bike or rower, so that an
// app on the virtual device (Zwift, EXR) records it as a live ride. Beta only, not for upstream.

#include <QPair>
#include <QString>
#include <QStringList>
#include <QVector>

class WorkoutReplay {
  public:
    enum Kind { KIND_ANY = -1, KIND_BIKE = 0, KIND_ROWER = 1 };

    // one second of the file; -1 – the field is not in the file
    struct Sample {
        double watt = -1;
        double cadence = -1;
        double heart = -1;
        double speed = -1; // km/h
        // the pulse of the file stops being shown (pause, a record without it, end, stop): the device sets
        // it to zero once, after that the sensors give it
        bool clearHeart = false;
    };

    // FINISHED_NOW – once, at the end of the file; STOPPED_NOW – once, after stop() of a running replay.
    // In both the device sets its values to zero
    enum State { INACTIVE, RUNNING, FINISHED_NOW, STOPPED_NOW };

    static WorkoutReplay *instance();

    // Reads the file; on success the replay is armed and runs whenever the workout is not paused.
    // expected – the kind of the fake device: a file of another kind is refused before anything changes,
    // so a running replay goes on. error – what to show the user on failure
    bool load(const QString &filePath, Kind expected, QString *error);
    bool active() const { return m_active; }
    // the pulse of the file is on the screen now: sensors do not overwrite it. Stays until the device has
    // taken the end of the replay, so a belt value written in between is not zeroed by it
    bool heartFromFile() const { return m_heartShown; }
    // replay time and length, seconds
    int durationSec() const;
    int positionSec() const { return int(m_posMs / 1000); }
    QString summary() const { return m_summary; }

    // Advances the replay by elapsedMs (not while paused) and gives the values for the current second
    State next(qint64 elapsedMs, bool paused, Sample *out);

    // Stop of the workout: the replay ends
    void stop();
    // the current QZ workout had a replay: its own FIT is not uploaded anywhere
    bool usedInSession() const { return m_usedInSession; }
    // a new QZ workout starts: it is a replay one only if a replay is armed
    void newSession() { m_usedInSession = m_active; }

    // pure helpers
    static double rowerSpeedFromWatt(double watt);  // km/h, Concept2: P = 2.80 * v^3
    static double rowerWattFromSpeed(double speed); // speed in km/h
    // seconds of the replay for each record. pauses – [stop, start) timestamps of the timer of the file:
    // a gap inside a pause shrinks to 1 s; without timer events a gap longer than fallbackGapSec does
    static QVector<double> timeline(const QVector<qint64> &timestamps, const QVector<QPair<qint64, qint64>> &pauses,
                                    int fallbackGapSec = 60);

    // A rest of a rowing file without a stop of the timer: the distance does not grow for minRestSec or more of
    // the replay, while the watch keeps writing the same power and stroke rate. Those records get zero power,
    // stroke rate and speed (the pulse stays); a stroke rate above 1.5 × the median of the 30 s before the
    // rest in the first 10 s after it becomes that median. time – replay seconds of each record (timeline()),
    // distances – metres, -1 where the record has none. Returns the records made a rest
    static int markRowingRests(QVector<Sample> &samples, const QVector<double> &time,
                               const QVector<double> &distances, int minRestSec);

  private:
    WorkoutReplay() = default;
    QVector<Sample> m_samples;
    QVector<double> m_time;
    qint64 m_posMs = 0;
    int m_cursor = 0;
    bool m_active = false;
    bool m_stopPending = false;
    bool m_heartShown = false;
    void endHeart(Sample *out) {
        out->clearHeart = m_heartShown;
        m_heartShown = false;
    }
    bool m_usedInSession = false;
    QString m_summary;
};

#endif // WORKOUTREPLAY_H
