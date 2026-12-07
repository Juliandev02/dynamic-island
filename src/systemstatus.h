#pragma once

#include <QDateTime>
#include <QHash>
#include <QObject>
#include <QStringList>
#include <functional>
#include <optional>
#include <qqmlintegration.h>
#include <utility>

class SystemStatus : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

    Q_PROPERTY(int battery MEMBER m_battery NOTIFY changed)
    Q_PROPERTY(bool charging MEMBER m_charging NOTIFY changed)
    // The battery's own status ("Charging", "Discharging", "Full", "Not charging"), and the
    // minutes until full or empty at the current draw; -1 when it can't be told.
    Q_PROPERTY(QString batteryState MEMBER m_batteryState NOTIFY changed)
    Q_PROPERTY(int batteryMinutes MEMBER m_batteryMinutes NOTIFY changed)
    // Live charge/discharge power draw in Watts, or -1 when unknown.
    Q_PROPERTY(double batteryWatts MEMBER m_batteryWatts NOTIFY changed)
    Q_PROPERTY(int volume MEMBER m_volume NOTIFY changed)
    Q_PROPERTY(bool muted MEMBER m_muted NOTIFY changed)
    Q_PROPERTY(bool wifi MEMBER m_wifi NOTIFY changed)
    Q_PROPERTY(bool bluetooth MEMBER m_bluetooth NOTIFY changed)
    Q_PROPERTY(bool dnd MEMBER m_dnd NOTIFY changed)
    Q_PROPERTY(bool keepAwake MEMBER m_keepAwake NOTIFY changed)
    Q_PROPERTY(bool nightColor MEMBER m_nightColor NOTIFY changed)
    // Active power-profiles-daemon profile ("power-saver", "balanced", "performance"), or "" if unavailable.
    Q_PROPERTY(QString powerProfile MEMBER m_powerProfile NOTIFY changed)
    // Screen recording indicator (Spectacle D-Bus + dedicated Wayland screen recorders).
    Q_PROPERTY(bool screenRecording MEMBER m_screenRecording NOTIFY changed)
    Q_PROPERTY(QString screenRecorder MEMBER m_screenRecorder NOTIFY changed)
    // Thermal & load readings from /sys and /proc; -1 when unavailable.
    Q_PROPERTY(int cpuTemp MEMBER m_cpuTemp NOTIFY changed)
    Q_PROPERTY(int cpuLoad MEMBER m_cpuLoad NOTIFY changed)
    Q_PROPERTY(int ramPercent MEMBER m_ramPercent NOTIFY changed)
    Q_PROPERTY(bool editMode MEMBER m_editMode NOTIFY changed)
    // No keyboard or pointer input for a minute; the idle animation pauses.
    Q_PROPERTY(bool userIdle MEMBER m_userIdle NOTIFY changed)

public:
    explicit SystemStatus(QObject *parent = nullptr);
    ~SystemStatus() override;

    static std::optional<std::pair<int, bool>> parseWpctlVolume(const QString &output);
    static bool parseNmcliRadio(const QString &output);
    static bool parseBluetoothPowered(const QString &output);
    static int parseMemInfo(const QString &content);
    static std::optional<std::pair<quint64, quint64>> parseCpuStat(const QString &content);
    static std::pair<int, bool> parseBattery(const QString &capacity, const QString &status);
    // Minutes to full (charging) or to empty (discharging) from sysfs readings: energy in µWh and
    // power in µW, or charge in µAh and current in µA. -1 when idle, full or unknown.
    static int minutesLeft(const QString &status, qint64 now, qint64 full, qint64 rate);
    // Plugged in: any charger (Mains or USB power supply) online. supplies: {type, online} for
    // each power supply. Without any charger listed, the battery's status decides.
    static bool pluggedIn(const QList<std::pair<QString, bool>> &supplies, const QString &batteryStatus);
    // Whether a UPower property change is about the charger or charging, not routine readings.
    static bool isChargerChange(const QVariantMap &changed);
    // Extracts the new ActiveProfile from a PowerProfiles PropertiesChanged map, or "" if absent.
    static QString parsePowerProfileChange(const QVariantMap &changed);
    static bool dndUntilActive(const QString &until, const QDateTime &now);
    // ownDnd: the island's button; trayDnd: Plasma's tray switch; inhibited: holds from apps,
    // including Plasma's own while a full-screen app is active, which ignoreHolds looks past.
    static bool silenced(bool ownDnd, bool trayDnd, bool inhibited, bool ignoreHolds);

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void refreshBattery() { readBattery(); }
    // Plasma announces no change to its edit mode, so it has to be asked.
    Q_INVOKABLE void refreshEditMode();
    // Reads do-not-disturb now; notifications arrive between panel opens. Over a full-screen app
    // pass ignoreHolds: Plasma then holds every notification, and the island filters its own.
    Q_INVOKABLE bool dndActive(bool ignoreHolds = false)
    {
        readDnd();
        return silenced(m_dndCookie, m_trayDnd, m_inhibited, ignoreHolds);
    }
    Q_INVOKABLE void toggleMute();
    Q_INVOKABLE void changeVolume(int deltaPercent);
    Q_INVOKABLE void setWifi(bool on);
    Q_INVOKABLE void setBluetooth(bool on);
    Q_INVOKABLE void setDnd(bool on);
    Q_INVOKABLE void setKeepAwake(bool on);
    Q_INVOKABLE void toggleNightColor();
    Q_INVOKABLE void cyclePowerProfile();
    Q_INVOKABLE void refreshRecording();
    Q_INVOKABLE void refreshLoad();
    Q_INVOKABLE void screenshot();
    Q_INVOKABLE void lock();
    // KWin's picker: the next click anywhere on screen; Escape cancels and nothing is sent.
    Q_INVOKABLE void pickColor();

Q_SIGNALS:
    void changed();
    void aboutToScreenshot();
    void brightnessChanged(int percent);
    void powerProfileChanged(const QString &profile);
    void colorPicked(const QString &hex);

private Q_SLOTS:
    // UPower saw a charger or battery change: read the battery now.
    void onPowerChanged(const QString &interface, const QVariantMap &changed, const QStringList &invalidated);
    void onBrightnessChanged(const QString &display, int value, const QString &sourceClient, const QString &sourceContext);
    void onPowerProfilePropertiesChanged(const QString &interface, const QVariantMap &changed, const QStringList &invalidated);
    void onKdePowerProfileChanged(const QString &profile);

private:
    void applyPowerProfile(const QString &profile, bool announce);
    void run(const QString &program, const QStringList &args, std::function<void(const QString &)> done = {});
    void readBattery();
    void readDnd();
    void readKeepAwake();
    void readWifi();
    void readBluetooth();
    void readNightColor();
    void readPowerProfile();
    QString batteryDir();
    QString tempFile();

    int m_battery = -1;
    bool m_charging = false;
    QString m_batteryState;
    int m_batteryMinutes = -1;
    double m_batteryWatts = -1.0;
    int m_volume = 0;
    bool m_muted = false;
    bool m_wifi = false;
    bool m_bluetooth = false;
    bool m_dnd = false;
    bool m_trayDnd = false;
    bool m_inhibited = false;
    bool m_keepAwake = false;
    bool m_nightColor = false;
    uint m_nightColorCookie = 0;
    QString m_powerProfile;
    bool m_screenRecording = false;
    QString m_screenRecorder;
    int m_cpuTemp = -1;
    int m_cpuLoad = -1;
    int m_ramPercent = -1;
    quint64 m_prevCpuBusy = 0;
    quint64 m_prevCpuTotal = 0;
    bool m_hasPrevCpu = false;
    QString m_tempFile;
    bool m_tempProbed = false;
    bool m_editMode = false;
    bool m_userIdle = false;
    uint m_dndCookie = 0;
    uint m_awakeCookie = 0;
    QString m_batteryDir;
    bool m_batteryProbed = false;
    QHash<QString, int> m_maxBrightness;
};
