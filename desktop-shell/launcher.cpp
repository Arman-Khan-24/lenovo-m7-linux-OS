#include <QFileInfo>
#include <QGuiApplication>
#include <QProcess>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QStandardPaths>
#include <QSurfaceFormat>

class AppLauncher : public QObject {
    Q_OBJECT
public:
    Q_INVOKABLE bool open(const QString &app) {
        const bool wayland = QGuiApplication::platformName().startsWith("wayland");
        QStringList candidates;
        if (app == "files") {
            candidates = wayland ? QStringList{"pcmanfm-qt", "thunar"}
                                 : QStringList{"thunar", "pcmanfm-qt"};
        } else if (app == "terminal") {
            candidates = wayland ? QStringList{"foot", "xfce4-terminal"}
                                 : QStringList{"xfce4-terminal", "xterm"};
        }

        for (const auto &command : candidates) {
            const auto executable = QStandardPaths::findExecutable(command);
            if (executable.isEmpty())
                continue;
            const QStringList arguments = command == "xfce4-terminal"
                ? QStringList{"--disable-server"} : QStringList{};
            auto environment = QProcessEnvironment::systemEnvironment();
            environment.remove("QT_QUICK_BACKEND");
            if (wayland) {
                if (command == "thunar" || command == "xfce4-terminal")
                    environment.insert("GDK_BACKEND", "wayland");
                if (environment.contains("HYBRIS_LD_LIBRARY_PATH"))
                    environment.insert("EGL_PLATFORM", "wayland");
            }
            QProcess process;
            process.setProgram(executable);
            process.setArguments(arguments);
            process.setProcessEnvironment(environment);
            if (process.startDetached())
                return true;
        }
        return false;
    }
};

int main(int argc, char **argv) {
    QSurfaceFormat format;
    format.setRedBufferSize(8);
    format.setGreenBufferSize(8);
    format.setBlueBufferSize(8);
    QSurfaceFormat::setDefaultFormat(format);

    QGuiApplication app(argc, argv);
    if (argc != 2)
        return 2;
    AppLauncher launcher;
    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty("appLauncher", &launcher);
    engine.load(QUrl::fromLocalFile(QFileInfo(argv[1]).absoluteFilePath()));
    return engine.rootObjects().isEmpty() ? 1 : app.exec();
}

#include "launcher.moc"
