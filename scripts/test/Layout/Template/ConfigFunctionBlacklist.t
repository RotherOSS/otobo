# --
# OTOBO is a web-based ticketing system for service organisations.
# --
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
use utf8;

# Set up the test driver $Self when we are running as a standalone script.
use Test2::V0;
use Kernel::System::UnitTest::RegisterDriver;

our $Self;

use Kernel::Output::HTML::Layout;

my $ConfigObject = $Kernel::OM->Get('Kernel::Config');

my @BlacklistedKeys = qw(AuthModule Customer::AuthModule DatabasePw DatabaseHost);
my @AllowedKeys     = qw(ProductName DefaultValid Customer::TicketSearch::AllServices);

my $LayoutObject = Kernel::Output::HTML::Layout->new(
    UserID => 1,
);

# call Output() once so that the TT objects are created.
$LayoutObject->Output( Template => '' );

for my $BlacklistedKey (@BlacklistedKeys) {

    ok( length( $ConfigObject->Get($BlacklistedKey) // '' ), "Config key $BlacklistedKey exists and is filled" );

    my $Result = $LayoutObject->Output(
        Template => "[% Config('$BlacklistedKey') %]",
    );

    is(
        $Result,
        '',
        "Blacklisted key $BlacklistedKey is not accessible via Config call",
    );
}

for my $AllowedKey (@AllowedKeys) {

    ok( length( $ConfigObject->Get($AllowedKey) // '' ), "Config key $AllowedKey exists and is filled" );

    my $Result = $LayoutObject->Output(
        Template => "[% Config('$AllowedKey') %]",
    );

    is(
        $Result,
        $ConfigObject->Get($AllowedKey),
        "Allowed key $AllowedKey is accessible via Config call",
    );
}

my $Result = $LayoutObject->Output(
    Template => '[% Config() %]',
);

is(
    $Result,
    '',
    "Calling Config without an argument produces an empty string",
);

done_testing();
