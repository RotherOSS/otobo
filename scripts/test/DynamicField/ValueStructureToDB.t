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

# core modules

# CPAN modules
use Test2::V0;

# OTOBO modules
use Kernel::System::UnitTest::RegisterOM;    # Set up $Kernel::OM

my $DriverObject = $Kernel::OM->Get('Kernel::System::DynamicField::Driver::Text');

my @Tests = (
    {
        Name     => 'single value',
        Param    => { Value => 'a' },
        Expected => [ { ValueText => 'a' } ],
    },
    {
        Name  => 'multivalue, array ref',
        Param => {
            Value      => [ 'a', 'b' ],
            MultiValue => 1
        },
        Expected => [
            {
                ValueText  => 'a',
                IndexValue => 0
            },
            {
                ValueText  => 'b',
                IndexValue => 1
            }
        ],
    },

    # a plain string for a multivalue field, e.g. from a PostMaster filter, see issue #6622
    {
        Name  => 'multivalue, plain string',
        Param => {
            Value      => 'a',
            MultiValue => 1
        },
        Expected => [ { ValueText => 'a', IndexValue => 0 } ],
    },
    {
        Name  => 'multivalue in set, array refs',
        Param => {
            Value      => [ [ 'a', 'b' ], ['c'] ],
            MultiValue => 1,
            Set        => 1,
        },
        Expected => [
            {
                ValueText  => 'a',
                IndexSet   => 0,
                IndexValue => 0
            },
            {
                ValueText  => 'b',
                IndexSet   => 0,
                IndexValue => 1
            },
            {
                ValueText  => 'c',
                IndexSet   => 1,
                IndexValue => 0
            },
        ],
    },
    {
        Name  => 'multivalue in set, plain string as set entry',
        Param => {
            Value      => [ 'a', ['b'] ],
            MultiValue => 1,
            Set        => 1,
        },
        Expected => [
            {
                ValueText  => 'a',
                IndexSet   => 0,
                IndexValue => 0
            },
            {
                ValueText  => 'b',
                IndexSet   => 1,
                IndexValue => 0
            },
        ],
    },
);

for my $Test (@Tests) {
    my $DBValue = $DriverObject->ValueStructureToDB(
        ValueKey => 'ValueText',
        $Test->{Param}->%*,
    );
    is( $DBValue, $Test->{Expected}, $Test->{Name} );
}

# the caller's set value must not be changed
my $SetValue = [ 'a', ['b'] ];
$DriverObject->ValueStructureToDB(
    ValueKey   => 'ValueText',
    Value      => $SetValue,
    MultiValue => 1,
    Set        => 1,
);
is( $SetValue, [ 'a', ['b'] ], 'set value of the caller is unchanged' );

# anything but a plain string or an array ref is a programming error and dies
ok(
    dies {
        $DriverObject->ValueStructureToDB(
            ValueKey   => 'ValueText',
            Value      => { a => 1 },
            MultiValue => 1,
        );
    },
    'multivalue, hash ref dies',
);

done_testing;
