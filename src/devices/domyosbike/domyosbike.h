#ifndef DOMYOSBIKE_H
#define DOMYOSBIKE_H

#include <QBluetoothDeviceDiscoveryAgent>
#include <QtBluetooth/qlowenergyadvertisingdata.h>
#include <QtBluetooth/qlowenergyadvertisingparameters.h>
#include <QtBluetooth/qlowenergycharacteristic.h>
#include <QtBluetooth/qlowenergycharacteristicdata.h>
#include <QtBluetooth/qlowenergycontroller.h>
#include <QtBluetooth/qlowenergydescriptordata.h>
#include <QtBluetooth/qlowenergyservice.h>
#include <QtBluetooth/qlowenergyservicedata.h>
#include <QtCore/qbytearray.h>

#ifndef Q_OS_ANDROID
#include <QtCore/qcoreapplication.h>
#else
#include <QtGui/qguiapplication.h>
#endif
#include <QtCore/qlist.h>
#include <QtCore/qmutex.h>
#include <QtCore/qqueue.h>
#include <QtCore/qscopedpointer.h>
#include <QtCore/qtimer.h>

#include <QDateTime>
#include <QObject>
#include <QString>

#include "devices/bike.h"
#include "virtualdevices/virtualbike.h"

#ifdef Q_OS_IOS
#include "ios/lockscreen.h"
#endif

class domyosbike : public bike {
    Q_OBJECT
  public:
    domyosbike(bool noWriteResistance = false, bool noHeartService = false, bool testResistance = false,
               int8_t bikeResistanceOffset = 4, double bikeResistanceGain = 1.0);
    resistance_t resistanceFromPowerRequest(uint16_t power) override;
    resistance_t pelotonToBikeResistance(int pelotonResistance) override;
    resistance_t maxResistance() override { return max_resistance; }
    ~domyosbike() override;
    bool connected() override;

  private:
    struct WriteRequest {
        QByteArray data;
        QString info;
        bool disable_log;
        bool wait_for_response;
    };

    double GetSpeedFromPacket(const QByteArray &packet);
    double GetInclinationFromPacket(QByteArray packet);
    double GetKcalFromPacket(const QByteArray &packet);
    double GetDistanceFromPacket(const QByteArray &packet);
    uint16_t wattsFromResistance(double resistance);
    void forceResistance(resistance_t requestResistance);
    void updateDisplay(uint16_t elapsed);
    void btinit_changyow(bool startTape);
    void btinit_telink(bool startTape);
    void writeCharacteristic(uint8_t *data, uint8_t data_len, const QString &info, bool disable_log = false,
                             bool wait_for_response = false);
    void writeCharacteristicBlocking(uint8_t *data, uint8_t data_len, const QString &info, bool disable_log = false,
                                     bool wait_for_response = false);
    void processWriteQueue();
    void startDiscover();
    uint16_t watts() override;

    const resistance_t max_resistance = 15;
    QTimer *refresh;
    uint8_t firstVirtual = 0;
    uint8_t firstStateChanged = 0;

    QLowEnergyService *gattCommunicationChannelService = nullptr;
    QLowEnergyCharacteristic gattWriteCharacteristic;
    QLowEnergyCharacteristic gattNotifyCharacteristic;

    volatile bool incompletePackets = false;
    bool initDone = false;
    bool initRequest = false;
    bool initPacketRecv = false;
    bool noWriteResistance = false;
    bool noHeartService = false;
    bool testResistance = false;
    int8_t bikeResistanceOffset = 4;
    double bikeResistanceGain = 1.0;
    bool searchStopped = false;
    uint8_t sec1Update = 0;
    QByteArray lastPacket;

    QQueue<WriteRequest> writeQueue;
    bool isWriting = false;
    bool currentWriteWaitingForResponse = false;
    QTimer *writeTimeoutTimer = nullptr;
    QDateTime lastRefreshCharacteristicChanged = QDateTime::currentDateTime();
    bool firstCharacteristicChanged = true;

    // power reported by the console in bytes 4-5 of the F0 BC frame; consoles without a power
    // reading always send 0 there, so the resistance/cadence formula is used until one is non-zero
    uint16_t consolePower = 0;
    bool consolePowerAvailable = false;
    // ERG with the console power (resistanceFromPowerRequest): F0 BC frames received and since the console level
    // changed; the last step (request, level, frame) and the level it left with its power, cadence and frame
    int consoleFrames = 0;
    int consoleLevelFrames = 0;
    double consoleLastLevel = -1;
    resistance_t ergStepRequest = -1;
    double ergStepLevel = -1;
    int ergStepFrame = 0;
    double ergPreviousLevel = -1;
    uint16_t ergPreviousPower = 0;
    double ergPreviousCadence = 0;
    int ergPreviousFrame = 0;

    enum _BIKE_TYPE {
        CHANG_YOW,
        TELINK,
    };
    _BIKE_TYPE bike_type = CHANG_YOW;

#ifdef Q_OS_IOS
    lockscreen *h = 0;
#endif

  signals:
    void disconnected();
    void packetReceived();

  public slots:
    void deviceDiscovered(const QBluetoothDeviceInfo &device);
    void searchingStop();

  private slots:

    void characteristicChanged(const QLowEnergyCharacteristic &characteristic, const QByteArray &newValue);
    void characteristicWritten(const QLowEnergyCharacteristic &characteristic, const QByteArray &newValue);
    void descriptorWritten(const QLowEnergyDescriptor &descriptor, const QByteArray &newValue);
    void stateChanged(QLowEnergyService::ServiceState state);
    void controllerStateChanged(QLowEnergyController::ControllerState state);

    void serviceDiscovered(const QBluetoothUuid &gatt);
    void serviceScanDone(void);
    void update();
    void error(QLowEnergyController::Error err);
    void errorService(QLowEnergyService::ServiceError);
};

#endif // DOMYOSBIKE_H
