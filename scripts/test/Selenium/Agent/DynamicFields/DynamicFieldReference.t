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
use Kernel::System::UnitTest::RegisterOM;    # Set up $Kernel::OM
use Kernel::System::UnitTest::Selenium;

my $Selenium = Kernel::System::UnitTest::Selenium->new( LogExecuteCommandActive => 1 );

$Selenium->RunTest(
    sub {

        # Preparations
        # Creating necessary objects
        my $Helper             = $Kernel::OM->Get('Kernel::System::UnitTest::Helper');
        my $DynamicFieldObject = $Kernel::OM->Get('Kernel::System::DynamicField');
        my $CustomerUserObject = $Kernel::OM->Get('Kernel::System::CustomerUser');
        my $TicketObject       = $Kernel::OM->Get('Kernel::System::Ticket');

        # Disable CheckEmailAddresses feature
        $Helper->ConfigSettingChange(
            Valid => 1,
            Key   => 'CheckEmailAddresses',
            Value => 0
        );

        my $RandomID    = $Helper->GetRandomID();
        my $ScriptAlias = $Kernel::OM->Get('Kernel::Config')->Get('ScriptAlias');
        my @DeleteTicketIDs;
        my $Success;

        # create DF TicketReference
        my $DynamicFieldName = 'TicketReference' . $RandomID;
        my $DynamicFieldID   = $DynamicFieldObject->DynamicFieldAdd(
            Name       => $DynamicFieldName,
            Label      => $DynamicFieldName,
            FieldOrder => 9990,
            FieldType  => 'Ticket',
            Config     => {
                DisplayType                => '',
                EditFieldMode              => 'AutoComplete',
                ImportSearchAttribute      => '',
                LinkDirection              => 'ReferencingIsSource',
                LinkObjectForReferenceType => '',
                MultiValue                 => 0,
                Multiselect                => 0,
                PossibleNone               => 1,
                Queue                      => [
                    $Kernel::OM->Get('Kernel::System::Queue')->QueueLookup( Queue => 'Postmaster' ),
                ],
                ReferenceFilterList  => [],
                ReferencedObjectType => 'Ticket',
                SearchAttribute      => '',
                Tooltip              => '',
            },
            ObjectType => 'Ticket',
            ValidID    => 1,
            UserID     => 1,
            Reorder    => 1,
        );

        # Add the field to the relevant screens
        for my $Key (
            'AgentTicketEmail###DynamicField',
            'AgentTicketFreeText###DynamicField',
            'AgentTicketPhone###DynamicField',
            )
        {
            $Helper->ConfigSettingChange(
                Valid => 1,
                Key   => "Ticket::Frontend::$Key",
                Value => {
                    $DynamicFieldName => 1,
                }
            );
        }

        # Create test user and login
        my ($TestUserLogin) = $Helper->TestUserCreate(
            Groups => [ 'admin', 'users' ],
        ) || die "Did not get test user";

        $Selenium->Login(
            Type     => 'Agent',
            User     => $TestUserLogin,
            Password => $TestUserLogin,
        );

        # Creating customer user for testing screens which require an existing ticket
        my $TestCustomerUser = $Helper->TestCustomerUserCreate()
            || die "Did not get test customer user";
        my %TestCustomerUserID = $CustomerUserObject->CustomerUserDataGet( User => $TestCustomerUser );

        # Create tickets as values for TicketReference field
        my $ValueTicket1Number = $TicketObject->TicketCreateNumber();
        my $ValueTicket1ID     = $TicketObject->TicketCreate(
            TN           => $ValueTicket1Number,
            Title        => 'TicketGood' . $RandomID,
            Queue        => 'Postmaster',
            Lock         => 'unlock',
            Priority     => '3 normal',
            State        => 'new',
            CustomerID   => $TestCustomerUserID{UserCustomerID},
            CustomerUser => $TestCustomerUser,
            OwnerID      => 1,
            UserID       => 1,
        );
        ok( $ValueTicket1ID, "Ticket is created - $ValueTicket1ID" );
        push @DeleteTicketIDs, $ValueTicket1ID;

        my $ValueTicket2Number = $TicketObject->TicketCreateNumber();
        my $ValueTicket2ID     = $TicketObject->TicketCreate(
            TN           => $ValueTicket2Number,
            Title        => 'TicketBad' . $RandomID,
            Queue        => 'Raw',
            Lock         => 'unlock',
            Priority     => '3 normal',
            State        => 'new',
            CustomerID   => $TestCustomerUserID{UserCustomerID},
            CustomerUser => $TestCustomerUser,
            OwnerID      => 1,
            UserID       => 1,
        );
        ok( $ValueTicket2ID, "Ticket is created - $ValueTicket2ID" );
        push @DeleteTicketIDs, $ValueTicket2ID;

        # Navigate to Screens which don't require an existing ticket
        for my $Page (qw(AgentTicketEmail AgentTicketPhone)) {

            # test good case (should work)
            $Selenium->VerifiedGet("${ScriptAlias}index.pl?Action=$Page;DynamicField_$DynamicFieldName=$ValueTicket1ID");

            # Verify that field is displayed
            my $Element = $Selenium->find_element( "#DynamicField_$DynamicFieldName", 'css' );
            ok( $Element->is_enabled(), 'Hidden reference element is present' );
            $Selenium->WaitFor(
                JavaScript => "return typeof(\$) === 'function' && \$('#DynamicField_$DynamicFieldName').val() === '$ValueTicket1ID'"
            );

            # test bad case (should not work)
            $Selenium->VerifiedGet("${ScriptAlias}index.pl?Action=$Page;DynamicField_$DynamicFieldName=$ValueTicket2ID");

            # Verify that field is displayed
            $Element = $Selenium->find_element( "#DynamicField_$DynamicFieldName", 'css' );
            ok( $Element->is_enabled(), 'Hidden reference element is present' );
            $Selenium->WaitFor(
                JavaScript => "return typeof(\$) === 'function' && \$('#DynamicField_$DynamicFieldName').val() === ''"
            );
        }

        # Create ticket for screens which require one
        my $TicketNumber = $TicketObject->TicketCreateNumber();
        my $TicketID     = $TicketObject->TicketCreate(
            TN           => $TicketNumber,
            Title        => 'Some Ticket Title',
            Queue        => 'Raw',
            Lock         => 'unlock',
            Priority     => '3 normal',
            State        => 'new',
            CustomerID   => $TestCustomerUserID{UserCustomerID},
            CustomerUser => $TestCustomerUser,
            OwnerID      => 1,
            UserID       => 1,
        );
        ok( $TicketID, "Ticket is created - $TicketID" );
        push @DeleteTicketIDs, $TicketID;

        # Create test article for test ticket
        my $ArticleBackendObject =
            $Kernel::OM->Get('Kernel::System::Ticket::Article')->BackendForChannel(
                ChannelName => 'Phone',
            );

        my $ArticleID = $ArticleBackendObject->ArticleCreate(
            TicketID             => $TicketID,
            SenderType           => 'customer',
            IsVisibleForCustomer => 1,
            Subject              => 'Subject' . $RandomID,
            Body                 => 'Text' . $RandomID,
            Charset              => 'charset=ISO-8859-15',
            MimeType             => 'text/plain',
            HistoryType          => 'AddNote',
            HistoryComment       => 'Some free text',
            UserID               => 1,
        );
        ok( $ArticleID, "Article #1 is created - $ArticleID" );

        # Navigate to Screens which do require an existing ticket
        for my $Page (qw(AgentTicketFreeText)) {

            # test good case (should work)
            $Selenium->VerifiedGet("${ScriptAlias}index.pl?Action=$Page;TicketID=$TicketID;DynamicField_$DynamicFieldName=$ValueTicket1ID");

            # Verify that field is displayed
            my $Element = $Selenium->find_element( "#DynamicField_$DynamicFieldName", 'css' );
            ok( $Element->is_enabled(), 'Hidden reference element is present' );
            $Selenium->WaitFor(
                JavaScript => "return typeof(\$) === 'function' && \$('#DynamicField_$DynamicFieldName').val() === '$ValueTicket1ID'"
            );

            # test bad case (should not work)
            $Selenium->VerifiedGet("${ScriptAlias}index.pl?Action=$Page;TicketID=$TicketID;DynamicField_$DynamicFieldName=$ValueTicket2ID");

            # Verify that field is displayed
            $Element = $Selenium->find_element( "#DynamicField_$DynamicFieldName", 'css' );
            ok( $Element->is_enabled(), 'Hidden reference element is present' );
            $Selenium->WaitFor(
                JavaScript => "return typeof(\$) === 'function' && \$('#DynamicField_$DynamicFieldName').val() === ''"
            );
        }

        # Delete test tickets
        for my $TicketID (@DeleteTicketIDs) {
            $Success = $TicketObject->TicketDelete(
                TicketID => $TicketID,
                UserID   => 1,
            );

            # Ticket deletion could fail if apache still writes to ticket history. Try again in this case.
            if ( !$Success ) {
                sleep 3;
                $Success = $TicketObject->TicketDelete(
                    TicketID => $TicketID,
                    UserID   => 1,
                );
            }
            ok( $Success, "TicketID $TicketID is deleted" );
        }

        # Delete created test DynamicField.
        $Success = $DynamicFieldObject->DynamicFieldDelete(
            ID     => $DynamicFieldID,
            UserID => 1,
        );
        ok( $Success, "DynamicFieldID $DynamicFieldID is deleted" );
    }
);

done_testing;
