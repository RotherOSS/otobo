# --
# OTOBO is a web-based ticketing system for service organisations.
# --
# Copyright (C) 2001-2020 OTRS AG, https://otrs.com/
# Copyright (C) 2019-2026 Rother OSS GmbH, https://otobo.io/
# --
# This program is free software: you can redistribute it and/or modify it under
# the terms of the GNU General Public License as published by the Free Software
# Foundation, either version 3 of the License, or (at your option) any later version.
# This program is distributed in the hope that it will be useful, but WITHOUT
# ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS
# FOR A PARTICULAR PURPOSE. See the GNU General Public License for more details.
# You should have received a copy of the GNU General Public License
# along with this program. If not, see <https://www.gnu.org/licenses/>.
# --

use strict;
use warnings;
use v5.24;
use utf8;

# core modules
use File::Path qw(rmtree);

# CPAN modules
use Test2::V0;

# OTOBO modules
use Kernel::System::UnitTest::RegisterDriver;    # Set up $Self and $Kernel::OM

our $Self;

my $Helper       = $Kernel::OM->Get('Kernel::System::UnitTest::Helper');
my $ConfigObject = $Kernel::OM->Get('Kernel::Config');
my $Home         = $ConfigObject->Get('Home');
my $RandomNumber = $Helper->GetRandomNumber();

my $BackendModule = 'Kernel::System::Ticket::Article::Backend::MIMEBase::ArticleStorageFS';

subtest 'missing ArticleDataDir is not created' => sub {

    my @MissingDirectories = (
        "$Home/var/tmp/otobo-article-missing-$RandomNumber",
        "/tmp/otobo-article-missing-$RandomNumber",
    );

    for my $Directory (@MissingDirectories) {

        ok( !-e $Directory, "test path does not exist yet: $Directory" );

        $ConfigObject->Set(
            Key   => 'Ticket::Article::Backend::MIMEBase::ArticleDataDir',
            Value => $Directory,
        );

        my $ArticleStorageObject;
        my $Exception = dies {
            $ArticleStorageObject = $Kernel::OM->Create($BackendModule);
        };

        ok( !$ArticleStorageObject, "ArticleStorageFS was not created for missing directory $Directory" );
        ok( $Exception,             "ArticleStorageFS died for missing directory $Directory" );
        ok( !-e $Directory,         "missing ArticleDataDir was not created: $Directory" );

        # clean up in case of failure
        rmtree($Directory) if -e $Directory;
    }
};

subtest '_ArticleDirectoryCreate() stays below ArticleDataDir' => sub {

    $Helper->UseTmpArticleDir();
    my $BaseDir = $Helper->{TmpArticleDir};

    ok( -d $BaseDir, "UseTmpArticleDir() created $BaseDir" );

    my $ArticleStorageObject = $Kernel::OM->Create($BackendModule);
    isa_ok( $ArticleStorageObject, $BackendModule );

    my $ValidDir = $ArticleStorageObject->_ArticleDirectoryCreate(
        SubPath => '2026/12/04/4711',
    );
    ok( $ValidDir,    'valid subpath was accepted' );
    ok( -d $ValidDir, 'valid subpath was created' );

    my $OutsideName = "otobo-article-outside-$RandomNumber";
    for my $SubPath ( '', "/tmp/$OutsideName", "../$OutsideName", "2026/../../$OutsideName", "2026/\0/x" ) {
        my $Printable = $SubPath =~ s{\0}{\\0}gr;
        ok(
            !$ArticleStorageObject->_ArticleDirectoryCreate( SubPath => $SubPath ),
            "invalid subpath '$Printable' was rejected",
        );
    }
    ok( !-e "/tmp/$OutsideName",          'no directory was created in /tmp' );
    ok( !-e "$Home/var/tmp/$OutsideName", 'no directory was created next to ArticleDataDir' );

    # a symlink inside the article dir must not lead outside of it
    my $OutsideDir = "$Home/var/tmp/$OutsideName";
    mkdir $OutsideDir or die "Could not create $OutsideDir: $!";
    if ( symlink $OutsideDir, "$BaseDir/link" ) {
        ok(
            !$ArticleStorageObject->_ArticleDirectoryCreate( SubPath => 'link/sub' ),
            'subpath through a symlink pointing outside was rejected',
        );
    }
    rmtree($OutsideDir);
};

done_testing();
