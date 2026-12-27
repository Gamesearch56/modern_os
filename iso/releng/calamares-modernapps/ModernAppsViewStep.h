#ifndef MODERNAPPSVIEWSTEP_H
#define MODERNAPPSVIEWSTEP_H

#include "DllMacro.h"
#include "utils/PluginFactory.h"
#include "viewpages/ViewStep.h"

class ModernAppsPage;

class PLUGINDLLEXPORT ModernAppsViewStep : public Calamares::ViewStep
{
    Q_OBJECT

public:
    explicit ModernAppsViewStep( QObject* parent = nullptr );
    ~ModernAppsViewStep() override;

    QString prettyName() const override;
    QWidget* widget() override;
    bool isNextEnabled() const override;
    bool isBackEnabled() const override;
    bool isAtBeginning() const override;
    bool isAtEnd() const override;
    Calamares::JobList jobs() const override;
    void onActivate() override;
    void onLeave() override;

private:
    ModernAppsPage* m_widget;
};

CALAMARES_PLUGIN_FACTORY_DECLARATION( ModernAppsViewStepFactory )

#endif
