#include <cstdio>
#include <QFileInfo>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQuickItem>
#include <QQuickWindow>
#include <QtTest>

static QQuickItem *findVisualItem(QQuickItem *parent, const QString &name)
{
    if (parent->objectName() == name)
        return parent;
    for (auto *child : parent->childItems()) {
        if (auto *found = findVisualItem(child, name))
            return found;
    }
    return nullptr;
}

static bool tap(QQuickWindow *window, const char *name, QTouchDevice *touch = nullptr)
{
    auto *button = findVisualItem(window->contentItem(), QString::fromLatin1(name));
    if (!button || !button->isVisible()) {
        fprintf(stderr, "Missing visible control: %s\n", name);
        return false;
    }
    const auto center = button->mapToScene(QPointF(button->width() / 2, button->height() / 2));
    if (touch) {
        QTest::touchEvent(window, touch).press(0, center.toPoint(), window);
        QTest::touchEvent(window, touch).release(0, center.toPoint(), window);
    } else {
        QTest::mouseClick(window, Qt::LeftButton, Qt::NoModifier, center.toPoint());
    }
    return true;
}

int main(int argc, char **argv)
{
    QGuiApplication app(argc, argv);
    if (argc != 2)
        return 2;

    QQmlApplicationEngine engine(QUrl::fromLocalFile(QFileInfo(argv[1]).absoluteFilePath()));
    if (engine.rootObjects().isEmpty())
        return 1;

    auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
    if (!window || !QTest::qWaitForWindowExposed(window) || window->size() != QSize(1024, 600)) {
        qWarning() << "Shell window:" << window << (window ? window->size() : QSize());
        return 1;
    }
    QTest::qWait(100);

    auto *hardware = window->findChild<QObject *>("hardware");
    if (!hardware) {
        qWarning("Mock hardware missing");
        return 1;
    }

    QTest::mouseClick(window, Qt::LeftButton, Qt::NoModifier, QPoint(60, 22));
    if (window->property("panel").toString() != "applications") {
        qWarning() << "Application menu:" << window->property("panel");
        return 1;
    }

    QTest::keyClick(window, Qt::Key_S);
    QTest::keyClick(window, Qt::Key_E);
    QTest::keyClick(window, Qt::Key_T);
    QTest::keyClick(window, Qt::Key_Return);
    if (window->property("panel").toString() != "settings") {
        qWarning() << "Search result:" << window->property("panel") << window->activeFocusItem();
        return 1;
    }

    QTest::qWait(50);
    for (const auto *name : {"wifiToggle", "brighter", "louder", "themeToggle"}) {
        if (!tap(window, name))
            return 1;
    }
    if (hardware->property("wifi").toBool()
        || hardware->property("brightness").toInt() != 70
        || hardware->property("volume").toInt() != 50
        || window->property("dark").toBool()) {
        fprintf(stderr, "Control states: wifi=%d brightness=%d volume=%d dark=%d\n",
                hardware->property("wifi").toBool(), hardware->property("brightness").toInt(),
                hardware->property("volume").toInt(), window->property("dark").toBool());
        return 1;
    }

    QTest::qWait(50);
    QTest::mouseClick(window, Qt::LeftButton, Qt::NoModifier, QPoint(950, 22));
    if (!window->property("panel").toString().isEmpty()) {
        qWarning() << "Settings did not close:" << window->property("panel");
        return 1;
    }
    QTouchDevice *touch = QTest::createTouchDevice(QTouchDevice::TouchScreen);
    if (!tap(window, "dock-files", touch)
        || window->property("panel").toString() != "notifications"
        || window->property("notification").toString() != "Files could not start.")
        return 1;
    QTest::qWait(50);
    if (!tap(window, "dismiss-notification") || !window->property("notification").toString().isEmpty())
        return 1;
    if (!tap(window, "dock-terminal")
        || window->property("notification").toString() != "Terminal could not start.")
        return 1;
    window->resize(600, 1024);
    QTest::qWait(50);
    const auto *clock = findVisualItem(window->contentItem(), QStringLiteral("status-clock"));
    const auto *notifications =
        findVisualItem(window->contentItem(), QStringLiteral("status-notifications"));
    if (!clock || !notifications || clock->x() + clock->width() >= notifications->x()) {
        fprintf(stderr, "Status controls overlap in portrait\n");
        return 1;
    }
    puts("M7 shell interaction passed");
    return 0;
}
