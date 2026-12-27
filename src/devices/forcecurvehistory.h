#ifndef FORCECURVEHISTORY_H
#define FORCECURVEHISTORY_H

#include <QVector>
#include <algorithm>
#include <cmath>

// The strokes of a workout, to compare the last one with. Every curve has POINTS points from the start to the end of the
// drive, whatever its time was, in newtons. A curve is empty while there is nothing to make it from.
// The averages and the goals are made of the strokes before the last one: it is compared with them
class ForceCurveHistory {
  public:
    static constexpr int POINTS = 51;
    using Curve = QVector<double>;

    // Takes the points of a stroke as the monitor sent them
    void add(const Curve &points) {
        if (points.size() < 5 || mean(points) <= 0)
            return;
        const Curve curve = resampled(smoothed(points));
        m_averageOf5 = averageOf(m_recent);
        m_workoutAverage = m_count > 0 ? scaled(m_sum, 1.0 / m_count) : Curve();
        m_bestShape = averageOf(m_best);
        m_previous = m_last;
        m_last = curve;
        m_highest = std::max(m_highest, *std::max_element(curve.begin(), curve.end()));
        m_peak = *std::max_element(points.begin(), points.end());
        m_fullness = mean(points) / m_peak;

        m_count++;
        if (m_sum.isEmpty())
            m_sum = curve;
        else
            for (int i = 0; i < POINTS; i++)
                m_sum[i] += curve.at(i);
        // The strokes that bring the flywheel up to speed and the uneven ones are no example
        if (m_count > 3 && match(curve, m_averageOf5) >= 80)
            keepBest(curve);
        m_recent.append(curve);
        if (m_recent.size() > 5)
            m_recent.removeFirst();
    }

    void clear() { *this = ForceCurveHistory(); }

    int count() const { return m_count; }
    Curve last() const { return m_last; }
    Curve previous() const { return m_previous; }
    Curve averageOf5() const { return m_averageOf5; }
    Curve workoutAverage() const { return m_workoutAverage; }

    // A smooth arch with its peak at peakAt (0..1 of the time of the drive), as strong as the 5 strokes before.
    // 0.45 is about where the peak of trained rowers was on a stationary Concept2 (Benson 2011, Vinther 2012)
    Curve arch(double peakAt) const {
        if (m_averageOf5.isEmpty() || peakAt <= 0 || peakAt >= 1)
            return Curve();
        const double fall = (1 - peakAt) / peakAt;
        Curve curve;
        for (int i = 0; i < POINTS; i++) {
            const double u = i / (POINTS - 1.0);
            curve.append(u * std::pow(1 - u, fall));
        }
        return scaled(curve, mean(m_averageOf5) / mean(curve));
    }

    // The mean of the 3 strongest strokes, brought to the strength of the 5 strokes before: after a sprint an easy
    // stroke is compared with its shape and not with its force
    Curve best() const {
        if (m_bestShape.isEmpty() || m_averageOf5.isEmpty())
            return Curve();
        return scaled(m_bestShape, mean(m_averageOf5) / mean(m_bestShape));
    }

    // The highest force of the last stroke, in newtons, as sent
    double peak() const { return m_peak; }
    // The highest point of all the curves of the workout, for one scale of its strokes
    double highest() const { return m_highest; }
    // The average force of the last stroke divided by its peak
    double fullness() const { return m_fullness; }
    // Where the last stroke has its peak, 0..1 of the time of the drive
    double peakAt() const {
        if (m_last.isEmpty())
            return 0;
        return (std::max_element(m_last.begin(), m_last.end()) - m_last.begin()) / (POINTS - 1.0);
    }

    // How much of the goal the curve follows, 0..100; -1 without one of them
    static double match(const Curve &curve, const Curve &goal) {
        if (curve.size() != POINTS || goal.size() != POINTS || mean(goal) <= 0)
            return -1;
        double difference = 0;
        for (int i = 0; i < POINTS; i++)
            difference += std::fabs(curve.at(i) - goal.at(i));
        return std::max(0.0, 100 * (1 - difference / (mean(goal) * POINTS)));
    }

  private:
    static double mean(const Curve &curve) {
        double sum = 0;
        for (double value : curve)
            sum += value;
        return curve.isEmpty() ? 0 : sum / curve.size();
    }

    static Curve scaled(const Curve &curve, double by) {
        Curve out;
        for (double value : curve)
            out.append(value * by);
        return out;
    }

    static Curve averageOf(const QVector<Curve> &curves) {
        if (curves.isEmpty())
            return Curve();
        Curve sum = curves.at(0);
        for (int k = 1; k < curves.size(); k++)
            for (int i = 0; i < POINTS; i++)
                sum[i] += curves.at(k).at(i);
        return scaled(sum, 1.0 / curves.size());
    }

    // The PM5 repeats some of its samples: the steps of them are not in the stroke. The mean of 3 neighbours, twice
    static Curve smoothed(Curve curve) {
        for (int pass = 0; pass < 2; pass++) {
            Curve out;
            for (int i = 0; i < curve.size(); i++) {
                double sum = 0;
                int n = 0;
                for (int k = std::max(0, i - 1); k <= std::min(int(curve.size()) - 1, i + 1); k++, n++)
                    sum += curve.at(k);
                out.append(sum / n);
            }
            curve = out;
        }
        return curve;
    }

    static Curve resampled(const Curve &curve) {
        Curve out;
        for (int i = 0; i < POINTS; i++) {
            const double x = i * (curve.size() - 1) / (POINTS - 1.0);
            const int k = std::min(int(x), int(curve.size()) - 2);
            out.append(curve.at(k) + (curve.at(k + 1) - curve.at(k)) * (x - k));
        }
        return out;
    }

    void keepBest(const Curve &curve) {
        m_best.append(curve);
        if (m_best.size() <= 3)
            return;
        int weakest = 0;
        for (int i = 1; i < m_best.size(); i++)
            if (mean(m_best.at(i)) < mean(m_best.at(weakest)))
                weakest = i;
        m_best.remove(weakest);
    }

    int m_count = 0;
    double m_peak = 0;
    double m_highest = 0;
    double m_fullness = 0;
    Curve m_last, m_previous, m_averageOf5, m_workoutAverage, m_bestShape;
    Curve m_sum;
    QVector<Curve> m_recent, m_best;
};

#endif // FORCECURVEHISTORY_H
