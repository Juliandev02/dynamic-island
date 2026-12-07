#include "inputregion.h"

#include <KWindowEffects>
#include <LayerShellQt/Window>
#include <QGuiApplication>
#include <QPainterPath>
#include <QRegion>
#include <QScreen>

QRect InputRegion::maskRect(const QRectF &rect)
{
    const QRect r = rect.toAlignedRect();
    return r.isEmpty() ? QRect(r.topLeft(), QSize(1, 1)) : r;
}

void InputRegion::set(QWindow *window, const QRectF &rect, const QRectF &extraRect, const QRectF &extraRect2)
{
    if (!window)
        return;
    QRegion region(maskRect(rect));
    if (!extraRect.isEmpty())
        region |= QRegion(maskRect(extraRect));
    if (!extraRect2.isEmpty())
        region |= QRegion(maskRect(extraRect2));
    window->setMask(region);
}

void InputRegion::setKeyboard(QWindow *window, bool on, bool exclusive)
{
    if (window)
        LayerShellQt::Window::get(window)->setKeyboardInteractivity(!on      ? LayerShellQt::Window::KeyboardInteractivityNone
                                                                     : exclusive ? LayerShellQt::Window::KeyboardInteractivityExclusive
                                                                                 : LayerShellQt::Window::KeyboardInteractivityOnDemand);
}

void InputRegion::setLayer(QWindow *window, bool overlay)
{
    if (window)
        LayerShellQt::Window::get(window)->setLayer(overlay ? LayerShellQt::Window::LayerOverlay : LayerShellQt::Window::LayerTop);
}

QRegion InputRegion::roundedRegion(const QRectF &rect, qreal radius)
{
    if (rect.isEmpty())
        return {};
    QPainterPath path;
    path.addRoundedRect(rect, radius, radius);
    return QRegion(path.toFillPolygon().toPolygon());
}

void InputRegion::setBlur(QWindow *window, const QRectF &rect, qreal radius, bool on,
                          const QRectF &extraRect, qreal extraRadius,
                          const QRectF &extraRect2, qreal extraRadius2)
{
    if (!window)
        return;
    QRegion region = roundedRegion(rect, radius);
    if (!extraRect.isEmpty())
        region |= roundedRegion(extraRect, extraRadius);
    if (!extraRect2.isEmpty())
        region |= roundedRegion(extraRect2, extraRadius2);
    KWindowEffects::enableBlurBehind(window, on && !region.isEmpty(), region);
}

QStringList InputRegion::screenNames() const
{
    QStringList names;
    for (QScreen *s : QGuiApplication::screens())
        if (s && !s->name().isEmpty())
            names.append(s->name());
    return names;
}

void InputRegion::setScreen(QWindow *window, const QString &screenName)
{
    if (!window)
        return;
    QScreen *target = nullptr;
    if (!screenName.isEmpty()) {
        for (QScreen *s : QGuiApplication::screens()) {
            if (s && s->name() == screenName) {
                target = s;
                break;
            }
        }
    }
    if (!target)
        target = QGuiApplication::primaryScreen();
    if (!target || window->screen() == target)
        return;
    const bool wasVisible = window->isVisible();
    if (wasVisible)
        window->hide();
    window->setScreen(target);
    if (wasVisible)
        window->show();
}
