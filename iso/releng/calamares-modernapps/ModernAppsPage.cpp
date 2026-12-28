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

enum class Nvidia
{
    None,
    // Before the GTX 16 and RTX 20 series. The driver Arch ships does not
    // run them, and it switches off nouveau, which does.
    Old,
    Supported
};

QString sysValue( const QString& path )
{
    QFile file( path );
    return file.open( QIODevice::ReadOnly ) ? QString::fromUtf8( file.readAll() ).trimmed() : QString();
}

// The live image may not have lspci, and a card without a driver has no
// entry under /sys/class/drm.
Nvidia nvidiaCard()
{
    Nvidia found = Nvidia::None;
    const QDir pci( QStringLiteral( "/sys/bus/pci/devices" ) );
    const auto devices = pci.entryList( QDir::Dirs | QDir::NoDotAndDotDot );
    for ( const QString& device : devices )
    {
        const QString at = pci.filePath( device );
        if ( !sysValue( at + QStringLiteral( "/class" ) ).startsWith( QLatin1String( "0x03" ) )
             || sysValue( at + QStringLiteral( "/vendor" ) ) != QLatin1String( "0x10de" ) )
        {
            continue;
        }
        // Turing, the first generation the driver supports, starts here.
        if ( sysValue( at + QStringLiteral( "/device" ) ).toUInt( nullptr, 0 ) >= 0x1e00 )
        {
            return Nvidia::Supported;
        }
        found = Nvidia::Old;
    }
    return found;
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
    const Nvidia card = nvidiaCard();
    addRow( QStringLiteral( "nvidia-proprietary" ), false, card == Nvidia::Supported );
    if ( card == Nvidia::Old )
    {
        m_oldNvidia = true;
        m_list->item( m_list->count() - 1 )->setFlags( Qt::NoItemFlags );
    }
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
        { tr( "NVIDIA driver" ),
          m_oldNvidia ? tr( "Not for this card. It runs with the open driver." )
                      : tr( "Proprietary driver. An NVIDIA graphics card needs this." ) },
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
