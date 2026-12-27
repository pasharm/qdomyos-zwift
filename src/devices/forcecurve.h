#ifndef FORCECURVE_H
#define FORCECURVE_H

#include <QByteArray>
#include <QVector>

// The force curve of one stroke as the Concept2 PM5 sends it (characteristic CE06003D): several notifications at the
// end of the drive, together the force on the handle over the time of the drive.
//   byte 0: the number of notifications of the curve (high nibble), the number of points in this one (low nibble)
//   byte 1: the number of this notification, from 0
//   then the points, 16 bits each, little endian, in pounds-force
class ForceCurveReader {
  public:
    // Takes one notification. True when it completes a curve: then points() has it, in newtons. A notification that is
    // damaged or out of turn drops the curve: the next one starts with the number 0
    bool add(const QByteArray &packet) {
        const int size = packet.size();
        const int total = size > 0 ? (static_cast<quint8>(packet.at(0)) >> 4) : 0;
        const int count = size > 0 ? (static_cast<quint8>(packet.at(0)) & 0x0F) : 0;
        if (size < 2 || total == 0 || count == 0 || size != 2 + count * 2) {
            drop();
            return false;
        }
        const int number = static_cast<quint8>(packet.at(1));
        if (number == 0) {
            drop();
            m_total = total;
        }
        if (total != m_total || number != m_next || number >= total) {
            drop();
            return false;
        }
        for (int i = 0; i < count; i++) {
            const int raw = static_cast<quint8>(packet.at(2 + i * 2)) | (static_cast<quint8>(packet.at(3 + i * 2)) << 8);
            m_reading.append(raw * 4.4482216);
        }
        m_next++;
        if (m_next < m_total)
            return false;
        const QVector<double> complete = m_reading;
        drop();
        // Too short for a shape: a tug at the handle, not a stroke
        if (complete.size() < 5)
            return false;
        m_points = complete;
        return true;
    }

    // The last complete curve, empty before the first one
    QVector<double> points() const { return m_points; }

    void clear() {
        drop();
        m_points.clear();
    }

  private:
    void drop() {
        m_reading.clear();
        m_total = 0;
        m_next = 0;
    }

    QVector<double> m_reading;
    QVector<double> m_points;
    int m_total = 0;
    int m_next = 0;
};

#endif // FORCECURVE_H
