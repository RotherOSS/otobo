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
use Kernel::System::PostMaster ();

# a PostMaster filter sets a multivalue dynamic field from a plain string, see issue #6622

$Kernel::OM->ObjectParamAdd(
    'Kernel::System::UnitTest::Helper' => {
        RestoreDatabase => 1,
    },
);
my $Helper = $Kernel::OM->Get('Kernel::System::UnitTest::Helper');

my $ConfigObject = $Kernel::OM->Get('Kernel::Config');

my $FieldName = 'MultiValueDropdown' . $Helper->GetRandomID();
my $FieldID   = $Kernel::OM->Get('Kernel::System::DynamicField')->DynamicFieldAdd(
    Name       => $FieldName,
    Label      => $FieldName,
    FieldOrder => 9991,
    FieldType  => 'Dropdown',
    ObjectType => 'Ticket',
    Config     => {
        MultiValue     => 1,
        PossibleValues => {
            Value1 => 'Value1',
            Value2 => 'Value2',
        },
    },
    ValidID => 1,
    UserID  => 1,
);
ok( $FieldID, "DynamicFieldAdd() for $FieldName" );

$ConfigObject->Set(
    Key   => 'PostmasterX-Header',
    Value => [ $ConfigObject->Get('PostmasterX-Header')->@*, "X-OTOBO-DynamicField-$FieldName" ],
);

my $PostMasterFilter = $Kernel::OM->Get('Kernel::System::PostMaster::Filter');
$PostMasterFilter->FilterAdd(
    Name           => "Filter$FieldName",
    ValidID        => 1,                    # needed from 11.1 on
    StopAfterMatch => 0,
    Match          => [
        {
            Key   => 'Subject',
            Value => 'MultiValue test',
        },
    ],
    Set => [
        {
            Key   => "X-OTOBO-DynamicField-$FieldName",
            Value => 'Value1',
        },
    ],
);

my $Email = 'From: Sender <sender@example.com>
To: Some Name <recipient@example.com>
Subject: MultiValue test

Some text.
';

my @Return;
{
    my $CommunicationLogObject = $Kernel::OM->Create(
        'Kernel::System::CommunicationLog',
        ObjectParams => {
            Transport => 'Email',
            Direction => 'Incoming',
        },
    );
    $CommunicationLogObject->ObjectLogStart( ObjectLogType => 'Message' );

    my $PostMasterObject = Kernel::System::PostMaster->new(
        CommunicationLogObject => $CommunicationLogObject,
        Email                  => \$Email,
    );

    @Return = $PostMasterObject->Run();

    $CommunicationLogObject->ObjectLogStop(
        ObjectLogType => 'Message',
        Status        => 'Successful',
    );
    $CommunicationLogObject->CommunicationStop(
        Status => 'Successful',
    );
}

is( $Return[0] || 0, 1, 'Run() - NewTicket' );
ok( $Return[1], 'Run() - TicketID' );

$Kernel::OM->ObjectsDiscard( Objects => ['Kernel::System::Ticket'] );
my %Ticket = $Kernel::OM->Get('Kernel::System::Ticket')->TicketGet(
    TicketID      => $Return[1],
    DynamicFields => 1,
);
is( $Ticket{"DynamicField_$FieldName"}, ['Value1'], 'multivalue field holds the filter value' );

# the article is created after the dynamic fields are set
my @Articles = $Kernel::OM->Get('Kernel::System::Ticket::Article')->ArticleList(
    TicketID => $Return[1],
);
is( scalar @Articles, 1, 'email article was created' );

done_testing;
