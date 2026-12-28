#include "ModernAppsPage.h"

#include "GlobalStorage.h"
#include "JobQueue.h"

#include <QDir>
#include <QFile>
#include <QLabel>
#include <QListWidget>
#include <QPair>
#include <QVBoxLayout>

namespace
{
constexpr int PackageRole = Qt::UserRole;
constexpr int RequiredRole = Qt::UserRole + 1;
constexpr int NameRole = Qt::UserRole + 2;

// NVIDIA's PCI vendor id. The live image may not have lspci.
bool nvidiaCard()
{
    const QDir drm( QStringLiteral( "/sys/class/drm" ) );
    const auto cards = drm.entryList( { QStringLiteral( "card*" ) }, QDir::Dirs | QDir::NoDotAndDotDot );
    for ( const QString& card : cards )
    {
        QFile vendor( drm.filePath( card + QStringLiteral( "/device/vendor" ) ) );
        if ( !vendor.open( QIODevice::ReadOnly ) )
        {
            continue;
        }
        if ( QString::fromUtf8( vendor.readAll() ).trimmed() == QLatin1String( "0x10de" ) )
        {
            return true;
        }
    }
    return false;
}

// Test VM only, see live-choices.sh. The file does not exist elsewhere.
QStringList unattendedPrograms()
{
    QFile file( QStringLiteral( "/etc/calamares/unattended-programs" ) );
    if ( !file.open( QIODevice::ReadOnly ) )
    {
        return {};
    }
    return QString::fromUtf8( file.readAll() ).split( QLatin1Char( '\n' ) );
}
}  // namespace

ModernAppsPage::ModernAppsPage( QWidget* parent )
    : QWidget( parent )
    , m_list( new QListWidget )
{
    auto* layout = new QVBoxLayout( this );
    m_intro = new QLabel;
    m_intro->setWordWrap( true );
    layout->addWidget( m_intro );

    m_list->setObjectName( QStringLiteral( "modernPrograms" ) );
    m_list->setSelectionMode( QAbstractItemView::NoSelection );
    layout->addWidget( m_list, 1 );

    addRow( QString(), true, true );
    addRow( QString(), true, true );
    addRow( QString(), true, true );
    addRow( QStringLiteral( "nvidia-proprietary" ), false, nvidiaCard() );
    addRow( QStringLiteral( "steam" ), false, false );
    addRow( QStringLiteral( "battlenet" ), false, false );
    addRow( QStringLiteral( "spotify-launcher" ), false, false );
    addRow( QStringLiteral( "discord" ), false, false );
    addRow( QStringLiteral( "proton-suite" ), false, false );
    addRow( QStringLiteral( "whatsapp" ), false, false );
    const QStringList ticked = unattendedPrograms();
    for ( int i = 0; i < m_list->count(); ++i )
    {
        auto* item = m_list->item( i );
        const QString package = item->data( PackageRole ).toString();
        if ( !package.isEmpty() && ticked.contains( package ) )
        {
            item->setCheckState( Qt::Checked );
        }
    }
    retranslate();

    connect( m_list, &QListWidget::itemChanged, this, []( QListWidgetItem* item ) {
        if ( item->data( RequiredRole ).toBool() && item->checkState() != Qt::Checked )
        {
            item->setCheckState( Qt::Checked );
        }
    } );
}

void
ModernAppsPage::addRow( const QString& package, bool required, bool checked )
{
    auto* item = new QListWidgetItem( m_list );
    item->setFlags( Qt::ItemIsEnabled | Qt::ItemIsUserCheckable );
    item->setCheckState( checked ? Qt::Checked : Qt::Unchecked );
    item->setData( PackageRole, package );
    item->setData( RequiredRole, required );
}

void
ModernAppsPage::retranslate()
{
    // The page is created before Welcome has switched the language, so
    // this runs again when the step opens. Same order as the rows above.
    m_intro->setText( tr( "Vivaldi is the browser and is installed with the system. Tick a program to download it during installation. An NVIDIA graphics card needs the proprietary driver." ) );
    const QList< QPair< QString, QString > > texts {
        { tr( "Vivaldi" ), tr( "Default browser." ) },
        { tr( "Drivers" ), tr( "Open graphics and Wi-Fi firmware for this computer." ) },
        { tr( "Desktop" ), tr( "The session, sound and network." ) },
        { tr( "NVIDIA driver" ), tr( "Proprietary driver. An NVIDIA graphics card needs this." ) },
        { tr( "Steam" ), tr( "Game store." ) },
        { tr( "Battle.net" ), tr( "Game launcher." ) },
        { tr( "Spotify" ), tr( "Music." ) },
        { tr( "Discord" ), tr( "Chat." ) },
        { tr( "Proton Suite" ), tr( "VPN, Mail, Calendar, Drive and Pass." ) },
        { tr( "WhatsApp" ), tr( "Messenger." ) },
    };
    for ( int i = 0; i < m_list->count() && i < texts.size(); ++i )
    {
        m_list->item( i )->setData( NameRole, texts[ i ].first );
        m_list->item( i )->setText( texts[ i ].first + QStringLiteral( " — " ) + texts[ i ].second );
    }
}

void
ModernAppsPage::save() const
{
    QStringList install;
    QStringList names;
    for ( int i = 0; i < m_list->count(); ++i )
    {
        const QListWidgetItem* item = m_list->item( i );
        if ( item->data( RequiredRole ).toBool() )
        {
            continue;
        }
        if ( item->checkState() == Qt::Checked )
        {
            install.append( item->data( PackageRole ).toString() );
            names.append( item->data( NameRole ).toString() );
        }
    }
    auto* gs = Calamares::JobQueue::instance()->globalStorage();
    gs->insert( QStringLiteral( "modernappsInstall" ), install );
    // For the Summary step.
    gs->insert( QStringLiteral( "modernappsNames" ), names );
}
