#ifndef MODERNSUMMARY_H
#define MODERNSUMMARY_H

// The Summary step as cards. calamares-limit-languages.py copies this file
// next to SummaryPage.cpp and calls buildModernSummary() from there.
// Upstream lists only the steps that report a text, so user, network and
// programs were missing. What they chose is read from the global storage.

#include "GlobalStorage.h"
#include "JobQueue.h"
#include "SummaryModel.h"

#include <QCoreApplication>
#include <QFormLayout>
#include <QFrame>
#include <QGridLayout>
#include <QLabel>
#include <QLocale>
#include <QPair>
#include <QVBoxLayout>

namespace ModernSummary
{
using Rows = QList< QPair< QString, QString > >;

// Two cards side by side fit 1024 pixels, four need a wide screen.
constexpr int WideWindow = 1600;

inline QString
say( const char* text )
{
    return QCoreApplication::translate( "ModernSummary", text );
}

inline QString
localeName( const QString& code )
{
    const QLocale locale( code.section( QLatin1Char( '.' ), 0, 0 ) );
#if QT_VERSION >= QT_VERSION_CHECK( 6, 2, 0 )
    const QString country = locale.nativeTerritoryName();
#else
    const QString country = locale.nativeCountryName();
#endif
    QString name = locale.nativeLanguageName();
    if ( locale == QLocale::c() || name.isEmpty() )
    {
        return code;
    }
    name[ 0 ] = name[ 0 ].toUpper();
    return country.isEmpty() ? name : QStringLiteral( "%1 (%2)" ).arg( name, country );
}

inline QVBoxLayout*
card( QFrame* frame, const QString& title )
{
    frame->setObjectName( QStringLiteral( "modernCard" ) );
    auto* layout = new QVBoxLayout( frame );
    layout->setContentsMargins( 20, 16, 20, 18 );
    layout->setSpacing( 12 );
    auto* label = new QLabel( title );
    label->setObjectName( QStringLiteral( "modernCardTitle" ) );
    layout->addWidget( label );
    return layout;
}

inline void
addRows( QVBoxLayout* layout, const Rows& rows )
{
    auto* grid = new QGridLayout;
    grid->setHorizontalSpacing( 20 );
    grid->setVerticalSpacing( 8 );
    grid->setColumnStretch( 1, 1 );
    for ( const auto& row : rows )
    {
        if ( row.second.isEmpty() )
        {
            continue;
        }
        const int line = grid->rowCount();
        auto* key = new QLabel( row.first );
        key->setObjectName( QStringLiteral( "modernCardKey" ) );
        auto* value = new QLabel( row.second );
        value->setObjectName( QStringLiteral( "modernCardValue" ) );
        // Names people typed are not markup.
        value->setTextFormat( Qt::PlainText );
        value->setWordWrap( true );
        grid->addWidget( key, line, 0, Qt::AlignTop );
        grid->addWidget( value, line, 1, Qt::AlignTop );
    }
    layout->addLayout( grid );
}

inline QFrame*
rowsCard( const QString& title, const Rows& rows )
{
    auto* frame = new QFrame;
    auto* layout = card( frame, title );
    addRows( layout, rows );
    layout->addStretch();
    return frame;
}

// PartitionViewStep's own preview, with the facts it leaves out.
inline QFrame*
diskCard( QWidget* preview )
{
    auto* frame = new QFrame;
    auto* layout = card( frame, say( "Disk" ) );
    layout->addWidget( preview );
    if ( auto* form = preview->findChild< QFormLayout* >() )
    {
        form->setContentsMargins( 0, 0, 0, 0 );
        form->setVerticalSpacing( 12 );
        form->setHorizontalSpacing( 16 );
    }
    const bool encrypted = preview->property( "modernEncrypted" ).toBool();
    const bool swapFile = preview->property( "modernSwapFile" ).toBool();
    QString fs = preview->property( "modernFileSystem" ).toString();
    if ( fs == QLatin1String( "btrfs" ) )
    {
        fs = QStringLiteral( "Btrfs" );
    }
    addRows( layout,
             { { say( "File system" ), fs },
               { say( "Encryption" ),
                 encrypted ? say( "On. You enter the disk password each time the computer starts." ) : say( "Off" ) },
               { say( "Swap" ), swapFile ? say( "Swap file" ) : QString() } } );
    return frame;
}

// The single steps are for people who know partitions, so they come last.
inline QFrame*
stepsCard( QLabel* jobs )
{
    auto* frame = new QFrame;
    auto* layout = card( frame, say( "What happens on the disk" ) );
    jobs->setWordWrap( true );
    layout->addWidget( jobs );
    return frame;
}

// False leaves the page to the upstream list.
inline bool
buildModernSummary( const QAbstractItemModel* model, QVBoxLayout* page, int width )
{
    const auto* gs = Calamares::JobQueue::instance()->globalStorage();
    if ( !gs )
    {
        return false;
    }
    QWidget* disk = nullptr;
    for ( int row = 0; row < model->rowCount() && !disk; ++row )
    {
        disk = model->data( model->index( row, 0 ), SummaryModel::WidgetRole ).value< QWidget* >();
    }
    if ( !disk )
    {
        return false;
    }

    const auto text = [ gs ]( const char* key ) { return gs->value( QLatin1String( key ) ).toString(); };
    const QVariantMap locale = gs->value( QStringLiteral( "localeConf" ) ).toMap();
    const QString language = locale.value( QStringLiteral( "LANG" ) ).toString();
    const QString formats = locale.value( QStringLiteral( "LC_TIME" ), language ).toString();
    QString zone = text( "locationRegion" ) + QLatin1Char( '/' ) + text( "locationZone" );
    zone.replace( QLatin1Char( '_' ), QLatin1Char( ' ' ) );
    const QStringList programs = gs->value( QStringLiteral( "modernappsNames" ) ).toStringList();

    const QList< QFrame* > cards {
        rowsCard( say( "Region and keyboard" ),
                  { { say( "Language" ), language.isEmpty() ? QString() : localeName( language ) },
                    { say( "Dates and numbers" ), formats.isEmpty() ? QString() : localeName( formats ) },
                    { say( "Time zone" ), zone.size() > 1 ? zone : QString() },
                    { say( "Keyboard" ), text( "modernKeyboard" ) } } ),
        rowsCard( say( "User" ),
                  { { say( "Display name" ), text( "fullname" ) },
                    { say( "User name" ), text( "username" ) },
                    { say( "Computer name" ), text( "hostname" ) },
                    { say( "Sign-in" ),
                      text( "autoLoginUser" ).isEmpty() ? say( "With password" ) : say( "Automatic" ) } } ),
        rowsCard( say( "Programs" ),
                  { { say( "Included" ), say( "Vivaldi, drivers and the desktop" ) },
                    { say( "Your choice" ),
                      programs.isEmpty() ? say( "No extra programs" ) : programs.join( QStringLiteral( ", " ) ) } } ),
        rowsCard( say( "Network" ), { { say( "Connection" ), text( "modernNetwork" ) } } ),
    };

    page->setContentsMargins( 4, 8, 12, 12 );
    page->setSpacing( 16 );
    auto* jobs = disk->findChild< QLabel* >( QStringLiteral( "summaryJobs" ) );
    page->addWidget( diskCard( disk ) );
    // The row is as high as its fullest card, not as the window.
    auto* row = new QWidget;
    row->setSizePolicy( QSizePolicy::Preferred, QSizePolicy::Maximum );
    auto* grid = new QGridLayout( row );
    grid->setContentsMargins( 0, 0, 0, 0 );
    grid->setSpacing( 16 );
    const int columns = width >= WideWindow ? 4 : 2;
    for ( int i = 0; i < cards.size(); ++i )
    {
        grid->addWidget( cards[ i ], i / columns, i % columns );
        grid->setColumnStretch( i % columns, 1 );
    }
    page->addWidget( row );
    if ( jobs )
    {
        page->addWidget( stepsCard( jobs ) );
    }
    return true;
}
}  // namespace ModernSummary

#endif
