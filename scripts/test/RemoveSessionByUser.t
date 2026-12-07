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
use utf8;

# Set up the test driver $Self when we are running as a standalone script.
use Kernel::System::UnitTest::RegisterDriver;

use vars (qw($Self));

my $SessionObject = $Kernel::OM->Get('Kernel::System::AuthSession');
my $UserObject    = $Kernel::OM->Get('Kernel::System::User');

$Kernel::OM->ObjectParamAdd(
    'Kernel::System::UnitTest::Helper' => {
        RestoreDatabase => 1,
    },
);
my $Helper = $Kernel::OM->Get('Kernel::System::UnitTest::Helper');

# Create test users and a session for every one.
my @TestUserLogins;
for my $Count ( 1 .. 3 ) {
    my ( $TestUserLogin, $TestUserID ) = $Helper->TestUserCreate();
    push @TestUserLogins, $TestUserLogin;

    my %UserData = $UserObject->GetUserData(
        UserID        => $TestUserID,
        NoOutOfOffice => 1,
    );

    my $NewSessionID = $SessionObject->CreateSessionID(
        %UserData,
        UserLastRequest => $Kernel::OM->Create('Kernel::System::DateTime')->ToEpoch(),
        UserType        => 'User',
        SessionSource   => 'AgentInterface',
    );
    $Self->True(
        $NewSessionID,
        "SessionID '$NewSessionID' is created for user '$TestUserLogin'",
    );
}

# Check if all sessions exist.
my @SessionIDs = $SessionObject->GetAllSessionIDs();
my %SessionDataLoginBefore;

for my $SessionID (@SessionIDs) {
    my %SessionData = $SessionObject->GetSessionIDData(
        SessionID => $SessionID,
    );
    $SessionDataLoginBefore{ $SessionData{UserLogin} } = 1;
}

for my $TestUserLogin (@TestUserLogins) {
    $Self->True(
        $SessionDataLoginBefore{$TestUserLogin},
        "User '$TestUserLogin' is found",
    );
}

my $TestUserLoginRemoveSession = $TestUserLogins[0];

# Remove session from one test user.
my $Success = $SessionObject->RemoveSessionByUser(
    UserLogin => $TestUserLoginRemoveSession,
);
$Self->True(
    $Success,
    "Session from user '$TestUserLoginRemoveSession' is deleted",
);

# Check if only appropriate session is removed.
@SessionIDs = $SessionObject->GetAllSessionIDs();
my %SessionDataLoginAfter;

for my $SessionID (@SessionIDs) {
    my %SessionData = $SessionObject->GetSessionIDData(
        SessionID => $SessionID,
    );
    $SessionDataLoginAfter{ $SessionData{UserLogin} } = 1;
}

for my $TestUserLogin (@TestUserLogins) {
    if ( $TestUserLogin eq $TestUserLoginRemoveSession ) {
        $Self->False(
            $SessionDataLoginAfter{$TestUserLogin},
            "User '$TestUserLogin' is not found",
        );
    }
    else {
        $Self->True(
            $SessionDataLoginAfter{$TestUserLogin},
            "User '$TestUserLogin' is found",
        );
    }
}

my $CustomerUserObject = $Kernel::OM->Get('Kernel::System::CustomerUser');

# Same login, both types. Omitting UserType still removes every matching session.
my ( $SharedLogin, $SharedUserID ) = $Helper->TestUserCreate();
_CustomerUserCreate(
    UserLogin => $SharedLogin,
);

my %SharedUserData = $UserObject->GetUserData(
    UserID        => $SharedUserID,
    NoOutOfOffice => 1,
);
my %SharedCustomerUserData = $CustomerUserObject->CustomerUserDataGet(
    User => $SharedLogin,
);

my $SharedAgentSessionID = $SessionObject->CreateSessionID(
    %SharedUserData,
    UserLastRequest => $Kernel::OM->Create('Kernel::System::DateTime')->ToEpoch(),
    UserType        => 'User',
    SessionSource   => 'AgentInterface',
);
my $SharedCustomerSessionID = $SessionObject->CreateSessionID(
    %SharedCustomerUserData,
    UserLastRequest => $Kernel::OM->Create('Kernel::System::DateTime')->ToEpoch(),
    UserType        => 'Customer',
    SessionSource   => 'CustomerInterface',
);
$Self->True(
    $SharedAgentSessionID && $SharedCustomerSessionID,
    "Sessions for shared login '$SharedLogin' are created",
);

$Success = $SessionObject->RemoveSessionByUser(
    UserLogin => $SharedLogin,
    UserType  => 'Agent',
);
$Self->False(
    $Success,
    'RemoveSessionByUser() rejects an invalid UserType',
);
$Self->True(
    _SessionExists(
        UserLogin => $SharedLogin,
        UserType  => 'User',
    ),
    "Agent session for '$SharedLogin' is kept after an invalid UserType",
);
$Self->True(
    _SessionExists(
        UserLogin => $SharedLogin,
        UserType  => 'Customer',
    ),
    "Customer session for '$SharedLogin' is kept after an invalid UserType",
);

$Success = $SessionObject->RemoveSessionByUser(
    UserLogin => $SharedLogin,
);
$Self->True(
    $Success,
    "Sessions for shared login '$SharedLogin' are deleted without UserType",
);
$Self->False(
    _SessionExists(
        UserLogin => $SharedLogin,
        UserType  => 'User',
    ),
    "Agent session for '$SharedLogin' is not found",
);
$Self->False(
    _SessionExists(
        UserLogin => $SharedLogin,
        UserType  => 'Customer',
    ),
    "Customer session for '$SharedLogin' is not found",
);

# Same login again. UserType removes only the given type.
my ( $TypedLogin, $TypedUserID ) = $Helper->TestUserCreate();
_CustomerUserCreate(
    UserLogin => $TypedLogin,
);

my %TypedUserData = $UserObject->GetUserData(
    UserID        => $TypedUserID,
    NoOutOfOffice => 1,
);
my %TypedCustomerUserData = $CustomerUserObject->CustomerUserDataGet(
    User => $TypedLogin,
);

$Self->True(
    $SessionObject->CreateSessionID(
        %TypedUserData,
        UserLastRequest => $Kernel::OM->Create('Kernel::System::DateTime')->ToEpoch(),
        UserType        => 'User',
        SessionSource   => 'AgentInterface',
    ),
    "Agent session for '$TypedLogin' is created",
);
$Self->True(
    $SessionObject->CreateSessionID(
        %TypedCustomerUserData,
        UserLastRequest => $Kernel::OM->Create('Kernel::System::DateTime')->ToEpoch(),
        UserType        => 'Customer',
        SessionSource   => 'CustomerInterface',
    ),
    "Customer session for '$TypedLogin' is created",
);

$Success = $SessionObject->RemoveSessionByUser(
    UserLogin => $TypedLogin,
    UserType  => 'User',
);
$Self->True(
    $Success,
    "Agent session for '$TypedLogin' is deleted",
);
$Self->False(
    _SessionExists(
        UserLogin => $TypedLogin,
        UserType  => 'User',
    ),
    "Agent session for '$TypedLogin' is not found",
);
$Self->True(
    _SessionExists(
        UserLogin => $TypedLogin,
        UserType  => 'Customer',
    ),
    "Customer session for '$TypedLogin' is kept",
);

$Success = $SessionObject->RemoveSessionByUser(
    UserLogin => $TypedLogin,
    UserType  => 'Customer',
);
$Self->True(
    $Success,
    "Customer session for '$TypedLogin' is deleted",
);
$Self->False(
    _SessionExists(
        UserLogin => $TypedLogin,
        UserType  => 'Customer',
    ),
    "Customer session for '$TypedLogin' is not found",
);

# Restore to the previous state is done by RestoreDatabase.

$Self->DoneTesting();

sub _SessionExists {
    my (%Param) = @_;

    my $SessionObject = $Kernel::OM->Get('Kernel::System::AuthSession');

    SESSIONID:
    for my $SessionID ( $SessionObject->GetAllSessionIDs() ) {
        my %SessionData = $SessionObject->GetSessionIDData(
            SessionID => $SessionID,
        );

        next SESSIONID if ( $SessionData{UserLogin} // '' ) ne $Param{UserLogin};
        next SESSIONID if ( $SessionData{UserType}  // '' ) ne $Param{UserType};

        return 1;
    }

    return 0;
}

sub _CustomerUserCreate {
    my (%Param) = @_;

    # Disable email checks to create the customer user.
    my $ConfigObject = $Kernel::OM->Get('Kernel::Config');
    local $ConfigObject->{CheckEmailAddresses} = 0;

    my $CustomerUserLogin = $Kernel::OM->Get('Kernel::System::CustomerUser')->CustomerUserAdd(
        Source         => 'CustomerUser',
        UserFirstname  => $Param{UserLogin},
        UserLastname   => $Param{UserLogin},
        UserCustomerID => $Param{UserLogin},
        UserLogin      => $Param{UserLogin},
        UserPassword   => $Param{UserLogin},
        UserEmail      => $Param{UserLogin} . '@localunittest.com',
        ValidID        => 1,
        UserID         => 1,
    );
    $Self->True(
        $CustomerUserLogin,
        "Customer user '$Param{UserLogin}' is created",
    );

    return $CustomerUserLogin;
}
