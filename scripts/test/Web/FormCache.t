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

use v5.24;
use strict;
use warnings;
use utf8;

# core modules

# CPAN modules
use Test2::V0;

# OTOBO modules
use Kernel::System::UnitTest::RegisterOM;    # set up $Kernel::OM

my $ParamObject     = $Kernel::OM->Get('Kernel::System::Web::Request');
my $LayoutObject    = $Kernel::OM->Get('Kernel::Output::HTML::Layout');
my $FormCacheObject = $Kernel::OM->Get('Kernel::System::Web::FormCache');

# prepare form id
my $FormID = $FormCacheObject->PrepareFormID(
    LayoutObject => $LayoutObject,
    ParamObject  => $ParamObject,
);

my $FormIDCreated = $FormID =~ /^\d+\.\d+\.\d+$/ ? 1 : 0;
is( $FormIDCreated, 1, "FormID Created" );
is( $FormID, $LayoutObject->{FormID}, "FormID attached to LayoutObject" );

# set and get form data
$LayoutObject->{SessionID} = 123;
my $Value                = {qw(a a)};

$FormCacheObject->SetFormData(
    LayoutObject => $LayoutObject,
    FormID       => $FormID,
    Key          => 'DynamicField_X_PossibleValues',
    Value        => $Value,
);
my $ValueFromCache = $FormCacheObject->GetFormData(
    LayoutObject => $LayoutObject,
    Key          => 'DynamicField_X_PossibleValues',
);

is( $ValueFromCache, $Value, 'Set and Get data from cache' );

# test persistent data
undef $FormCacheObject;

$Kernel::OM->ObjectsDiscard(
    Objects => ['Kernel::System::Web::FormCache'],
);

$FormCacheObject = $Kernel::OM->Get('Kernel::System::Web::FormCache');

is( $FormCacheObject->{Cache}, undef, 'FormCache was correctly discarded' );

# setting new data must not override old data (issue #6644)
$FormCacheObject->SetFormData(
    LayoutObject => $LayoutObject,
    Key          => 'SomethingElse',
    Value        => 'x',
);
my $ValueFromCache2 = $FormCacheObject->GetFormData(
    LayoutObject => $LayoutObject,
    Key          => 'DynamicField_X_PossibleValues',
);

is( $ValueFromCache2, $Value, 'Get persistent data' );

# remove the FormID
$FormCacheObject->FormIDRemove(
    FormID => $FormID,
);

my $ValueFromCache3 = $FormCacheObject->GetFormData(
    LayoutObject => $LayoutObject,
);

is( $ValueFromCache3, {}, 'Form cache removed' );

done_testing;
