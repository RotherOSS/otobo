# --
# OTOBO is a web-based ticketing system for service organisations.
# --
# Copyright (C) 2021 Znuny GmbH, https://znuny.org/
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
use Kernel::System::UnitTest::RegisterDriver;

our $Self;

my $ConfigObject   = $Kernel::OM->Get('Kernel::Config');
my $LayoutObject   = $Kernel::OM->Get('Kernel::Output::HTML::Layout');
my $ResponseObject = $Kernel::OM->Get('Kernel::System::Web::Response');

$ConfigObject->Set(
    Key   => 'DisableContentSecurityPolicy',
    Value => 0,
);

# Attachment() does not return the headers, it sets them in Kernel::System::Web::Response.
# Each call replaces all headers there, so check them right after each call.
$LayoutObject->Attachment(
    ContentType => 'image/png',
    Content     => '123',
    Type        => 'inline',
);

$Self->Is(
    $ResponseObject->Header('X-Content-Type-Options'),
    'nosniff',
    'Attachment() sends X-Content-Type-Options without Sandbox',
);

$Self->False(
    scalar $ResponseObject->Header('Content-Security-Policy'),
    'Attachment() omits the sandbox Content-Security-Policy without Sandbox',
);

$LayoutObject->Attachment(
    ContentType => 'image/svg+xml',
    Content     => '<svg xmlns="http://www.w3.org/2000/svg"></svg>',
    Type        => 'inline',
    Sandbox     => 1,
);

$Self->Is(
    $ResponseObject->Header('X-Content-Type-Options'),
    'nosniff',
    'Attachment() sends X-Content-Type-Options with Sandbox',
);

$Self->Is(
    $ResponseObject->Header('Content-Security-Policy'),
    q{default-src 'self'; img-src * data:; script-src 'none'; object-src 'self'; frame-src 'none'; style-src 'unsafe-inline'; referrer no-referrer;},
    'Attachment() sends the sandbox Content-Security-Policy with Sandbox',
);

$Self->Is(
    $ResponseObject->Header('Referrer-Policy'),
    'no-referrer',
    'Attachment() sends Referrer-Policy with Sandbox',
);

$Self->DoneTesting();
