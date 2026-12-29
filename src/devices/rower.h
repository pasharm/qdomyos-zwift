#ifndef ROWER_H
#define ROWER_H

#include "devices/bluetoothdevice.h"
#include "devices/forcecurvehistory.h"
#include <QObject>

class rower : public bluetoothdevice {
    Q_OBJECT

  public:
    rower();
    metric lastRequestedResistance();
    metric lastRequestedPelotonResistance();
    metric lastRequestedCadence();
    metric lastRequestedPower();
    metric lastRequestedSpeed() { return RequestedSpeed; }
    QTime lastRequestedPace();
    virtual QTime lastPace500m();
    metric currentResistance() override;
    resistance_t currentResistanceRequest(bool up) override;
    virtual metric currentStrokesCount();
    virtual metric currentStrokesLength();
    // the time of the recovery divided by the time of the drive; 0 when the rower does not send them
    metric currentStrokesRatio();
    // the usual ratio at the rate of that stroke, from low to high; low is 0 when the rower does not send the ratio
    struct StrokesRatioRange {
        double low = 0;
        double high = 0;
    };
    StrokesRatioRange currentStrokesRatioRange() { return m_strokesRatioRange; }
    static StrokesRatioRange strokesRatioRange(double strokesPerMinute);
    // metres travelled in one stroke; 0 when the rower does not send them
    metric currentStrokesDistance();
    // the force on the handle over the drive of the strokes, in newtons; count() is 0 when the rower does not send it
    const ForceCurveHistory &forceCurves() { return ForceCurves; }
    // a curve has come since the connection; stays true when a workout ends and clears them
    bool sendsForceCurve() { return m_sendsForceCurve; }
    // drag factor of the flywheel; 0 when the rower does not send it
    metric currentDragFactor();
    QTime currentPace() override;
    QTime averagePace() override;
    QTime maxPace() override;
    virtual double requestedSpeed();
    uint8_t fanSpeed() override;
    double currentCrankRevolutions() override;
    uint16_t lastCrankEventTime() override;
    bool connected() override;
    virtual uint16_t watts();
    virtual resistance_t pelotonToBikeResistance(int pelotonResistance);
    virtual resistance_t resistanceFromPowerRequest(uint16_t power);
    BLUETOOTH_TYPE deviceType() override;
    metric pelotonResistance();
    void clearStats() override;
    void setLap() override;
    void setPaused(bool p) override;
    QTime speedToPace(double Speed);
    void setGears(double d);
    double gears();
    static double calculateWattsFromPace(double paceSeconds);

  public slots:
    void changeResistance(resistance_t res) override;
    // moves the level the rower reports by step, e.g. from the heart rate PID
    void changeResistanceByStep(int step);
    virtual void changeCadence(int16_t cad);
    void changePower(int32_t power) override;
    virtual void changeRequestedPelotonResistance(int8_t resistance);
    void cadenceSensor(uint8_t cadence) override;
    void powerSensor(uint16_t power) override;
    virtual void changeSpeed(double speed);

  signals:
    void bikeStarted();
    void resistanceChanged(resistance_t resistance);
    void resistanceRead(resistance_t resistance);
    // forceCurves() has a new stroke
    void forceCurveChanged();

  protected:
    void holdCounters(bool on) override;
    QMap<QString, WorkoutMetric> workoutMetrics() override;
    void workoutResumed(const QMap<QString, metric::State> &state) override;
    metric Resistance;
    metric RequestedResistance;
    metric RequestedPelotonResistance;
    double requestInclination = -100;
    metric RequestedCadence;
    metric RequestedSpeed;
    volatile double requestSpeed = -1;
    metric StrokesLength;
    metric StrokesRatio;
    StrokesRatioRange m_strokesRatioRange;
    metric StrokesDistance;
    metric DragFactor;
    // the points of one stroke as the machine sent them, in newtons
    void addForceCurve(const QVector<double> &points);
    ForceCurveHistory ForceCurves;
    bool m_sendsForceCurve = false;
    metric StrokesCount;
    uint16_t LastCrankEventTime = 0;
    resistance_t requestResistance = -1;
    double CrankRevs = 0;
    double m_gears = 0;
    resistance_t lastRawRequestedResistanceValue = -1;
    double lastRawRequestedResistanceDifficult = 1.0;

    metric m_pelotonResistance;

    class rowerSpeedDistance {
      public:
        rowerSpeedDistance(double distance, double speed) {
            this->distance = distance;
            this->speed = speed;
        }
        double distance;
        double speed;
    };

    QList<rowerSpeedDistance *> speedLast500mValues;
};

#endif // ROWER_H
