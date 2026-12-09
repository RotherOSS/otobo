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

package Kernel::System::DynamicField::Driver::Lens;

## nofilter(TidyAll::Plugin::OTOBO::Perl::ParamObject)

use v5.24;
use strict;
use warnings;
use namespace::autoclean;
use utf8;

use parent qw(Kernel::System::DynamicField::Driver::Base);

# core modules
use List::Util qw(any);

# CPAN modules

# OTOBO modules
use Kernel::System::VariableCheck qw(:all);

our @ObjectDependencies = (
    'Kernel::Output::HTML::Layout',
    'Kernel::System::DynamicField',
    'Kernel::System::DynamicField::Backend',
    'Kernel::System::DynamicFieldValue',
    'Kernel::System::Log',
    'Kernel::System::Web::FormCache',
    'Kernel::System::Web::Request',
);

=head1 NAME

Kernel::System::DynamicField::Driver::Lens - driver for the Lens dynamic field

=head1 DESCRIPTION

Access to an attribute of a referenced object.

=head1 PUBLIC INTERFACE

This dynamic field driver module implements the public interface of L<Kernel::System::DynamicField::Backend>.
Please look there for a detailed reference of the functions.

=head2 new()

it is usually not necessary to explicitly create instances of dynamic field drivers.
Instances of the drivers are created in the constructor of the
dynamic field backend object C<Kernel::System::DynamicField::Backend>.

=cut

sub new {
    my ($Type) = @_;

    # allocate new hash for object
    my $Self = bless {}, $Type;

    # Used for declaring CSS classes
    $Self->{FieldCSSClass} = 'DynamicFieldLens';

    # set field behaviors
    #   NOTE behaviors IsACLReducible, IsCustomerInterfaceCapable, IsReferenceField, IsSetField, and IsNotificationEventCondition
    #   get overridden with the attribute fields behaviors in the sub HasBehavior()
    $Self->{Behaviors} = {
        'IsACLReducible'               => 0,
        'IsNotificationEventCondition' => 1,
        'IsSortable'                   => 1,
        'IsFiltrable'                  => 0,
        'IsStatsCondition'             => 1,
        'IsCustomerInterfaceCapable'   => 0,
        'IsHiddenInTicketInformation'  => 0,
        'SetsDynamicContent'           => 1,
        'IsReferenceField'             => 0,
        'IsSetField'                   => 0,
        'IsSetCapable'                 => 1,
    };

    return $Self;
}

sub ValueGet {
    my ( $Self, %Param ) = @_;

    my $LensDFConfig = $Param{DynamicFieldConfig};

    # in set case, an arrayref of object ids is returned
    my $ReferencedObjectID = $Param{ReferencedObjectID} || $Self->_GetReferencedObjectID(
        ObjectID               => $Param{ObjectID},
        LensDynamicFieldConfig => $LensDFConfig,
        Set                    => $Param{Set},
    );

    return unless $ReferencedObjectID;

    my $AttributeDFConfig = $Self->_GetAttributeDFConfig(
        LensDynamicFieldConfig => $LensDFConfig,
    );

    # Get the dynamic field config for the referenced object
    my $ReferenceDFConfig = $Self->_GetReferenceDFConfig(
        LensDynamicFieldConfig => $LensDFConfig,
    );

    my $ObjectIDOrName = $ReferenceDFConfig->{FieldType} =~ /^Customer/ ? 'ObjectName' : 'ObjectID';

    # in set case, values need to be collected one by one
    if ( $Param{Set} ) {
        my @Values;
        for my $RefID ( $ReferencedObjectID->@* ) {
            if ( !$RefID ) {
                push @Values, undef;
            }
            else {
                push @Values, $Kernel::OM->Get('Kernel::System::DynamicField::Backend')->ValueGet(
                    DynamicFieldConfig => $AttributeDFConfig,
                    $ObjectIDOrName    => $RefID,
                );
            }
        }
        return \@Values;
    }

    return $Kernel::OM->Get('Kernel::System::DynamicField::Backend')->ValueGet(
        DynamicFieldConfig => $AttributeDFConfig,
        $ObjectIDOrName    => $ReferencedObjectID,
        ForLens            => $Param{ForLens},
    );
}

sub ValueSet {
    my ( $Self, %Param ) = @_;

    # if not explicitly deactivated we assume being on an edit mask
    my $EditFieldValue = $Param{EditFieldValue} // 1;
    my $LensDFConfig   = $Param{DynamicFieldConfig};

    my $AttributeDFConfig = $Self->_GetAttributeDFConfig(
        LensDynamicFieldConfig => $LensDFConfig,
    );

    # Get the dynamic field config for the referenced object
    my $ReferenceDFConfig = $Self->_GetReferenceDFConfig(
        LensDynamicFieldConfig => $LensDFConfig,
    );

    my $ObjectIDOrName = $ReferenceDFConfig->{FieldType} =~ /^Customer/ ? 'ObjectName' : 'ObjectID';

    # in set case, we iterate over the values and set them one by one
    if ( $Param{Set} ) {
        INDEX:
        for my $SetIndex ( 0 .. $#{ $Param{Value} } ) {

            $LensDFConfig->{SetIndex} = $SetIndex;

            # with param SetIndex, a single object id is returned
            # as we are already saving we trust, that the reference edit field has been validated
            my $ReferencedObjectID = $Self->_GetReferencedObjectID(
                ObjectID               => $Param{ObjectID},
                LensDynamicFieldConfig => $LensDFConfig,
                EditFieldValue         => $EditFieldValue,
            );

            # clean up object id in case that ObjectName is passed to not collide
            if ( $ObjectIDOrName eq 'ObjectName' ) {
                delete $Param{ObjectID};
            }

            next INDEX unless $ReferencedObjectID;

            $Kernel::OM->Get('Kernel::System::DynamicField::Backend')->ValueSet(
                %Param,
                Value              => $Param{Value}[$SetIndex],
                ConfigItemHandled  => 0,
                EditFieldValue     => 0,
                Set                => 0,
                DynamicFieldConfig => {
                    $AttributeDFConfig->%*,
                    Name => $Param{DynamicFieldConfig}{Name},
                },
                $ObjectIDOrName => $ReferencedObjectID,
            );
        }
        return 1;
    }

    # as we are already saving we trust, that the reference edit field has been validated
    my $ReferencedObjectID = $Self->_GetReferencedObjectID(
        ObjectID               => $Param{ObjectID},
        LensDynamicFieldConfig => $LensDFConfig,
        EditFieldValue         => $EditFieldValue,
    );

    return unless $ReferencedObjectID;

    # clean up object id in case that ObjectName is passed to not collide
    if ( $ObjectIDOrName eq 'ObjectName' ) {
        delete $Param{ObjectID};
    }

    return $Kernel::OM->Get('Kernel::System::DynamicField::Backend')->ValueSet(
        %Param,
        ConfigItemHandled  => 0,
        EditFieldValue     => 0,
        DynamicFieldConfig => {
            $AttributeDFConfig->%*,
            Name => $Param{DynamicFieldConfig}{Name},
        },
        $ObjectIDOrName => $ReferencedObjectID,
    );
}

sub ValueValidate {
    my ( $Self, %Param ) = @_;

    my $AttributeDFConfig = $Self->_GetAttributeDFConfig(
        LensDynamicFieldConfig => $Param{DynamicFieldConfig},
    );

    return $Kernel::OM->Get('Kernel::System::DynamicField::Backend')->ValueValidate(
        %Param,
        DynamicFieldConfig => $AttributeDFConfig,
    );
}

sub SearchSQLGet {
    my ( $Self, %Param ) = @_;

    my $LensDFConfig = $Param{DynamicFieldConfig};

    my $AttributeDFConfig = $Self->_GetAttributeDFConfig(
        LensDynamicFieldConfig => $LensDFConfig,
    );

    return $Kernel::OM->Get('Kernel::System::DynamicField::Backend')->SearchSQLGet(
        %Param,
        DynamicFieldConfig => $AttributeDFConfig,
    );
}

sub SearchSQLOrderFieldGet {
    my ( $Self, %Param ) = @_;

    # TODO
    return '';
}

sub EditFieldRender {
    my ( $Self, %Param ) = @_;

    my $LensDFConfig = $Param{DynamicFieldConfig};

    my $AttributeDFConfig = $Self->_GetAttributeDFConfig(
        LensDynamicFieldConfig => $LensDFConfig,
    );

    # The edit field should be rendered like the attribute of the referenced object,
    # But name and Label should be that of the Lens dynamic field.
    $AttributeDFConfig->{Name}  = $LensDFConfig->{Name};
    $AttributeDFConfig->{Label} = $LensDFConfig->{Label};
    my $AttributeFieldHTML = $Kernel::OM->Get('Kernel::System::DynamicField::Backend')->EditFieldRender(
        %Param,
        DynamicFieldConfig => {
            $AttributeDFConfig->%*,
            ProcessSuffix => $Param{DynamicFieldConfig}{ProcessSuffix},
        },
    );

    return $AttributeFieldHTML;
}

sub EditFieldValueGet {
    my ( $Self, %Param ) = @_;

    my $LensDFConfig = $Param{DynamicFieldConfig};

    my $AttributeDFConfig = $Self->_GetAttributeDFConfig(
        LensDynamicFieldConfig => $LensDFConfig,
    );

    # The name used in the GUI is the name of the Lens
    $AttributeDFConfig->{Name} = $LensDFConfig->{Name};

    return $Kernel::OM->Get('Kernel::System::DynamicField::Backend')->EditFieldValueGet(
        %Param,
        DynamicFieldConfig => $AttributeDFConfig,
    );
}

sub EditFieldValueValidate {
    my ( $Self, %Param ) = @_;

    # fetch attribute df config
    my $AttributeDFConfig = $Self->_GetAttributeDFConfig(
        LensDynamicFieldConfig => $Param{DynamicFieldConfig},
    );

    # call attribute df config validation
    return $Kernel::OM->Get('Kernel::System::DynamicField::Backend')->EditFieldValueValidate(
        %Param,
        DynamicFieldConfig => {
            $AttributeDFConfig->%*,
            Name => $Param{DynamicFieldConfig}{Name},
        },
    );
}

sub DisplayValueRender {
    my ( $Self, %Param ) = @_;

    my $LensDFConfig = $Param{DynamicFieldConfig};

    my $AttributeDFConfig = $Self->_GetAttributeDFConfig(
        LensDynamicFieldConfig => $LensDFConfig,
    );

    return '' unless $AttributeDFConfig;

    return $Kernel::OM->Get('Kernel::System::DynamicField::Backend')->DisplayValueRender(
        %Param,    # e.g. Value and HTMLOutput
        DynamicFieldConfig => $AttributeDFConfig,
    );
}

sub SearchFieldRender {
    my ( $Self, %Param ) = @_;

    my $LensDFConfig = $Param{DynamicFieldConfig};

    my $AttributeDFConfig = $Self->_GetAttributeDFConfig(
        LensDynamicFieldConfig => $LensDFConfig,
    );

    return $Kernel::OM->Get('Kernel::System::DynamicField::Backend')->SearchFieldRender(
        %Param,
        DynamicFieldConfig => {
            $AttributeDFConfig->%*,
            Name  => $LensDFConfig->{Name},
            Label => $LensDFConfig->{Label},
        }
    );
}

sub SearchFieldValueGet {
    my ( $Self, %Param ) = @_;

    my $LensDFConfig = $Param{DynamicFieldConfig};

    my $AttributeDFConfig = $Self->_GetAttributeDFConfig(
        LensDynamicFieldConfig => $LensDFConfig,
    );

    my $Result = $Kernel::OM->Get('Kernel::System::DynamicField::Backend')->SearchFieldValueGet(
        %Param,
        DynamicFieldConfig => {
            $AttributeDFConfig->%*,
            Name  => $LensDFConfig->{Name},
            Label => $LensDFConfig->{Label},
        }
    );
    return $Result;
}

sub SearchFieldParameterBuild {
    my ( $Self, %Param ) = @_;

    my $LensDFConfig = $Param{DynamicFieldConfig};

    my $AttributeDFConfig = $Self->_GetAttributeDFConfig(
        LensDynamicFieldConfig => $LensDFConfig,
    );

    my $Result = $Kernel::OM->Get('Kernel::System::DynamicField::Backend')->SearchFieldParameterBuild(
        %Param,
        DynamicFieldConfig => {
            $AttributeDFConfig->%*,
            Name  => $LensDFConfig->{Name},
            Label => $LensDFConfig->{Label},
        }
    );
    return $Result;
}

sub SearchFieldPreferences {

    my ( $Self, %Param ) = @_;

    my $LensDFConfig = $Param{DynamicFieldConfig};

    my $AttributeDFConfig = $Self->_GetAttributeDFConfig(
        LensDynamicFieldConfig => $LensDFConfig,
    );

    my $Result = $Kernel::OM->Get('Kernel::System::DynamicField::Backend')->SearchFieldPreferences(
        %Param,
        DynamicFieldConfig => {
            $AttributeDFConfig->%*,
            Name  => $LensDFConfig->{Name},
            Label => $LensDFConfig->{Label},
        }
    );
    return $Result;
}

sub StatsFieldParameterBuild {
    my ( $Self, %Param ) = @_;

    return {
        Name    => $Param{DynamicFieldConfig}->{Label},
        Element => 'DynamicField_' . $Param{DynamicFieldConfig}->{Name},
    };
}

sub StatsSearchFieldParameterBuild {
    my ( $Self, %Param ) = @_;

    my $Value = $Param{Value};

    # set operator
    my $Operator = 'Equals';

    # search for a wild card in the value
    if ( $Value && $Value =~ m{\*} ) {

        # change operator
        $Operator = 'Like';
    }

    return {
        $Operator => $Value,
    };
}

sub ReadableValueRender {
    my ( $Self, %Param ) = @_;

    my $AttributeDFConfig = $Self->_GetAttributeDFConfig(
        LensDynamicFieldConfig => $Param{DynamicFieldConfig},
    );

    return $Kernel::OM->Get('Kernel::System::DynamicField::Backend')->ReadableValueRender(
        %Param,
        DynamicFieldConfig => $AttributeDFConfig,
    );
}

sub TemplateValueTypeGet {
    my ( $Self, %Param ) = @_;

    my $FieldName = 'DynamicField_' . $Param{DynamicFieldConfig}->{Name};

    # set the field types
    my $EditValueType   = 'SCALAR';
    my $SearchValueType = 'SCALAR';

    # return the correct structure
    if ( $Param{FieldType} eq 'Edit' ) {
        return {
            $FieldName => $EditValueType,
        };
    }
    elsif ( $Param{FieldType} eq 'Search' ) {
        return {
            'Search_' . $FieldName => $SearchValueType,
        };
    }
    else {
        return {
            $FieldName             => $EditValueType,
            'Search_' . $FieldName => $SearchValueType,
        };
    }
}

sub RandomValueSet {
    my ( $Self, %Param ) = @_;

    # do nothing but reporting success

    return {
        Success => 1,
        Value   => 1,
    };
}

sub ObjectMatch {
    my ( $Self, %Param ) = @_;

    my $FieldName = 'DynamicField_' . $Param{DynamicFieldConfig}->{Name};

    # return false if field is not defined
    return 0 unless defined $Param{ObjectAttributes}->{$FieldName};

    # return false if not match
    return 1 if $Param{ObjectAttributes}->{$FieldName} eq $Param{Value};
    return 0;
}

sub HistoricalValuesGet {
    my ( $Self, %Param ) = @_;

    # return the historical values from database
    return $Kernel::OM->Get('Kernel::System::DynamicFieldValue')->HistoricalValueGet(
        FieldID   => $Param{DynamicFieldConfig}->{ID},
        ValueType => 'Text',
    );
}

sub ValueLookup {
    my ( $Self, %Param ) = @_;

    my $AttributeDFConfig = $Self->_GetAttributeDFConfig(
        LensDynamicFieldConfig => $Param{DynamicFieldConfig},
    );

    return $Kernel::OM->Get('Kernel::System::DynamicField::Backend')->ValueLookup(
        %Param,
        DynamicFieldConfig => $AttributeDFConfig,
    );
}

sub ValueIsDifferent {
    my ( $Self, %Param ) = @_;

    my $AttributeDFConfig = $Self->_GetAttributeDFConfig(
        LensDynamicFieldConfig => $Param{DynamicFieldConfig},
    );

    return $Kernel::OM->Get('Kernel::System::DynamicField::Backend')->ValueIsDifferent(
        %Param,
        DynamicFieldConfig => $AttributeDFConfig,
    );
}

sub HasBehavior {
    my ( $Self, %Param ) = @_;

    # TODO: Think about additional behaviors we can just adopt from the attribute field
    # for certain behaviors instead use the attribute field behaviors
    if ( any { $Param{Behavior} eq $_ } qw/IsACLReducible IsCustomerInterfaceCapable IsSetField IsReferenceField IsNotificationEventCondition/ ) {
        my $AttributeDFConfig = $Self->_GetAttributeDFConfig(
            LensDynamicFieldConfig => $Param{DynamicFieldConfig},
        );

        return $Kernel::OM->Get('Kernel::System::DynamicField::Backend')->HasBehavior(
            %Param,
            DynamicFieldConfig => $AttributeDFConfig,
        );
    }

    # return success if the dynamic field has the expected behavior
    return $Self->SUPER::HasBehavior( Behavior => $Param{Behavior} );
}

sub PossibleValuesGet {
    my ( $Self, %Param ) = @_;

    my $AttributeDFConfig = $Self->_GetAttributeDFConfig(
        LensDynamicFieldConfig => $Param{DynamicFieldConfig},
    );

    return $Kernel::OM->Get('Kernel::System::DynamicField::Backend')->PossibleValuesGet(
        %Param,
        DynamicFieldConfig => $AttributeDFConfig,
    );
}

sub ObjectDescriptionGet {
    my ( $Self, %Param ) = @_;

    my $AttributeDFConfig = $Self->_GetAttributeDFConfig(
        LensDynamicFieldConfig => $Param{DynamicFieldConfig},
    );

    return $Kernel::OM->Get('Kernel::System::DynamicField::Backend')->ObjectDescriptionGet(
        %Param,
        DynamicFieldConfig => {
            $AttributeDFConfig->%*,
            Name => $Param{DynamicFieldConfig}{Name},
        },
    );
}

sub BuildSelectionDataGet {
    my ( $Self, %Param ) = @_;

    my $AttributeDFConfig = $Self->_GetAttributeDFConfig(
        LensDynamicFieldConfig => $Param{DynamicFieldConfig},
    );

    return $Kernel::OM->Get('Kernel::System::DynamicField::Backend')->BuildSelectionDataGet(
        %Param,
        DynamicFieldConfig => $AttributeDFConfig,
    );
}

sub SearchObjects {
    my ( $Self, %Param ) = @_;

    my $AttributeDFConfig = $Self->_GetAttributeDFConfig(
        LensDynamicFieldConfig => $Param{DynamicFieldConfig},
    );

    return $Kernel::OM->Get('Kernel::System::DynamicField::Backend')->SearchObjects(
        %Param,
        DynamicFieldConfig => {
            $AttributeDFConfig->%*,
            Name => $Param{DynamicFieldConfig}{Name},
        },
    );
}

sub GetFieldState {
    my ( $Self, %Param ) = @_;

    my $DynamicFieldConfig = $Param{DynamicFieldConfig};
    my $DFParam            = $Param{GetParam}{DynamicField};
    my $NeedsReset;

    # reset if the referenced object changes
    if ( $Param{ChangedElements}{ $DynamicFieldConfig->{Config}{ReferenceDFName} } ) {
        $NeedsReset = 1;
    }

    # or if we have the field reappear
    elsif ( !$Param{CachedVisibility} || !$Param{CachedVisibility}{ 'DynamicField_' . $DynamicFieldConfig->{Name} } ) {
        $NeedsReset = 1;
    }

    my $AttributeFieldValue;
    if ($NeedsReset) {

        my $ReferenceID = $DFParam->{ $DynamicFieldConfig->{Config}{ReferenceDFName} } ? $DFParam->{ $DynamicFieldConfig->{Config}{ReferenceDFName} }[0] : undef;

        # get the current value of the referenced attribute field if an object is referenced
        if ($ReferenceID) {

            my $ReferenceDFName = $DynamicFieldConfig->{Config}{ReferenceDFName} . ( $DynamicFieldConfig->{ProcessSuffix} // '' );

            if ( defined $Param{SetIndex} ) {
                $ReferenceDFName .= "_$Param{SetIndex}";
                $DynamicFieldConfig->{SetIndex} = $Param{SetIndex};
            }

            # if the value would change, we need to verify that the user is really allowed
            # to access the provided referenced object via this form
            # this is the case if either the referenced object was shown via a search (1)
            # or has been rendered (2)
            # or is currently stored for the edited ticket/ci/... (3)
            my $LastSearchResults = $Kernel::OM->Get('Kernel::System::Web::FormCache')->GetFormData(
                LayoutObject => $Kernel::OM->Get('Kernel::Output::HTML::Layout'),
                Key          => 'PossibleValues_' . $ReferenceDFName,
            );

            # in set case, we fetch the template values and either concatenate them to the search results
            #   or, if no search results are present, use the template values entirely
            if ( defined $Param{SetIndex} ) {
                my $TemplateName          = $DynamicFieldConfig->{Config}{ReferenceDFName} . '_Template';
                my $TemplateSearchResults = $Kernel::OM->Get('Kernel::System::Web::FormCache')->GetFormData(
                    LayoutObject => $Kernel::OM->Get('Kernel::Output::HTML::Layout'),
                    Key          => 'PossibleValues_' . $TemplateName,
                );

                if ( ref $LastSearchResults && ref $TemplateSearchResults ) {
                    push $LastSearchResults->@*, $TemplateSearchResults->@*;
                }
                elsif ( ref $TemplateSearchResults ) {
                    $LastSearchResults = $TemplateSearchResults;
                }
            }

            # if a search has already been performed for this form id
            my $Allowed = ( grep { $_ eq $ReferenceID } $LastSearchResults->@* ) ? 1 : 0;

            # abort if requested value is not allowed
            if ( !$Allowed ) {
                $Kernel::OM->Get('Kernel::System::Log')->Log(
                    Priority => 'notice',
                    Message  => "Value $ReferenceID for lens field $DynamicFieldConfig->{Name} is not allowed.",
                );
                return;
            }

            $AttributeFieldValue = $Self->ValueGet(
                DynamicFieldConfig => $DynamicFieldConfig,

                # TODO: Instead we could just send $DFParam->{ $DynamicFieldConfig->{Config}{ReferenceDFName} } as ObjectID
                # but we would need to interpret it later (from ConfigItemID to LastVersionID, e.g.)
                # TODO: Validate the Reference ObjectID here, or earlier, to prevent data leaks!
                ObjectID           => 1,              # will not be used;
                ReferencedObjectID => $ReferenceID,
            ) // '';
        }
        else {
            $AttributeFieldValue = '';
        }
    }

    my $AttributeDFConfig = $Self->_GetAttributeDFConfig(
        LensDynamicFieldConfig => $DynamicFieldConfig,
    );

    my %FieldStates = $Param{FieldRestrictionsObject}->GetFieldStates(
        %Param,
        NeedsReset       => $NeedsReset,                                      # to bypass checks in reference driver
        CachedVisibility => $NeedsReset ? undef : $Param{CachedVisibility},
        DynamicFields    => {
            $DynamicFieldConfig->{Name} => {
                $AttributeDFConfig->%*,
                ProcessSuffix => $DynamicFieldConfig->{ProcessSuffix},
                Name          => $DynamicFieldConfig->{Name},
            },
        },
        GetParam => {
            $Param{GetParam}->%*,
            DynamicField => {
                $Param{GetParam}{DynamicField}->%*,
                'DynamicField_' . $DynamicFieldConfig->{Name} => $AttributeFieldValue // $Param{GetParam}{DynamicField}{ 'DynamicField_' . $DynamicFieldConfig->{Name} },
            },
        },
    );
    if ( defined $FieldStates{NewValues}{ 'DynamicField_' . $DynamicFieldConfig->{Name} } ) {
        $FieldStates{NewValue} = $FieldStates{NewValues}{ 'DynamicField_' . $DynamicFieldConfig->{Name} };
    }
    elsif ( defined $AttributeFieldValue ) {
        $FieldStates{NewValue} = $AttributeFieldValue;
    }

    # prevent autovivification
    if ( exists $FieldStates{Fields}{ $DynamicFieldConfig->{Name} } && exists $FieldStates{Fields}{ $DynamicFieldConfig->{Name} }{PossibleValues} ) {
        $FieldStates{PossibleValues} = $FieldStates{Fields}{ $DynamicFieldConfig->{Name} }{PossibleValues};

        if ( exists $FieldStates{Fields}{ $DynamicFieldConfig->{Name} }{NotACLReducible} ) {
            $FieldStates{NotACLReducible} = $FieldStates{Fields}{ $DynamicFieldConfig->{Name} }{NotACLReducible};
        }
    }

    # necessary clean-up to avoid interference with GetFieldState mechanism in FieldRestrictions modules
    if ( !IsHashRefWithData( $FieldStates{Sets} ) ) {
        delete $FieldStates{Sets};
    }
    elsif ($NeedsReset) {

        # fill values with data with set value data
        if ( IsArrayRefWithData($AttributeFieldValue) ) {

            my $DynamicFieldBackendObject = $Kernel::OM->Get('Kernel::System::DynamicField::Backend');

            # get set inner dynamic fields from attribute field
            my $InnerDynamicFields = $Self->_GetIncludedDynamicFields(
                InputFieldDefinition => $AttributeDFConfig->{Config}{Include},
            );

            for my $Index ( 0 .. $#{$AttributeFieldValue} ) {

                my $ValueItem = $AttributeFieldValue->[$Index];
                my @DFNames   = keys $ValueItem->%*;

                for my $DFName (@DFNames) {

                    my $SuffixedDFName = $DFName . ( $DynamicFieldConfig->{ProcessSuffix} || '' ) . "_$Index";

                    # fill up dynamic field configs of set-inner fields
                    if ( !exists $FieldStates{Sets}{$DFName} ) {
                        $FieldStates{Sets}{$DFName}{DynamicFieldConfig} = $InnerDynamicFields->{$DFName};
                    }

                    # set FieldStates hash
                    my $IsACLReducible = $DynamicFieldBackendObject->HasBehavior(
                        DynamicFieldConfig => $InnerDynamicFields->{$DFName},
                        Behavior           => 'IsACLReducible',
                    );
                    if ( !$IsACLReducible ) {
                        $FieldStates{Sets}{$DFName}{FieldStates}{$SuffixedDFName} = {
                            NotACLReducible => 1,
                            PossibleValues  => undef,
                        };
                    }

                    # fill up values hash
                    if ( !exists $FieldStates{Sets}{$DFName}{Values}{$SuffixedDFName} ) {
                        $FieldStates{Sets}{$DFName}{Values}{$SuffixedDFName} = $ValueItem->{$DFName};
                    }
                }
            }
        }

        my $SetValueCount     = IsArrayRefWithData( $FieldStates{NewValue} ) ? scalar $FieldStates{NewValue}->@* : 1;
        my $CompleteFieldName = $DynamicFieldConfig->{Name} . ( $DynamicFieldConfig->{ProcessSuffix} || '' );

        # add count of Set values for adding the correct number of fields in the frontend
        $FieldStates{Sets}{ $DynamicFieldConfig->{Name} } = {
            DynamicFieldConfig => {
                $AttributeDFConfig->%*,
                Name => $DynamicFieldConfig->{Name},
            },
            FieldStates => {
                $CompleteFieldName => {
                    PossibleValues  => undef,
                    NotACLReducible => 1,
                },
            },
            Values => {
                $CompleteFieldName => $SetValueCount,
            },
        };
    }

    return %FieldStates;
}

=head2 ImportExportPrepareConfig()

This sub performs translation between Name and ID for attributes which are stored with ID in the field config. For export, the Name is needed because IDs of objects may differ between systems. During import, the Name needs to be translated back into the ID for the field to work properly.

    my @ObjectIDs = $BackendObject->ImportExportPrepareConfig(
        DynamicFieldConfig => $DynamicFieldConfig,  # required
        Direction          => 'Import',             # required; Import or Export
    );

=cut

sub ImportExportPrepareConfig {
    my ( $Self, %Param ) = @_;

    # check needed stuff
    for my $Needed (qw(DynamicFieldConfig Direction)) {
        if ( !$Param{$Needed} ) {
            $Kernel::OM->Get('Kernel::System::Log')->Log(
                Priority => 'error',
                Message  => "Need $Needed!"
            );

            return;
        }
    }

    my $DynamicFieldObject = $Kernel::OM->Get('Kernel::System::DynamicField');

    my %Return;
    if ( $Param{Direction} eq 'Import' ) {

        # needed transformation: Name -> ID
        my $AttributeDF = $DynamicFieldObject->DynamicFieldGet(
            Name => $Param{DynamicFieldConfig}{Config}{AttributeDF},
        );
        $Return{AttributeDF} = $AttributeDF->{ID};
        my $ReferenceDF = $DynamicFieldObject->DynamicFieldGet(
            Name => $Param{DynamicFieldConfig}{Config}{ReferenceDF},
        );
        $Return{ReferenceDF} = $ReferenceDF->{ID};
    }
    elsif ( $Param{Direction} eq 'Export' ) {

        # needed transformation: ID -> Name
        my $AttributeDF = $DynamicFieldObject->DynamicFieldGet(
            ID => $Param{DynamicFieldConfig}{Config}{AttributeDF},
        );
        $Return{AttributeDF} = $AttributeDF->{Name};
        my $ReferenceDF = $DynamicFieldObject->DynamicFieldGet(
            ID => $Param{DynamicFieldConfig}{Config}{ReferenceDF},
        );
        $Return{ReferenceDF} = $ReferenceDF->{Name};
    }

    return %Return;
}

sub FormCacheInitialize {
    my ( $Self, %Param ) = @_;

    for my $Needed (qw(DynamicFieldConfig FormID Object Value)) {
        if ( !$Param{$Needed} ) {
            $Kernel::OM->Get('Kernel::System::Log')->Log(
                Priority => 'error',
                Message  => "Need $Needed!",
            );

            return;
        }
    }
    if ( !$Param{UserID} && !$Param{CustomerUserID} ) {
        $Kernel::OM->Get('Kernel::System::Log')->Log(
            Priority => 'error',
            Message  => "Need UserID or CustomerUserID!",
        );

        return;
    }

    my $DynamicFieldBackendObject = $Kernel::OM->Get('Kernel::System::DynamicField::Backend');

    my $AttributeDFConfig = $Self->_GetAttributeDFConfig(
        LensDynamicFieldConfig => $Param{DynamicFieldConfig},
    );

    return $DynamicFieldBackendObject->FormCacheInitialize(
        %Param,
        DynamicFieldConfig => {
            $AttributeDFConfig->%*,
            Name => $Param{DynamicFieldConfig}{Name},
        },
    );
}

=head1 internal methods

Methods that are used only internally.

=head2 _GetReferenceDFConfig()

A dynamic field configuration that can be used as a delegate.

=cut

#TODO: in CI definitions store the definition id or df configs in the lens config and use this one instead of the current df configs
sub _GetReferenceDFConfig {
    my ( $Self, %Param ) = @_;

    $Self->{ReferenceDFCache}{ $Param{LensDynamicFieldConfig}{ID} } //= $Kernel::OM->Get('Kernel::System::DynamicField')->DynamicFieldGet(
        ID => $Param{LensDynamicFieldConfig}{Config}{ReferenceDF},
    );

    return $Self->{ReferenceDFCache}{ $Param{LensDynamicFieldConfig}{ID} };
}

=head2 _GetAttributeDFConfig()

A dynamic field configuration that can be used as a delegate.

=cut

sub _GetAttributeDFConfig {
    my ( $Self, %Param ) = @_;

    if ( !defined $Self->{AttributeDFCache}{ $Param{LensDynamicFieldConfig}{ID} } ) {
        my $DynamicFieldConfig = $Kernel::OM->Get('Kernel::System::DynamicField')->DynamicFieldGet(
            ID => $Param{LensDynamicFieldConfig}{Config}{AttributeDF},
        );
        $Self->{AttributeDFCache}{ $Param{LensDynamicFieldConfig}{ID} } = $DynamicFieldConfig ? { $DynamicFieldConfig->%* } : {};
    }

    return $Self->{AttributeDFCache}{ $Param{LensDynamicFieldConfig}{ID} };
}

=head2 _GetReferencedObjectID()

The config of the lens contains the ID of another dynamic field. That field is a Reference dynamic field that
references another object. The ID of the referenced object is the value of the Reference dynamic field.

=cut

sub _GetReferencedObjectID {
    my ( $Self, %Param ) = @_;

    # extract params
    my $LensDFConfig = $Param{LensDynamicFieldConfig};

    # Get the dynamic field config for the referenced object
    my $ReferenceDFConfig = $Self->_GetReferenceDFConfig(
        LensDynamicFieldConfig => $LensDFConfig,
    );

    if ( $Param{EditFieldValue} ) {

        # suffix name with process id and set index, if present
        my $ReferenceDFName = $ReferenceDFConfig->{Name};
        if ( $LensDFConfig->{ProcessSuffix} ) {
            $ReferenceDFName .= $LensDFConfig->{ProcessSuffix};
        }

        if ( defined $LensDFConfig->{SetIndex} ) {
            $ReferenceDFName .= "_$LensDFConfig->{SetIndex}";
        }

        my $ObjectID = $Kernel::OM->Get('Kernel::System::DynamicField::Backend')->EditFieldValueGet(
            DynamicFieldConfig => {
                $ReferenceDFConfig->%*,
                Name => $ReferenceDFName,
            },
            ParamObject    => $Kernel::OM->Get('Kernel::System::Web::Request'),
            TransformDates => 0,
            ForLens        => 1,
        );

        return if !$ObjectID;
        return $ObjectID->[0];
    }

    my $ObjectID = $Kernel::OM->Get('Kernel::System::DynamicField::Backend')->ValueGet(
        DynamicFieldConfig => $ReferenceDFConfig,
        ObjectID           => $Param{ObjectID},
        ForLens            => 1,
        Set                => $Param{Set},
    );

    return if !$ObjectID;

    # in set case, we need to map the returned array of arrays into an array of first values as multivalue lenses are not supported at the moment
    if ( $Param{Set} ) {
        my @ObjectIDs = map { $_->[0] } $ObjectID->@*;
        return \@ObjectIDs;
    }

    return $ObjectID->[0];
}

=head2 _GetIncludedDynamicFields($Include, $DynamicFieldObject)

Helper Function for getting the Dynamic Fields from an Include, i.e.
$DynamicFields = $GetIncludedDynamicFields->($Param{DynamicFieldConfig}{Config}{Include});
This subroutine takes three arguments:
$Include: a list of hash references containing information about the items to include
$DynamicFieldObject: an object used to retrieve dynamic field information
and returns either the DynamicFields or undef in case of an error.

=cut

sub _GetIncludedDynamicFields {
    my ( $Self, %Param ) = @_;

    my $DynamicFieldObject = $Kernel::OM->Get('Kernel::System::DynamicField');
    my %DynamicField;

    # This subroutine takes a DFEntry and the DynamicFieldObject as arguments
    # It retrieves the dynamic field definition for the given DFEntry
    # If the definition is not available, it retrieves it from the DynamicFieldObject
    # Returns the dynamic field definition
    my $GetDynamicField = sub {

        my ($DFEntry) = @_;

        my $DynamicField = $DFEntry->{Definition} // $DynamicFieldObject->DynamicFieldGet(
            Name => $DFEntry->{DF},
        );

        return $DynamicField;
    };

    ITEM:
    for my $IncludeItem ( @{ $Param{InputFieldDefinition} } ) {

        if ( $IncludeItem->{Grid} ) {

            for my $Row ( @{ $IncludeItem->{Grid}{Rows} } ) {

                DFENTRY:
                for my $DFEntry ( $Row->@* ) {

                    my $DynamicField = $GetDynamicField->($DFEntry);
                    if ( IsHashRefWithData($DynamicField) ) {
                        if ( $DFEntry->{Label} ) {
                            $DynamicField->{Label} = $DFEntry->{Label};
                        }
                        $DynamicField->{Mandatory}      = $DFEntry->{Mandatory};
                        $DynamicField->{Readonly}       = $DFEntry->{Readonly};
                        $DynamicField{ $DFEntry->{DF} } = $DynamicField;
                    }
                    else {
                        $Kernel::OM->Get('Kernel::System::Log')->Log(
                            Priority => 'error',
                            Message  => "DynamicFieldConfig missing for field: $DFEntry->{DF}, or is not a Ticket Dynamic Field!",
                        );

                        next DFENTRY;
                    }
                }
            }
        }
        elsif ( $IncludeItem->{DF} ) {

            my $DynamicField = $GetDynamicField->($IncludeItem);
            if ($DynamicField) {
                if ( $IncludeItem->{Label} ) {
                    $DynamicField->{Label} = $IncludeItem->{Label};
                }
                $DynamicField->{Mandatory}          = $IncludeItem->{Mandatory};
                $DynamicField->{Readonly}           = $IncludeItem->{Readonly};
                $DynamicField{ $IncludeItem->{DF} } = $DynamicField;
            }
            else {
                $Kernel::OM->Get('Kernel::System::Log')->Log(
                    Priority => 'error',
                    Message  => "DynamicFieldConfig missing for field: $IncludeItem->{DF}, or is not a Ticket Dynamic Field!",
                );
                next ITEM;
            }
        }
        else {
            next ITEM;
        }
    }

    return \%DynamicField;
}

1;
