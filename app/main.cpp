/*******************************************************************************
* RetEdit — a text editor with the cool-retro-term CRT effect pipeline.
*
* The CRT effects and font/theme machinery are reused from cool-retro-term
* (GPL-3.0, "Filippo Scognamiglio", https://github.com/Swordfish90/cool-retro-term).
*
* This file is part of RetEdit.
*
* RetEdit is free software: you can redistribute it and/or modify
* it under the terms of the GNU General Public License as published by
* the Free Software Foundation, either version 3 of the License, or
* (at your option) any later version.
*
* RetEdit is distributed in the hope that it will be useful,
* but WITHOUT ANY WARRANTY; without even the implied warranty of
* MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
* GNU General Public License for more details.
*
* You should have received a copy of the GNU General Public License
* along with this program.  If not, see <http://www.gnu.org/licenses/>.
*******************************************************************************/

#include <QtQml/QQmlApplicationEngine>
#include <QtGui/QGuiApplication>

#include <QQmlContext>
#include <QStringList>

#include <QDir>

#include <QtWidgets/QApplication>
#include <QIcon>
#include <QQuickStyle>
#include <QtQml/qqml.h>

#include <QDebug>
#include <stdlib.h>

#include <QLoggingCategory>

#include <fileio.h>
#include <fontlistmodel.h>
#include <fontmanager.h>

#if defined(Q_OS_MAC)
#include <CoreFoundation/CoreFoundation.h>
#include <QWindow>
extern "C" void retditEnableTransparentTitlebar(void *nsview);

class MacTitlebarHelper : public QObject
{
    Q_OBJECT
public:
    Q_INVOKABLE void apply(QWindow *w)
    {
        if (w)
            retditEnableTransparentTitlebar(reinterpret_cast<void*>(w->winId()));
    }
};
#endif

int main(int argc, char *argv[])
{
    // Some environmental variables are necessary on certain platforms.
    QLoggingCategory::setFilterRules("qt.qml.connections.warning=false");
    QGuiApplication::setHighDpiScaleFactorRoundingPolicy(Qt::HighDpiScaleFactorRoundingPolicy::Round);

#if defined(Q_OS_MAC)
    // This allows UTF-8 characters usage in OSX.
    setenv("LC_CTYPE", "UTF-8", 1);

    // Ensure key repeat works for letter keys (disable macOS press-and-hold
    // for this app) so that holding a key repeats it, as a text editor should.
    CFPreferencesSetAppValue(CFSTR("ApplePressAndHoldEnabled"), kCFBooleanFalse, kCFPreferencesCurrentApplication);
    CFPreferencesAppSynchronize(kCFPreferencesCurrentApplication);

    // Qt6 macOS default look is still lacking, so force Fusion for now.
    QQuickStyle::setStyle(QStringLiteral("Fusion"));
#endif

    if (argc > 1 && (!strcmp(argv[1], "-h") || !strcmp(argv[1], "--help"))) {
        QTextStream cout(stdout, QIODevice::WriteOnly);
        cout << "Usage: " << argv[0] << " [file] [--fullscreen] [-h|--help] [-v|--version]" << Qt::endl;
        cout << "  [file]         Open the given file for editing." << Qt::endl;
        cout << "  --fullscreen  Run cool-retro-term in fullscreen." << Qt::endl;
        cout << "  -h|--help     Print this help." << Qt::endl;
        cout << "  -v|--version  Print version information." << Qt::endl;
        return 0;
    }

    QString appVersion(QStringLiteral(APP_VERSION));

    if (argc > 1 && (!strcmp(argv[1], "-v") || !strcmp(argv[1], "--version"))) {
        QTextStream cout(stdout, QIODevice::WriteOnly);
        cout << "RetEdit " << appVersion << Qt::endl;
        return 0;
    }

    QApplication app(argc, argv);
    app.setAttribute(Qt::AA_MacDontSwapCtrlAndMeta, true);
    app.setApplicationName(QStringLiteral("RetEdit"));
    app.setOrganizationName(QStringLiteral("RetEdit"));
    app.setOrganizationDomain(QStringLiteral("retedit.local"));
    app.setApplicationVersion(appVersion);

    QQmlApplicationEngine engine;
    FileIO fileIO;

    qmlRegisterType<FontManager>("CoolRetroTerm", 1, 0, "FontManager");
    qmlRegisterUncreatableType<FontListModel>("CoolRetroTerm", 1, 0, "FontListModel", "FontListModel is created by FontManager");

#if !defined(Q_OS_MAC)
    app.setWindowIcon(QIcon::fromTheme("retedit", QIcon(":../icons/32x32/retedit.png")));
#else
    app.setWindowIcon(QIcon(":../icons/32x32/retedit.png"));
#endif

    engine.rootContext()->setContextProperty("appVersion", appVersion);
    engine.rootContext()->setContextProperty("fileIO", &fileIO);
#if defined(Q_OS_MAC)
    // Exposed so TerminalWindow can apply the transparent-titlebar style to
    // itself on creation (windows are made dynamically, C++ can't see them
    // from rootObjects). See macwindowstyle.mm.
    MacTitlebarHelper macTitlebarHelper;
    engine.rootContext()->setContextProperty("macTitlebarHelper", &macTitlebarHelper);
#endif

    engine.load(QUrl(QStringLiteral("qrc:/main.qml")));

    if (engine.rootObjects().isEmpty()) {
        qDebug() << "Cannot load QML interface";
        return EXIT_FAILURE;
    }

    // Quit the application when the engine closes.
    QObject::connect((QObject*) &engine, SIGNAL(quit()), (QObject*) &app, SLOT(quit()));

    return app.exec();
}

#if defined(Q_OS_MAC)
#include "main.moc"
#endif