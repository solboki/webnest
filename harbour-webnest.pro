TEMPLATE = app
TARGET = harbour-webnest
QT += core gui qml quick dbus network
CONFIG += c++11 link_pkgconfig
PKGCONFIG += sailfishapp
INCLUDEPATH += /usr/include/sailfishapp
SOURCES += src/main.cpp
HEADERS += src/icondiscovery.h src/iconshape.h src/registrartext.h
# Compile the translations before the resources that embed them.
TRANSLATIONS += translations/harbour-webnest-fr.ts
LRELEASE = $$[QT_INSTALL_BINS]/lrelease
!system($$LRELEASE -silent $$PWD/translations/harbour-webnest-fr.ts -qm $$PWD/translations/harbour-webnest-fr.qm): error("lrelease failed")
RESOURCES += translations/translations.qrc
lupdate_only { SOURCES += qml/Manager.qml qml/Runtime.qml qml/Browser.qml }
target.path = /usr/bin
INSTALLS += target
