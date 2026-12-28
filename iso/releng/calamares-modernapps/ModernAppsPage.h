#ifndef MODERNAPPSPAGE_H
#define MODERNAPPSPAGE_H

#include <QWidget>

class QLabel;
class QListWidget;

class ModernAppsPage : public QWidget
{
    Q_OBJECT

public:
    explicit ModernAppsPage( QWidget* parent = nullptr );

    // Writes the package names the next step should remove.
    void save() const;
    void retranslate();

private:
    void addRow( const QString& package, bool required, bool checked );
    QLabel* m_intro = nullptr;
    QListWidget* m_list;
    bool m_oldNvidia = false;
};

#endif
