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

package Kernel::System::DynamicField::Driver::Base;

use v5.24;
use strict;
use warnings;
use namespace::autoclean;
use utf8;

# core modules

# CPAN modules
use List::AllUtils qw(any last_index);

# OTOBO modules
use Kernel::System::VariableCheck qw(DataIsDifferent IsHashRefWithData IsArrayRefWithData IsPositiveInteger);

our @ObjectDependencies = (
    'Kernel::System::DynamicFieldValue',
    'Kernel::System::Log',
);

=head1 NAME

Kernel::System::DynamicField::Driver::Base - common dynamic field backend functions

=head1 PUBLIC INTERFACE

=cut

sub ValueIsDifferent {
    my ( $Self, %Param ) = @_;

    # handle array comparison
    if ( ref $Param{Value1} eq 'ARRAY' ) {

        # strip trailing empty values and map empty strings to undef
        #   for comparison of frontend value with database value
        my @Values = map { ( defined $_ && $_ eq '' ) ? undef : $_ } $Param{Value1}->@*;
        if ( any { defined $_ } @Values ) {
            splice( @Values, ( last_index { defined $_ } @Values ) + 1 );
        }
        else {
            @Values = ();
        }
        $Param{Value1} = \@Values;

        # special case where the values are different but they should be reported as equals
        if ( !defined $Param{Value2} && !$Param{Value1}->@* ) {
            return;
        }
    }

    if ( ref $Param{Value2} eq 'ARRAY' ) {

        # strip trailing empty values and map empty strings to undef
        #   for comparison of frontend value with database value
        my @Values = map { ( defined $_ && $_ eq '' ) ? undef : $_ } $Param{Value2}->@*;
        if ( any { defined $_ } @Values ) {
            splice( @Values, ( last_index { defined $_ } @Values ) + 1 );
        }
        else {
            @Values = ();
        }
        $Param{Value2} = \@Values;

        # special case where the values are different but they should be reported as equals
        if ( !defined $Param{Value1} && !$Param{Value2}->@* ) {
            return;
        }
    }

    # special cases where the values are different but they should be reported as equals
    # NOTE in case that either Value1 or Value2 is an array ref, we rely on stringified
    #   array references not being empty for this to work
    return if !defined $Param{Value1} && ( defined $Param{Value2} && $Param{Value2} eq '' );
    return if !defined $Param{Value2} && ( defined $Param{Value1} && $Param{Value1} eq '' );

    # compare the results
    return DataIsDifferent(
        Data1 => \$Param{Value1},
        Data2 => \$Param{Value2},
    );
}

sub ValueDelete {
    my ( $Self, %Param ) = @_;

    return $Kernel::OM->Get('Kernel::System::DynamicFieldValue')->ValueDelete(
        FieldID  => $Param{DynamicFieldConfig}->{ID},
        ObjectID => $Param{ObjectID},
        UserID   => $Param{UserID},
    );
}

sub AllValuesDelete {
    my ( $Self, %Param ) = @_;

    return $Kernel::OM->Get('Kernel::System::DynamicFieldValue')->AllValuesDelete(
        FieldID => $Param{DynamicFieldConfig}->{ID},
        UserID  => $Param{UserID},
    );
}

sub HasBehavior {
    my ( $Self, %Param ) = @_;

    # return fail if Behaviors hash does not exists
    return unless IsHashRefWithData( $Self->{Behaviors} );

    # avoid hash lookup with an undefined value
    return unless defined $Param{Behavior};

    # return success if the dynamic field has the expected behavior
    return $Self->{Behaviors}->{ $Param{Behavior} } ? 1 : undef;
}

sub SearchFieldPreferences {
    my ( $Self, %Param ) = @_;

    return [
        {
            Type        => '',
            LabelSuffix => '',
        },
    ];
}

=head2 EditLabelRender()

creates the label HTML to be used in edit masks.

    my $LabelHTML = $BackendObject->EditLabelRender(
        DynamicFieldConfig => $DynamicFieldConfig,      # complete config of the DynamicField
        FieldName          => 'TheField',               # the value to be set on the 'for' attribute
        AdditionalText     => 'Between'                 # other text to be placed next to FieldName
        Mandatory          => 1,                        # 0 or 1,
    );

=cut

sub EditLabelRender {
    my ( $Self, %Param ) = @_;

    # check needed stuff
    for my $Needed (qw(DynamicFieldConfig FieldName)) {
        if ( !$Param{$Needed} ) {
            $Kernel::OM->Get('Kernel::System::Log')->Log(
                Priority => 'error',
                Message  => "Need $Needed!"
            );
            return;
        }
    }

    # check DynamicFieldConfig (general)
    if ( !IsHashRefWithData( $Param{DynamicFieldConfig} ) ) {
        $Kernel::OM->Get('Kernel::System::Log')->Log(
            Priority => 'error',
            Message  => "The field configuration is invalid",
        );
        return;
    }

    # check DynamicFieldConfig (internally)
    for my $Needed (qw(Label)) {
        if ( !$Param{DynamicFieldConfig}->{$Needed} ) {
            $Kernel::OM->Get('Kernel::System::Log')->Log(
                Priority => 'error',
                Message  => "Need $Needed in DynamicFieldConfig!"
            );
            return;
        }
    }

    my $Name      = $Param{FieldName};
    my $LabelText = $Param{DynamicFieldConfig}->{Label};

    my $LabelID    = 'Label' . $Param{FieldName};
    my $HTMLString = '';

    if ( !$Param{CustomerInterface} ) {
        if ( $Param{Mandatory} ) {

            # opening tag
            $HTMLString = <<"EOF";
<label id="$LabelID" for="$Name" class="Mandatory">
    <span class="Marker">*</span>
EOF
        }
        else {

            # opening tag
            $HTMLString = <<"EOF";
<label id="$LabelID" for="$Name">
EOF
        }

        # text
        $HTMLString .= $Param{LayoutObject}->Ascii2Html(
            Text => $Param{LayoutObject}->{LanguageObject}->Translate("$LabelText")
        );
        if ( $Param{AdditionalText} ) {
            $HTMLString .= " (";
            $HTMLString .= $Param{LayoutObject}->Ascii2Html(
                Text => $Param{LayoutObject}->{LanguageObject}->Translate("$Param{AdditionalText}")
            );
            $HTMLString .= ")";
        }
        $HTMLString .= ":\n";

        # closing tag
        $HTMLString .= <<"EOF";
</label>
EOF
    }

    # CustomerTicketMessage and Zoom
    else {

        # opening tag
        $HTMLString = "<label id='$LabelID' for='$Name'" .
            ( $Param{Mandatory} ? " class='Mandatory'>\n" : ">\n" );

        # text
        $HTMLString .= $Param{LayoutObject}->Ascii2Html(
            Text => $Param{LayoutObject}->{LanguageObject}->Translate("$LabelText")
        );
        if ( $Param{AdditionalText} ) {
            $HTMLString .= " (";
            $HTMLString .= $Param{LayoutObject}->Ascii2Html(
                Text => $Param{LayoutObject}->{LanguageObject}->Translate("$Param{AdditionalText}")
            );
            $HTMLString .= ")";
        }

        if ( $Param{Mandatory} ) {
            $HTMLString .= " <span class='Marker'>*</span>";
        }

        # closing tag
        $HTMLString .= "\n</label>\n";

    }

    return $HTMLString;
}

=head2 ValueSearch()

Searches/fetches dynamic field value.

    my $Value = $BackendObject->ValueSearch(
        DynamicFieldConfig => $DynamicFieldConfig,      # complete config of the DynamicField
        Search             => 'test',
    );

Returns:

    [
        {
            ID            => 437,
            FieldID       => 23,
            ObjectID      => 133,
            ValueText     => 'some text',
            ValueDateTime => '1977-12-12 12:00:00',
            ValueInt      => 123,
        },
    ];

=cut

sub ValueSearch {
    my ( $Self, %Param ) = @_;

    # check mandatory parameters
    if ( !IsHashRefWithData( $Param{DynamicFieldConfig} ) ) {
        $Kernel::OM->Get('Kernel::System::Log')->Log(
            Priority => 'error',
            Message  => "Need DynamicFieldConfig!"
        );

        return;
    }

    my $SearchTerm = $Param{Search};
    my $Operator   = 'Equals';
    if ( $Self->HasBehavior( Behavior => 'IsLikeOperatorCapable' ) ) {
        $SearchTerm = '%' . $Param{Search} . '%';
        $Operator   = 'Like';
    }

    my $SearchSQL = $Self->SearchSQLGet(
        DynamicFieldConfig => $Param{DynamicFieldConfig},
        TableAlias         => 'dynamic_field_value',
        SearchTerm         => $SearchTerm,
        Operator           => $Operator,
    );

    if ( !defined $SearchSQL || !length $SearchSQL ) {
        $Kernel::OM->Get('Kernel::System::Log')->Log(
            Priority => 'error',
            Message  => "Error generating search SQL!"
        );
        return;
    }

    return $Kernel::OM->Get('Kernel::System::DynamicFieldValue')->ValueSearch(
        FieldID   => $Param{DynamicFieldConfig}->{ID},
        Search    => $Param{Search},
        SearchSQL => $SearchSQL,
    );
}

=head2 ValueStructureFromDB()

Generates the ValueGet return structure.

    my $Value = $BaseObject->ValueStructureFromDB(
        ValueDB    => $DynamicFieldValueObject->ValueGet(),
        ValueKey   => 'ValueText',
        Set        => 0|1,     # optional, default: 0
        MultiValue => 0|1,     # optional, default: 0
        BaseArray  => 0|1,     # optional, default: 0 - return array instead of scalar on dynamic field level
    );

=cut

sub ValueStructureFromDB {
    my ( $Self, %Param ) = @_;

    return unless $Param{ValueDB};
    return unless IsArrayRefWithData( $Param{ValueDB} );
    return unless IsHashRefWithData( $Param{ValueDB}->[0] );

    if ( $Param{Set} ) {
        if ( $Param{MultiValue} ) {
            my @ReturnValue;
            for my $Value ( $Param{ValueDB}->@* ) {
                $ReturnValue[ $Value->{IndexSet} // 0 ][ $Value->{IndexValue} // 0 ] = $Value->{ $Param{ValueKey} };
            }

            return \@ReturnValue;
        }

        if ( $Param{BaseArray} ) {
            my @ReturnValue;
            for my $Value ( $Param{ValueDB}->@* ) {
                $ReturnValue[ $Value->{IndexSet} // 0 ] = [ $Value->{ $Param{ValueKey} } ];
            }

            return \@ReturnValue;
        }

        my @ReturnValue;
        for my $Value ( $Param{ValueDB}->@* ) {
            $ReturnValue[ $Value->{IndexSet} // 0 ] = $Value->{ $Param{ValueKey} };
        }

        return \@ReturnValue;
    }

    if ( $Param{MultiValue} ) {
        my @ReturnValue;
        for my $Value ( $Param{ValueDB}->@* ) {
            $ReturnValue[ $Value->{IndexValue} // 0 ] = $Value->{ $Param{ValueKey} };
        }

        return \@ReturnValue;
    }

    return [ $Param{ValueDB}[0]{ $Param{ValueKey} } ] if $Param{BaseArray};

    return $Param{ValueDB}[0]{ $Param{ValueKey} };
}

=head2 ValueStructureToDB()

Sets IndexValue and IndexSet for complex structures, if necessary.

    my $DBValue = $BaseObject->ValueStructureToDB(
        Value      => $DynamicFieldValueObject->ValueGet(),
        ValueKey   => 'ValueText',
        Set        => 0|1,     # optional, default: 0
        MultiValue => 0|1,     # optional, default: 0
    );

=cut

sub ValueStructureToDB {
    my ( $Self, %Param ) = @_;

    return [ { $Param{ValueKey} => undef } ] unless defined $Param{Value};

    if ( $Param{Set} ) {
        my @ReturnValue;
        if ( $Param{MultiValue} ) {

            # for a multi value field in a set, the structure is $Value[ $SetIndex ][ $MultiValueIndex ]
            for my $i ( 0 .. $#{ $Param{Value} } ) {

                # a plain string as set entry is taken as a single value
                my $EntryValue = ref $Param{Value}[$i] ? $Param{Value}[$i] : [ $Param{Value}[$i] ];

                VALUE:
                for my $j ( 0 .. $#{$EntryValue} ) {
                    next VALUE unless defined $EntryValue->[$j];
                    next VALUE if $EntryValue->[$j] eq '';

                    push @ReturnValue, {
                        $Param{ValueKey} => $EntryValue->[$j],
                        IndexSet         => $i,
                        IndexValue       => $j,
                    };
                }
            }
        }
        else {
            # for a single value field in a set, the structure is $Value[ $SetIndex ]
            VALUE:
            for my $i ( 0 .. $#{ $Param{Value} } ) {
                next VALUE if !defined $Param{Value}[$i] || $Param{Value}[$i] eq '';

                push @ReturnValue, {
                    $Param{ValueKey} => $Param{Value}[$i],
                    IndexSet         => $i,
                };
            }
        }

        return \@ReturnValue;
    }

    if ( $Param{MultiValue} ) {

        # for a multi value field without set, the structure is $Value[ $MultiValueIndex ]
        # a plain string, e.g. from a PostMaster filter, is taken as a single value
        if ( !ref $Param{Value} ) {
            $Param{Value} = [ $Param{Value} ];
        }

        my @ReturnValue;
        VALUE:
        for my $j ( 0 .. $#{ $Param{Value} } ) {
            next VALUE if !defined $Param{Value}[$j] || $Param{Value}[$j] eq '';

            push @ReturnValue, {
                $Param{ValueKey} => $Param{Value}[$j],
                IndexValue       => $j,
            };
        }

        return \@ReturnValue;
    }

    return [
        { $Param{ValueKey} => $Param{Value} },
    ];
}

1;
