# --
# OTOBO is a web-based ticketing system for service organisations.
# --
# Copyright (C) 2001-2021 OTRS AG, https://otrs.com/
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

# core modules

# CPAN modules
use Test2::V0;

# OTOBO modules
use Kernel::System::UnitTest::RegisterDriver;    # Set up $Kernel::OM and the test driver $Self
use Kernel::GenericInterface::Debugger;
use Kernel::GenericInterface::Operation::Ticket::TicketCreate;
use Kernel::GenericInterface::Operation::Ticket::TicketUpdate;

our $Self;

$Kernel::OM->ObjectParamAdd(
    'Kernel::System::UnitTest::Helper' => {
        RestoreDatabase => 1,
    },
);
my $Helper   = $Kernel::OM->Get('Kernel::System::UnitTest::Helper');
my $RandomID = $Helper->GetRandomID();

# disable DNS lookups
$Helper->ConfigSettingChange(
    Valid => 1,
    Key   => 'CheckMXRecord',
    Value => 0,
);

my $UserLogin = $Helper->TestUserCreate(
    Groups => [ 'admin', 'users' ],
);
my $Password = $UserLogin;

my $CustomerUserLogin = $Helper->TestCustomerUserCreate();
my $CustomerPassword  = $CustomerUserLogin;
my $CustomerFrom      = qq{"$CustomerUserLogin $CustomerUserLogin" <$CustomerUserLogin\@localunittest.com>};

my $WebserviceID = $Kernel::OM->Get('Kernel::System::GenericInterface::Webservice')->WebserviceAdd(
    Name   => '-Test-' . $RandomID,
    Config => {
        Debugger => {
            DebugThreshold => 'debug',
        },
        Provider => {
            Transport => {
                Type => '',
            },
        },
    },
    ValidID => 1,
    UserID  => 1,
);
ok( $WebserviceID, 'added web service' );

my $DebuggerObject = Kernel::GenericInterface::Debugger->new(
    DebuggerConfig => {
        DebugThreshold => 'debug',
        TestMode       => 1,
    },
    WebserviceID      => $WebserviceID,
    CommunicationType => 'Provider',
);

my $RunOperation = sub {
    my (%Param) = @_;

    my $OperationObject = "Kernel::GenericInterface::Operation::Ticket::$Param{Operation}"->new(
        DebuggerObject => $DebuggerObject,
        WebserviceID   => $WebserviceID,
    );

    return $OperationObject->Run(
        Data => $Param{Data},
    );
};

my $ArticleDataGet = sub {
    my (%Param) = @_;

    my $ArticleBackendObject = $Kernel::OM->Get('Kernel::System::Ticket::Article')->BackendForArticle(
        TicketID  => $Param{TicketID},
        ArticleID => $Param{ArticleID},
    );

    return $ArticleBackendObject->ArticleGet(
        TicketID  => $Param{TicketID},
        ArticleID => $Param{ArticleID},
    );
};

my $TicketDataGet = sub {
    my (%Param) = @_;

    return $Kernel::OM->Get('Kernel::System::Ticket')->TicketGet(
        TicketID => $Param{TicketID},
        UserID   => 1,
    );
};

my $Type = $Kernel::OM->Get('Kernel::Config')->Get('Ticket::Type::Default') || 'Unclassified';

my %Ticket = (
    Title        => 'Customer restriction ' . $RandomID,
    Queue        => 'Raw',
    Type         => $Type,
    State        => 'new',
    Priority     => '3 normal',
    CustomerUser => $CustomerUserLogin,
);

my %ForgedArticle = (
    Subject              => 'Article subject',
    Body                 => 'Article body',
    ContentType          => 'text/plain; charset=UTF8',
    SenderType           => 'agent',
    IsVisibleForCustomer => 0,
    From                 => 'IT Support <helpdesk@localunittest.com>',
);

my %CustomerAuth = (
    CustomerUserLogin => $CustomerUserLogin,
    Password          => $CustomerPassword,
);

# TicketCreate as customer: agent article attributes are overwritten
my $CustomerCreate = $RunOperation->(
    Operation => 'TicketCreate',
    Data      => {
        %CustomerAuth,
        Ticket  => {%Ticket},
        Article => {%ForgedArticle},
    },
);
ok( $CustomerCreate->{Data}->{TicketID}, 'customer create returns a ticket' );

my $CustomerTicketID = $CustomerCreate->{Data}->{TicketID};

subtest 'TicketCreate as customer forces customer article' => sub {
    my %Article = $ArticleDataGet->(
        TicketID  => $CustomerTicketID,
        ArticleID => $CustomerCreate->{Data}->{ArticleID},
    );

    is( $Article{SenderType},           'customer',    'SenderType is forced to customer' );
    is( $Article{IsVisibleForCustomer}, 1,             'IsVisibleForCustomer is forced to 1' );
    is( $Article{From},                 $CustomerFrom, 'From is taken from the authenticated customer' );
};

my $OtherCustomerLogin = $Helper->TestCustomerUserCreate();

subtest 'TicketCreate as customer ignores customer and article addressing' => sub {
    my $Result = $RunOperation->(
        Operation => 'TicketCreate',
        Data      => {
            %CustomerAuth,
            Ticket => {
                %Ticket,
                Title        => 'Other customer ' . $RandomID,
                CustomerUser => $OtherCustomerLogin,
                CustomerID   => 'someone-else',
            },
            Article => {
                %ForgedArticle,
                To  => 'someone@example.com',
                Cc  => 'cc@example.com',
                Bcc => 'bcc@example.com',
            },
        },
    );
    ok( $Result->{Data}->{TicketID}, 'ticket was created' );

    my %TicketData = $TicketDataGet->( TicketID => $Result->{Data}->{TicketID} );
    is( $TicketData{CustomerUserID}, $CustomerUserLogin, 'CustomerUser is the authenticated customer' );
    is( $TicketData{CustomerID},     $CustomerUserLogin, 'CustomerID is taken from the authenticated customer' );

    my %Article = $ArticleDataGet->(
        TicketID  => $Result->{Data}->{TicketID},
        ArticleID => $Result->{Data}->{ArticleID},
    );
    is( $Article{Cc}  || '', '', 'Cc is ignored' );
    is( $Article{Bcc} || '', '', 'Bcc is ignored' );
};

subtest 'TicketCreate as customer rejects agent related ticket attributes' => sub {
    my %Forbidden = (
        Owner       => $UserLogin,
        Responsible => $UserLogin,
        Lock        => 'lock',
        PendingTime => { Diff => 60 },
    );

    for my $Field ( sort keys %Forbidden ) {
        my $Result = $RunOperation->(
            Operation => 'TicketCreate',
            Data      => {
                %CustomerAuth,
                Ticket => {
                    %Ticket,
                    Title  => "Customer $Field $RandomID",
                    $Field => $Forbidden{$Field},
                },
                Article => {%ForgedArticle},
            },
        );

        is(
            $Result->{Data}->{Error}->{ErrorCode},
            'TicketCreate.InvalidParameter',
            "customer $Field is rejected",
        );
    }
};

subtest 'TicketUpdate as customer' => sub {
    my $PendingTime = $RunOperation->(
        Operation => 'TicketUpdate',
        Data      => {
            %CustomerAuth,
            TicketID => $CustomerTicketID,
            Ticket   => {
                PendingTime => {
                    Diff => 60,
                },
            },
        },
    );
    ok( $PendingTime->{Data}->{TicketID}, 'PendingTime update is accepted' );

    my $Reassign = $RunOperation->(
        Operation => 'TicketUpdate',
        Data      => {
            %CustomerAuth,
            TicketID => $CustomerTicketID,
            Ticket   => {
                CustomerUser => $OtherCustomerLogin,
                CustomerID   => 'someone-else',
            },
        },
    );
    ok( $Reassign->{Data}->{TicketID}, 'update ignores CustomerUser and CustomerID' );

    my %TicketData = $TicketDataGet->( TicketID => $CustomerTicketID );
    is( $TicketData{CustomerUserID}, $CustomerUserLogin, 'ticket customer user is unchanged' );
    is( $TicketData{CustomerID},     $CustomerUserLogin, 'ticket customer ID is unchanged' );

    for my $Field (qw(Owner Responsible)) {
        my $Result = $RunOperation->(
            Operation => 'TicketUpdate',
            Data      => {
                %CustomerAuth,
                TicketID => $CustomerTicketID,
                Ticket   => {
                    $Field => $UserLogin,
                },
            },
        );

        is(
            $Result->{Data}->{Error}->{ErrorCode},
            'TicketUpdate.InvalidParameter',
            "customer $Field update is rejected",
        );
    }

    my $ArticleUpdate = $RunOperation->(
        Operation => 'TicketUpdate',
        Data      => {
            %CustomerAuth,
            TicketID => $CustomerTicketID,
            Article  => {%ForgedArticle},
        },
    );
    ok( $ArticleUpdate->{Data}->{ArticleID}, 'update article returns an article' );

    my %Article = $ArticleDataGet->(
        TicketID  => $CustomerTicketID,
        ArticleID => $ArticleUpdate->{Data}->{ArticleID},
    );
    is( $Article{SenderType},           'customer',    'SenderType is forced to customer' );
    is( $Article{IsVisibleForCustomer}, 1,             'IsVisibleForCustomer is forced to 1' );
    is( $Article{From},                 $CustomerFrom, 'From is taken from the authenticated customer' );
};

subtest 'TicketCreate as agent keeps article attributes' => sub {
    my $Result = $RunOperation->(
        Operation => 'TicketCreate',
        Data      => {
            UserLogin => $UserLogin,
            Password  => $Password,
            Ticket    => {
                %Ticket,
                Title => 'Agent article ' . $RandomID,
            },
            Article => {%ForgedArticle},
        },
    );
    ok( $Result->{Data}->{TicketID}, 'agent create returns a ticket' );

    my %Article = $ArticleDataGet->(
        TicketID  => $Result->{Data}->{TicketID},
        ArticleID => $Result->{Data}->{ArticleID},
    );
    is( $Article{SenderType},           'agent', 'SenderType is kept' );
    is( $Article{IsVisibleForCustomer}, 0,       'IsVisibleForCustomer is kept' );
};

done_testing;
