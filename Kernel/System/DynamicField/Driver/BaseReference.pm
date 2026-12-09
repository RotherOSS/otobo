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

package Kernel::System::DynamicField::Driver::BaseReference;

## nofilter(TidyAll::Plugin::OTOBO::Perl::ParamObject)

use v5.24;
use strict;
use warnings;
use namespace::autoclean;
use utf8;

use parent qw(Kernel::System::DynamicField::Driver::BaseEntity);

# core modules
use List::Util qw(any none);

# CPAN modules

# OTOBO modules
use Kernel::Language              qw(Translatable);
use Kernel::System::VariableCheck qw(DataIsDifferent IsArrayRefWithData IsHashRefWithData IsStringWithData);

our @ObjectDependencies = (
    'Kernel::Config',
    'Kernel::Language',
    'Kernel::Output::HTML::Layout',
    'Kernel::System::DB',
    'Kernel::System::DynamicFieldValue',
    'Kernel::System::DynamicField::Backend',
    'Kernel::System::Log',
    'Kernel::System::LinkObject',
    'Kernel::System::Web::FormCache',
    'Kernel::System::Web::Request',
);

=head1 NAME

Kernel::System::DynamicField::Driver::BaseReference - driver for the Reference dynamic field

=head1 DESCRIPTION

Store a reference to an object in an dynamic field. Object type specific features are provided in plugins.

=head1 PUBLIC INTERFACE

This dynamic field driver module implements the public interface of L<Kernel::System::DynamicField::Backend>.
Please look there for a detailed reference of the functions.

=cut

sub ValueSet {
    my ( $Self, %Param ) = @_;

    # perform search if necessary
    if (
        delete $Param{ExternalSource}
        &&
        $Param{DynamicFieldConfig}{Config}{ImportSearchAttribute} &&
        $Self->can('SearchObjects')
        )
    {
        if ( $Param{Set} ) {
            my @Values;
            for my $ValueItem ( $Param{Value}->@* ) {
                my $TransformedValue = $Self->_TransformExternalSource(
                    DynamicFieldConfig => $Param{DynamicFieldConfig},
                    ValueArray         => $ValueItem,
                    UserID             => $Param{UserID},
                );
                push @Values, $TransformedValue;
            }
            $Param{Value} = \@Values;
        }
        else {
            $Param{Value} = $Self->_TransformExternalSource(
                DynamicFieldConfig => $Param{DynamicFieldConfig},
                ValueArray         => $Param{Value},
                UserID             => $Param{UserID},
            );
        }
    }

    my $Result = $Self->SUPER::ValueSet(%Param);

    if ($Result) {

        # optional classic LinkObject links
        my $DynamicFieldConfig = $Param{DynamicFieldConfig};

        my $ValueType = ref( $Param{Value} );
        my @Values    = $ValueType && $ValueType eq 'ARRAY'
            ? $Param{Value}->@*
            : $Param{Value} ? ( $Param{Value} ) : ();

        if ( $Param{Set} ) {

            # in sets we expect either array references or undef for the single set indices
            # from [ [Val11, Val12], undef, [Val31] ]
            # via  ( [Val11, Val12], undef, [Val31] )
            # to   ( Val11, Val12, Val31 )
            @Values = map { $_ ? $_->@* : () } @Values;
        }

        for my $Value (@Values) {
            $Self->_CreateAutoLinkObjectLink(
                UserID       => $Param{UserID},
                ObjectID     => $Param{ObjectID},
                DynamicField => $DynamicFieldConfig,
                Value        => $Value,
            );
        }
    }

    return $Result;
}

sub ValueValidate {
    my ( $Self, %Param ) = @_;

    # check values
    my @Values;
    if ( ref $Param{Value} eq 'ARRAY' ) {
        @Values = @{ $Param{Value} };
    }
    else {
        @Values = ( $Param{Value} );
    }

    # get dynamic field value object
    my $DynamicFieldValueObject = $Kernel::OM->Get('Kernel::System::DynamicFieldValue');

    # TODO adapt for filter list?
    my $CheckRegex = 1;
    if (
        !IsArrayRefWithData( $Param{DynamicFieldConfig}->{Config}->{RegExList} )
        || ( defined $Param{NoValidateRegex} && $Param{NoValidateRegex} )
        )
    {
        $CheckRegex = 0;
    }

    my $Success;
    for my $Value (@Values) {
        $Success = $DynamicFieldValueObject->ValueValidate(
            Value => {
                $Self->{ValueKey} => $Value,
            },
            UserID => $Param{UserID},
        );

        return if !$Success;

        if ( $CheckRegex && IsStringWithData($Value) ) {

            # check regular expressions
            my @RegExList = @{ $Param{DynamicFieldConfig}->{Config}->{RegExList} };

            REGEXENTRY:
            for my $RegEx (@RegExList) {

                if ( $Value !~ $RegEx->{Value} ) {
                    $Kernel::OM->Get('Kernel::System::Log')->Log(
                        Priority => 'error',
                        Message  => "The value '$Value' is not matching /"
                            . $RegEx->{Value} . "/ ("
                            . $RegEx->{ErrorMessage} . ")!",
                    );
                    return;
                }
            }
        }
    }

    return $Success;
}

sub SearchSQLGet {
    my ( $Self, %Param ) = @_;

    if ( $Param{Operator} eq 'Like' ) {
        return $Kernel::OM->Get('Kernel::System::DB')->QueryCondition(
            Key   => "$Param{TableAlias}.$Self->{TableAttribute}",
            Value => $Param{SearchTerm},
        );
    }

    my %Operators = (
        Equals            => '=',
        GreaterThan       => '>',
        GreaterThanEquals => '>=',
        SmallerThan       => '<',
        SmallerThanEquals => '<=',
    );

    if ( $Param{Operator} eq 'Empty' ) {
        if ( $Param{SearchTerm} ) {
            return " $Param{TableAlias}.$Self->{TableAttribute} IS NULL ";
        }
        else {
            my $DatabaseType = $Kernel::OM->Get('Kernel::System::DB')->{'DB::Type'};
            if ( $DatabaseType eq 'oracle' ) {
                return " $Param{TableAlias}.$Self->{TableAttribute} IS NOT NULL ";
            }
            else {
                return " $Param{TableAlias}.$Self->{TableAttribute} <> '' ";
            }
        }
    }
    elsif ( !$Operators{ $Param{Operator} } ) {
        $Kernel::OM->Get('Kernel::System::Log')->Log(
            'Priority' => 'error',
            'Message'  => "Unsupported Operator $Param{Operator}",
        );
        return;
    }

    my $DBObject = $Kernel::OM->Get('Kernel::System::DB');

    # TODO: this should be changed to bind variables
    my $SQL;
    if ( $Self->{TableAttribute} eq 'value_int' ) {
        $SQL = " $Param{TableAlias}.$Self->{TableAttribute} $Operators{ $Param{Operator} } $Param{SearchTerm}";
    }
    elsif ( $Self->{TableAttribute} eq 'value_text' ) {
        my $Lower = '';
        if ( $DBObject->GetDatabaseFunction('CaseSensitive') ) {
            $Lower = 'LOWER';
        }

        $SQL = " $Lower($Param{TableAlias}.$Self->{TableAttribute}) $Operators{ $Param{Operator} } ";
        $SQL .= "$Lower('" . $DBObject->Quote( $Param{SearchTerm} ) . "') ";
    }
    else {
        $SQL = " $Param{TableAlias}.$Self->{TableAttribute} $Operators{ $Param{Operator} } '";
        $SQL .= $DBObject->Quote( $Param{SearchTerm} ) . "' ";
    }

    return $SQL;
}

sub SearchSQLOrderFieldGet {
    my ( $Self, %Param ) = @_;

    return "$Param{TableAlias}.$Self->{TableAttribute}";
}

sub EditFieldRender {
    my ( $Self, %Param ) = @_;

    # take config from field config
    my $DFDetails         = $Param{DynamicFieldConfig}{Config};
    my $FieldName         = 'DynamicField_' . $Param{DynamicFieldConfig}{Name};
    my $FieldLabel        = $Param{DynamicFieldConfig}->{Label};
    my $FieldLabelEscaped = $Param{LayoutObject}->Ascii2Html(
        Text => $Param{LayoutObject}{LanguageObject}->Translate($FieldLabel),
    );

    my $Value = '';

    # set the field value or default
    if ( $Param{UseDefaultValue} ) {
        $Value = $DFDetails->{DefaultValue} // '';
    }
    $Value = $Param{Value} // $Value;

    # check if there is a Template and retrieve the dynamic field value from there
    if ( IsHashRefWithData( $Param{Template} ) && defined $Param{Template}{$FieldName} ) {
        $Value = $Param{Template}{$FieldName};
    }

    if ( !ref $Value ) {
        $Value = [$Value];
    }
    elsif ( !$Value->@* ) {
        $Value = [undef];
    }

    # check and set class if necessary
    my $FieldClass = "$Self->{FieldCSSClass} DynamicFieldText Modernize";    # for field specific JS
    if ( defined $Param{Class} && $Param{Class} ne '' ) {
        $FieldClass .= ' ' . $Param{Class};
    }

    # set classes according to mandatory and acl hidden params
    if ( $Param{ACLHidden} && $Param{Mandatory} ) {
        $FieldClass .= ' Validate_Required_IfVisible';
    }
    elsif ( $Param{Mandatory} ) {
        $FieldClass .= ' Validate_Required';
    }

    # set error css class
    if ( $Param{ServerError} ) {
        $FieldClass .= ' ServerError';
    }

    my %FieldTemplateData = (
        FieldClass      => $FieldClass,
        FieldLabel      => $FieldLabelEscaped,
        FormUpdateClass => $Param{AJAXUpdate} ? 'FormUpdate' : '',
        FieldName       => $FieldName,
        Readonly        => $Param{DynamicFieldConfig}->{Readonly},
    );

    my $FieldTemplateFile = $Param{CustomerInterface}
        ?
        'DynamicField/Customer/'
        :
        'DynamicField/Agent/';

    my $PossibleValues;
    my @SelectionHTML;
    if ( $DFDetails->{EditFieldMode} eq 'AutoComplete' ) {
        $FieldTemplateFile .= 'Reference';

        # Get default agent autocomplete config.
        my $AutoCompleteConfig = $Kernel::OM->Get('Kernel::Config')->Get( 'AutoComplete::' . ( $Param{CustomerInterface} ? 'Customer' : 'Agent' ) )->{'Default'};

        $Param{LayoutObject}->AddJSData(
            Key   => 'AutoCompleteActive',
            Value => $AutoCompleteConfig->{AutoCompleteActive},
        );
    }
    else {
        $FieldTemplateFile .= 'BaseSelect';

        $PossibleValues = $Self->PossibleValuesGet(%Param);

        if ( $DFDetails->{MultiValue} ) {
            for my $ValueIndex ( 0 .. $#{$Value} ) {
                my $DataValues = $Self->BuildSelectionDataGet(
                    DynamicFieldConfig => $Param{DynamicFieldConfig},
                    PossibleValues     => $PossibleValues,
                    Value              => $Value->[$ValueIndex],
                );
                my $FieldID = $FieldName . '_' . $ValueIndex;
                push @SelectionHTML, $Param{LayoutObject}->BuildSelection(
                    Data       => $DataValues,
                    Sort       => 'AlphanumericValue',
                    Disabled   => $Param{Readonly},
                    Name       => $FieldName,
                    ID         => $FieldID,
                    SelectedID => $Value->[$ValueIndex],
                    Class      => $FieldClass . ( $Param{AJAXUpdate} ? ' FormUpdate' : '' ),
                    HTMLQuote  => 1,
                );
            }
        }
        else {
            my @SelectedIDs = grep {$_} $Value->@*;
            my $DataValues  = $Self->BuildSelectionDataGet(
                DynamicFieldConfig => $Param{DynamicFieldConfig},
                PossibleValues     => $PossibleValues,
                Value              => \@SelectedIDs,
            );
            push @SelectionHTML, $Param{LayoutObject}->BuildSelection(
                Data       => $DataValues,
                Sort       => 'AlphanumericValue',
                Disabled   => $Param{Readonly},
                Name       => $FieldName,
                SelectedID => \@SelectedIDs,
                Class      => $FieldClass . ( $Param{AJAXUpdate} ? ' FormUpdate' : '' ),
                HTMLQuote  => 1,
                Multiple   => $DFDetails->{Multiselect},
            );
        }
    }

    my %Error = (
        ServerError => $Param{ServerError},
        Mandatory   => $Param{Mandatory},
    );
    my @ResultHTML;
    for my $ValueIndex ( 0 .. ( $DFDetails->{Multiselect} ? 0 : $#{$Value} ) ) {
        my $FieldID = $DFDetails->{MultiValue} ? $FieldName . '_' . $ValueIndex : $FieldName;

        if ( !$ValueIndex ) {
            if ( $Error{ServerError} ) {
                $Error{DivIDServerError} = "${FieldID}ServerError";
                $Error{ErrorMessage}     = Translatable( $Param{ErrorMessage} || 'This field is required.' );
            }
            if ( $Error{Mandatory} ) {
                $Error{DivIDMandatory}       = "${FieldID}Error";
                $Error{FieldRequiredMessage} = Translatable('This field is required.');
            }
        }

        # The actual value is the technical ID of the referenced object.
        # This might be empty e.g. in a ticket creation mask.
        my $ValueEscaped;
        my $ReferencedObjectID = $Value->[$ValueIndex];
        if ($ReferencedObjectID) {

            # The visible value depends on the referenced object
            my %Description = $Self->ObjectDescriptionGet(
                DynamicFieldConfig => $DFDetails,
                LayoutObject       => $Param{LayoutObject},
                ObjectID           => $ReferencedObjectID,
                UserID             => 1,                      # TODO: what about Permission check
            );
            $ValueEscaped = $Param{LayoutObject}->Ascii2Html(
                Text => $Description{Long},
            );
        }

        push @ResultHTML, $Param{LayoutObject}->Output(
            TemplateFile => $FieldTemplateFile,
            Data         => {
                %FieldTemplateData,
                %Error,
                FieldID       => $FieldID,
                Value         => ( $Value->[$ValueIndex] // '' ),
                ValueEscaped  => ( $ValueEscaped         // '' ),
                SelectionHTML => ( $DFDetails->{EditFieldMode} ne 'AutoComplete' ? $SelectionHTML[$ValueIndex] : undef ),
            },
        );
    }

    my $TemplateHTML;
    if ( $DFDetails->{MultiValue} && !$Param{Readonly} ) {
        $FieldTemplateData{FieldID} = $FieldName . '_Template';

        my $SelectionHTML = $Param{LayoutObject}->BuildSelection(
            Data      => $PossibleValues || {},
            Sort      => 'AlphanumericValue',
            Disabled  => $Param{Readonly},
            Name      => $FieldName,
            ID        => $FieldTemplateData{FieldID},
            Class     => $FieldClass . ( $Param{AJAXUpdate} ? ' FormUpdate' : '' ),
            HTMLQuote => 1,
            Multiple  => $DFDetails->{Multiselect},
        );
        $TemplateHTML = $Param{LayoutObject}->Output(
            TemplateFile => $FieldTemplateFile,
            Data         => {
                %FieldTemplateData,
                SelectionHTML => ( $DFDetails->{EditFieldMode} ne 'AutoComplete' ? $SelectionHTML : undef ),
            },
        );
    }

    # for AutoComplete fields, write rendered value to FormCache for later usage in EditFieldValueValidate
    if ( $DFDetails->{EditFieldMode} eq 'AutoComplete' && $Value && !$Param{ServerError} ) {
        $Kernel::OM->Get('Kernel::System::Web::FormCache')->SetFormData(
            LayoutObject => $Param{LayoutObject},
            Key          => 'PossibleValues_DynamicField_' . $Param{DynamicFieldConfig}{Name},
            Value        => $Value,
        );
    }

    # call EditLabelRender on the common Driver
    my $LabelString = $Self->EditLabelRender(
        %Param,
        Mandatory => $Param{Mandatory} || '0',
        FieldName => $DFDetails->{MultiValue} ? "${FieldName}_0" : $FieldName,
    );

    my %Data = (
        Label => $LabelString,
    );

    # decide which structure to return
    if ( $DFDetails->{MultiValue} ) {
        $Data{MultiValue}         = \@ResultHTML;
        $Data{MultiValueTemplate} = $TemplateHTML;
    }
    else {
        $Data{Field} = $ResultHTML[0];
    }

    return \%Data;
}

sub EditFieldValueValidate {
    my ( $Self, %Param ) = @_;

    my $DynamicFieldConfig = $Param{DynamicFieldConfig};

    # get the field value from the http request
    my $Value = $Self->EditFieldValueGet(
        DynamicFieldConfig => $DynamicFieldConfig,
        ParamObject        => $Param{ParamObject},

        # not necessary for this Driver but place it for consistency reasons
        ReturnValueStructure => 1,
    );

    my $ServerError;
    my $ErrorMessage;
    my $ValueItemsPresent = 0;

    if ( $Value->@* ) {

        my $DFName = $DynamicFieldConfig->{Name};

        if ( defined $Param{SetIndex} ) {
            $DFName .= "_$Param{SetIndex}";
        }

        # if the value would change, we need to verify that the user is really allowed
        # to access the provided referenced data via this form
        # this is the case if either the referenced data was shown via a search (1)
        # or is currently stored for the edited ticket/ci/... (2)
        my $LastSearchResults = $Kernel::OM->Get('Kernel::System::Web::FormCache')->GetFormData(
            LayoutObject => $Kernel::OM->Get('Kernel::Output::HTML::Layout'),
            Key          => 'PossibleValues_DynamicField_' . $DFName,
        );

        if ( $DynamicFieldConfig->{Config}{PossibleNone} ) {
            push $LastSearchResults->@*, '';
        }

        # in set case, we fetch the template values and either concatenate them to the search results
        #   or, if no search results are present, use the template values entirely
        if ( defined $Param{SetIndex} ) {
            my $TemplateName          = $DynamicFieldConfig->{Name} . '_Template';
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

        # check if EditFieldValue is present in last search results
        my $Allowed;
        for my $ValueItem ( $Value->@* ) {

            $Allowed = ( grep { ( $_ // '' ) eq $ValueItem } $LastSearchResults->@* ) ? 1 : 0;

            if ( $Allowed && $ValueItem ) {

                $ValueItemsPresent++;
            }
            elsif ($ValueItem) {
                return {
                    ServerError  => 1,
                    ErrorMessage => 'Value invalid!',
                };
            }
        }
    }
    elsif ( $Param{Mandatory} ) {
        return {
            ServerError  => 1,
            ErrorMessage => 'This field is required.',
        };
    }

    if ( $Param{Mandatory} && $ValueItemsPresent == 0 ) {

        $ServerError  = 1;
        $ErrorMessage = 'The field content is invalid';
    }

    # create resulting structure
    return {
        ServerError  => $ServerError,
        ErrorMessage => $ErrorMessage,
    };
}

sub DisplayValueRender {
    my ( $Self, %Param ) = @_;

    # activate HTMLOutput when it wasn't specified
    my $HTMLOutput = $Param{HTMLOutput} // 1;

    my $MultiLink = $Param{MultiLink} // 0;

    # get raw Title and Value strings from field value
    my $ValueMaxChars = $Param{ValueMaxChars} || '';
    my $TitleMaxChars = $Param{TitleMaxChars} || '';

    # check value
    my @ObjectIDs;
    if ( ref $Param{Value} eq 'ARRAY' ) {
        @ObjectIDs = @{ $Param{Value} };
    }
    else {
        @ObjectIDs = ( $Param{Value} );
    }

    # get descriptive names for the values, e.g. TicketNumber for TicketID
    my @LongObjectDescriptions;
    my @Links;
    {
        for my $ObjectID (@ObjectIDs) {
            if ($ObjectID) {
                my %Description = $Self->ObjectDescriptionGet(
                    DynamicFieldConfig => $Param{DynamicFieldConfig},
                    ObjectID           => $ObjectID,
                    Link               => $HTMLOutput,
                    LayoutObject       => $Param{LayoutObject},
                );
                push @LongObjectDescriptions, $Description{Long};
                push @Links, ( $Description{Link} // '' );
            }
            else {
                push @LongObjectDescriptions, '';
                push @Links,                  '';
            }
        }
    }

    my ( @ReadableValues,    @ReadableTitles );
    my ( $ShowValueEllipsis, $ShowTitleEllipsis );

    VALUEITEM:
    for my $ReadableValue (@LongObjectDescriptions) {
        $ReadableValue //= '';
        my $ReadableLength = length $ReadableValue;

        # set title equal value
        my $ReadableTitle = $ReadableValue;

        # cut strings if needed
        if ( $ValueMaxChars ne '' ) {

            if ( length $ReadableValue > $ValueMaxChars ) {
                $ShowValueEllipsis = 1;
            }
            $ReadableValue = substr $ReadableValue, 0, $ValueMaxChars;

            # decrease the max parameter
            if ( !$MultiLink ) {
                $ValueMaxChars = $ValueMaxChars - $ReadableLength;
                if ( $ValueMaxChars < 0 ) {
                    $ValueMaxChars = 0;
                }
            }
        }

        if ( $TitleMaxChars ne '' ) {

            if ( length $ReadableTitle > $ValueMaxChars ) {
                $ShowTitleEllipsis = 1;
            }
            $ReadableTitle = substr $ReadableTitle, 0, $TitleMaxChars;

            # decrease the max parameter
            if ( !$MultiLink ) {
                $TitleMaxChars = $TitleMaxChars - $ReadableLength;
                if ( $TitleMaxChars < 0 ) {
                    $TitleMaxChars = 0;
                }
            }
        }

        # HTMLOutput transformations
        if ($HTMLOutput) {

            $ReadableValue = $Param{LayoutObject}->Ascii2Html(
                Text => $ReadableValue,
            );
            $ReadableTitle = $Param{LayoutObject}->Ascii2Html(
                Text => $ReadableTitle,
            );
        }

        push @ReadableValues, $ReadableValue;
        push @ReadableTitles, $ReadableTitle;
    }

    # set new line separator
    my $ItemSeparator = $HTMLOutput ? '<br/>' : '\n';

    my $Value = join $ItemSeparator, @ReadableValues;
    my $Title = join ', ', @ReadableTitles;

    if ($ShowValueEllipsis) {
        $Value .= '...';
        @ReadableValues = map { $_ ? $_ . '...' : $_ } @ReadableValues;
    }
    if ($ShowTitleEllipsis) {
        $Title .= '...';
        @ReadableTitles = map { $_ ? $_ . '...' : $_ } @ReadableTitles;
    }

    if ($MultiLink) {
        return {
            Value       => \@ReadableValues,
            Title       => \@ReadableTitles,
            Link        => \@Links,
            LinkPreview => [ map {''} @ReadableValues ],
        };
    }

    # return a data structure
    return {
        Value       => $Value,
        Title       => $Title,
        Link        => @ObjectIDs ? $Links[0] : undef,
        LinkPreview => '',
    };
}

sub SearchFieldRender {
    my ( $Self, %Param ) = @_;

    # take config from field config
    my $FieldName  = 'Search_DynamicField_' . $Param{DynamicFieldConfig}{Name};
    my $FieldLabel = $Param{DynamicFieldConfig}{Label};

    # set the field value
    my $Value = $Param{DefaultValue} // '';

    # get the field value, this function is always called after the profile is loaded
    my $FieldValue = $Self->SearchFieldValueGet(%Param);

    # set values from profile if present
    if ( defined $FieldValue ) {
        $Value = $FieldValue;
    }

    # check if value is an array reference (GenericAgent Jobs and NotificationEvents)
    if ( IsArrayRefWithData($Value) ) {
        $Value = @{$Value}[0];
    }

    # check and set class if necessary
    my $FieldClass = "W50pc $Self->{FieldCSSClass}";    # for field specific JS

    my $ValueEscaped = $Param{LayoutObject}->Ascii2Html(
        Text => $Value,
    );

    my $FieldLabelEscaped = $Param{LayoutObject}->Ascii2Html(
        Text => $Param{LayoutObject}{LanguageObject}->Translate($FieldLabel),
    );

    my $HTMLString = <<"EOF";
<input type="hidden" id="$FieldName" name="$FieldName" value="$ValueEscaped" />
<input type="text" class="$FieldClass" id="Autocomplete_$FieldName" name="Autocomplete_$FieldName" title="$FieldLabelEscaped" value="$ValueEscaped" />
EOF

    # call EditLabelRender on the common Driver
    my $LabelString = $Self->EditLabelRender(
        %Param,
        FieldName => $FieldName,
    );

    return {
        Field => $HTMLString,
        Label => $LabelString,
    };
}

sub SearchFieldValueGet {
    my ( $Self, %Param ) = @_;

    my $Value;

    # get dynamic field value from param object
    if ( defined $Param{ParamObject} ) {
        $Value = $Param{ParamObject}->GetParam(
            Param => 'Search_DynamicField_' . $Param{DynamicFieldConfig}->{Name}
        );
    }

    # otherwise get the value from the profile
    elsif ( defined $Param{Profile} ) {
        $Value = $Param{Profile}->{ 'Search_DynamicField_' . $Param{DynamicFieldConfig}->{Name} };
    }
    else {
        return;
    }

    if ( defined $Param{ReturnProfileStructure} && $Param{ReturnProfileStructure} eq 1 ) {
        return {
            'Search_DynamicField_' . $Param{DynamicFieldConfig}->{Name} => $Value,
        };
    }

    return $Value;
}

sub SearchFieldParameterBuild {
    my ( $Self, %Param ) = @_;

    # get field value
    my $Value = $Self->SearchFieldValueGet(%Param);

    # set operator
    my $Operator = 'Equals';

    # search for a wild card in the value
    if ( $Value && ( $Value =~ m{\*} || $Value =~ m{\|\|} ) ) {

        # change operator
        $Operator = 'Like';
    }

    # return search parameter structure
    return {
        Parameter => {
            $Operator => $Value,
        },
        Display => $Value,
    };
}

sub StatsFieldParameterBuild {
    my ( $Self, %Param ) = @_;

    return {
        Name    => $Param{DynamicFieldConfig}->{Label},
        Element => 'DynamicField_' . $Param{DynamicFieldConfig}->{Name},
        Block   => 'InputField',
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

    my $Value = '';

    # check value
    my @Values;
    if ( ref $Param{Value} eq 'ARRAY' ) {
        @Values = @{ $Param{Value} };
    }
    else {
        @Values = ( $Param{Value} );
    }

    # get descriptive names for the values, e.g. TicketNumber for TicketID
    my @LongObjectDescriptions;
    {
        for my $ObjectID (@Values) {
            if ($ObjectID) {

                # perform external source transformation if necessary
                if ( $Param{ExternalSource} && $Param{DynamicFieldConfig}{Config}{ImportSearchAttribute} && $Self->can('SearchObjects') ) {
                    my $TransformResult = $Self->_TransformExternalSource(
                        DynamicFieldConfig => $Param{DynamicFieldConfig},
                        ValueArray         => [$ObjectID],
                        UserID             => 1,
                    );
                    $ObjectID = $TransformResult->[0];
                }

                my %Description = $Self->ObjectDescriptionGet(
                    DynamicFieldConfig => $Param{DynamicFieldConfig},
                    ObjectID           => $ObjectID,
                );

                push @LongObjectDescriptions, $Description{Long};
            }
            else {
                push @LongObjectDescriptions, '';
            }
        }
    }

    # prevent joining undefined values
    @Values = map { $_ // '' } @LongObjectDescriptions;

    # set new line separator
    my $ItemSeparator = ', ';

    # Output transformations
    $Value = join( $ItemSeparator, @Values );
    my $Title = $Value;

    # cut strings if needed
    if ( $Param{ValueMaxChars} && length($Value) > $Param{ValueMaxChars} ) {
        $Value = substr( $Value, 0, $Param{ValueMaxChars} ) . '...';
    }
    if ( $Param{TitleMaxChars} && length($Title) > $Param{TitleMaxChars} ) {
        $Title = substr( $Title, 0, $Param{TitleMaxChars} ) . '...';
    }

    # return a data structure
    return {
        Value => $Value,
        Title => $Title,
    };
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

    my $Value;

    if ( $Param{SetCount} ) {
        if ( $Param{DynamicFieldConfig}{Config}{MultiValue} ) {
            for my $i ( 0 .. $Param{SetCount} - 1 ) {
                for my $j ( 0 .. int( rand(3) ) ) {
                    $Value->[$i][$j] = int( rand(500) );
                }
            }
        }
        else {
            for my $i ( 0 .. $Param{SetCount} - 1 ) {
                $Value->[$i] = int( rand(500) );
            }
        }

        $Param{Set} = 1;
    }

    elsif ( $Param{DynamicFieldConfig}{Config}{MultiValue} ) {
        for my $j ( 0 .. int( rand(3) ) ) {
            $Value->[$j] = int( rand(500) );
        }
    }

    else {
        $Value = int( rand(500) );
    }

    my $Success = $Self->ValueSet(
        %Param,
        Value => $Value,
    );

    if ( !$Success ) {
        return {
            Success => 0,
        };
    }
    return {
        Success => 1,
        Value   => $Value,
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

sub ValueLookup {
    my ( $Self, %Param ) = @_;

    return $Param{Key} // '';
}

sub GetFieldTypeSettings {
    my ( $Self, %Param ) = @_;

    # setting independent from the referenced object
    my @GenericSettings;

    # For reference dynamic fields we want to display the referenced object type,
    # but the user should not be able to easily change that.
    # The select field can't be simply disabled as this would prevent that the info
    # is passed to the backend. Therefore we set up a list with a single element.
    {
        push @GenericSettings,
            {
                ConfigParamName => 'ReferencedObjectType',
                Label           => Translatable('Referenced object type'),
                Explanation     => Translatable('Select the type of the referenced object.'),
                InputType       => 'Selection',
                SelectionData   => { $Self->{ReferencedObjectType} => $Self->{ReferencedObjectType} },
                PossibleNone    => 0,
                Mandatory       => 1,
            };
    }

    # set up the edit field mode selection
    {
        push @GenericSettings,
            {
                ConfigParamName => 'EditFieldMode',
                Label           => Translatable('Input mode of edit field'),
                Explanation     => Translatable('Select the input mode for the edit field.'),
                InputType       => 'Selection',
                SelectionData   => {
                    'AutoComplete' => 'AutoComplete',
                    'Dropdown'     => 'Dropdown',
                    'Multiselect'  => 'Multiselect',
                },
                PossibleNone => 0,
            };
    }

    # add possible none option
    {
        push @GenericSettings,
            {
                ConfigParamName => 'PossibleNone',
                Label           => Translatable('Add empty value'),
                Explanation     => Translatable('Activate this option to create an empty selectable value.'),
                InputType       => 'Selection',
                SelectionData   => {
                    0 => Translatable('No'),
                    1 => Translatable('Yes'),
                },
                PossibleNone => 0,
            };
    }

    # set up the field type specific settings
    # This dynamic field supports multiple values.
    {
        my %MultiValueSelectionData = (
            0 => Translatable('No'),
            1 => Translatable('Yes'),
        );

        push @GenericSettings,
            {
                ConfigParamName => 'MultiValue',
                Label           => Translatable('Multiple Values'),
                Explanation     => Translatable('Activate this option to allow multiple values for this field.'),
                InputType       => 'Selection',
                SelectionData   => \%MultiValueSelectionData,
                PossibleNone    => 0,
            };
    }

    my $LinkObject            = $Kernel::OM->Get('Kernel::System::LinkObject');
    my $ReferencingObjectType = $Param{ObjectType};

    # Create the selectable type list from the possible types from the SysConfig.
    my @SelectionData;

    # get possible types list,
    # actually the order of Object1 and Object2 is not relevant
    my $Object1           = $ReferencingObjectType        =~ s/^ITSMConfigItemVersion$/ITSMConfigItem/r;
    my $Object2           = $Self->{ReferencedObjectType} =~ s/^ITSMConfigItemVersion$/ITSMConfigItem/r;
    my %PossibleTypesList = $LinkObject->PossibleTypesList(
        Object1 => $Object1,    # the entity that holds the Reference dynamic field can be a config item or a ticket
        Object2 => $Object2,    # the referenced object
    );

    # only show selection if there are any valid link types
    if ( scalar keys %PossibleTypesList != 0 ) {

        POSSIBLETYPE:
        for my $PossibleType ( sort { lc $a cmp lc $b } keys %PossibleTypesList ) {

            # look up type id,
            # insert the name into the table link_type if it does not exist yet
            my $TypeID = $LinkObject->TypeLookup(
                Name   => $PossibleType,
                UserID => 1,               # TODO: get the actual id of the current user
            );

            # get type
            my %Type = $LinkObject->TypeGet(
                TypeID => $TypeID,
                UserID => $Self->{UserID},
            );

            push @SelectionData,
                {
                    Key   => $PossibleType,
                    Value => "Source -$Type{SourceName}\-> Target ($Type{TargetName})",
                };
        }

        push @GenericSettings,
            {
                InputType       => 'Selection',
                ConfigParamName => $Self->{ReferencedObjectType} =~ '^ITSMConfigItem' ? 'LinkType' : 'LinkObjectForReferenceType',
                Label           => Translatable('Link type'),
                Explanation     => Translatable('Select the link type.'),
                SelectionData   => \@SelectionData,
                PossibleNone    => 1,
            };

        my @SelectionDirectionData = (
            {
                Key   => 'ReferencingIsSource',
                Value => Translatable('Forwards: Referencing (Source) -> Referenced (Target)'),
            },
            {
                Key   => 'ReferencingIsTarget',
                Value => Translatable('Backwards: Referenced (Source) -> Referencing (Target)'),
            },
        );

        push @GenericSettings,
            {
                ConfigParamName => 'LinkDirection',
                Label           => Translatable('Link Direction'),
                Explanation     =>
                Translatable('The referencing object is the one containing this dynamic field, the referenced object is the one selected as value of the dynamic field.'),
                InputType     => 'Selection',
                SelectionData => \@SelectionDirectionData,
                DefaultKey    => 'ReferencingIsSource',
                PossibleNone  => 0,
            };
    }

    return @GenericSettings;
}

=head2 PossibleValuesGet()

A wrapper for SearchObjects method.

    $DynamicFieldBackendObject->PossibleValuesGet(
        DynamicFieldConfig => $DynamicFieldConfig,      # required
        Object             => {                         # optional
            %TicketData,
        },
        ParamObject        => $ParamObject,             # optional
    );

=cut

sub PossibleValuesGet {
    my ( $Self, %Param ) = @_;

    # if no ParamObject and no Object data are present, we assume existing possible values as valid
    #   this prevents performing a search with empty result and thus overwriting of valid values in FormCache
    if ( $Param{PossibleValues} && !( $Param{ParamObject} || $Param{Object} ) ) {
        return $Param{PossibleValues};
    }

    my %PossibleValues;

    # set PossibleNone attribute
    my $FieldPossibleNone;
    if ( defined $Param{OverridePossibleNone} ) {
        $FieldPossibleNone = $Param{OverridePossibleNone};
    }
    else {
        $FieldPossibleNone = $Param{DynamicFieldConfig}->{Config}->{PossibleNone} || 0;
    }

    # set none value if defined on field config
    #   NOTE  this is done here instead of passing it to $LayoutObject->BuildSelection() in $Self->EditFieldRender() on purpose.
    #         The reason is that some ACL mechanisms only work when the empty value is present in the PossibleValues data,
    #         e.g. removing it via ACL.
    if ($FieldPossibleNone) {
        %PossibleValues = ( '' => '-' );
    }

    my $LayoutObject = $Kernel::OM->Get('Kernel::Output::HTML::Layout');

    # passing $Param{ParamObject} or $Param{Object} to SearchObjects()
    my @SearchResult = $Self->SearchObjects(
        %Param,
        UserID => $LayoutObject->{UserID},
    );

    # if we are in an edit mask, FormID and SessionID will be provided by the LayoutObject
    # in this case we store the possible values for later verification
    if ( $LayoutObject->{FormID} && $LayoutObject->{SessionID} ) {
        $Kernel::OM->Get('Kernel::System::Web::FormCache')->SetFormData(
            LayoutObject => $LayoutObject,
            Key          => 'PossibleValues_DynamicField_' . $Param{DynamicFieldConfig}{Name},
            Value        => \@SearchResult,
        );
    }

    for my $ResultItem (@SearchResult) {
        my %ItemDescription = $Self->ObjectDescriptionGet(
            DynamicFieldConfig => $Param{DynamicFieldConfig},
            LayoutObject       => $LayoutObject,
            ObjectID           => $ResultItem,
            UserID             => 1,
        );
        %PossibleValues = (
            %PossibleValues,
            $ResultItem => $ItemDescription{Normal},
        );
    }

    return \%PossibleValues;
}

sub GetFieldState {
    my ( $Self, %Param ) = @_;

    my $DynamicFieldConfig = $Param{DynamicFieldConfig};

    # in case of lens pointing to a reference field, execution is necessary
    if ( !$Param{NeedsReset} && !$Param{Reappears} && !$Param{Disappears} ) {
        return () if !IsArrayRefWithData( $DynamicFieldConfig->{Config}{ReferenceFilterList} );
        return () if none { $Param{ChangedElements}->{ $_->{EqualsObjectAttribute} // '' } } $DynamicFieldConfig->{Config}{ReferenceFilterList}->@*;
    }

    my $Value;

    # field reappearing or hiding - set value of passed object data
    if ( $Param{Reappears} || $Param{Disappears} ) {
        $Value = $Param{DynamicFieldDataDB} ? $Param{DynamicFieldDataDB}{"DynamicField_$DynamicFieldConfig->{Name}"} : undef;
    }
    else {
        $Value = $Param{GetParam}{DynamicField}{ 'DynamicField_' . $DynamicFieldConfig->{Name} };
    }

    # currently, all reference field values are array refs, but just to be safe, include value transformation
    if ( !ref $Value ) {
        $Value = [$Value];
    }

    my %Object = (
        $Param{GetParam}->%*,
        $Param{GetParam}{DynamicField}->%*,

        # ticket specific
        CustomerUserID => $Param{CustomerUser} || $Param{GetParam}{CustomerUserID},
    );

    if ( $DynamicFieldConfig->{Config}{EditFieldMode} eq 'AutoComplete' ) {
        return if !$Value->[0];

        # value holds object id(s) at this point
        my @CheckedValues;
        my %PossibleValues;
        my $ValueChanged = 0;
        ITEM:
        for my $ValueItem ( $Value->@* ) {

            # do not execute search for empty values for performance reasons
            if ( !defined $ValueItem || $ValueItem eq '' ) {
                push @CheckedValues, $ValueItem;

                next ITEM;
            }

            # check if $ValueItem is still valid
            my @ObjectIDs = $Self->SearchObjects(
                %Param,
                Object   => \%Object,
                ObjectID => $ValueItem,
            );

            # collect values and set change flag if needed
            #   NOTE: in case of hiding field, we don't care for evaluation
            if ( !@ObjectIDs && !$Param{Disappears} ) {
                push @CheckedValues, '';
                $ValueChanged = 1;
            }
            else {
                my %Description = $Self->ObjectDescriptionGet(
                    DynamicFieldConfig => $DynamicFieldConfig,
                    ObjectID           => $ValueItem,
                );
                $PossibleValues{$ValueItem} = $Description{Long};
                push @CheckedValues, $ValueItem;
            }

            $Kernel::OM->Get('Kernel::System::Web::FormCache')->SetFormData(
                LayoutObject => $Kernel::OM->Get('Kernel::Output::HTML::Layout'),
                Key          => 'PossibleValues_DynamicField_' . $DynamicFieldConfig->{Name},
                Value        => \@CheckedValues,
            );
        }

        if ( $Param{Disappears} || $Param{Reappears} ) {
            if (
                $Self->ValueIsDifferent(
                    DynamicFieldConfig => $DynamicFieldConfig,
                    Value1             => $Param{GetParam}{DynamicField}{"DynamicField_$DynamicFieldConfig->{Name}"},
                    Value2             => \@CheckedValues,
                )
                )
            {
                $ValueChanged = 1;
            }
        }

        # PossibleValues are needed for display value in frontend
        #   e.g. '"Tina Tester" <tina@example.com>' (CustomerUser MailString) vs. 'tina' (CustomerUserID)
        my %Return = (
            PossibleValues => \%PossibleValues,
        );

        if ($ValueChanged) {
            $Return{NewValue} = \@CheckedValues;
        }

        return %Return;
    }

    # fetch possible values for dynamic field
    my $PossibleValues = $Self->PossibleValuesGet(
        %Param,
        DynamicFieldConfig => $DynamicFieldConfig,
        Object             => \%Object,
    );

    my %Return = (
        PossibleValues => $PossibleValues,
    );

    # filter values which are no longer allowed
    #   NOTE: in case of hiding field, we don't care for evaluation
    my @CheckedValues;
    if ( $Param{Disappears} ) {
        @CheckedValues = $Value->@*;
    }
    else {
        @CheckedValues = map { $PossibleValues->{ $_ // '' } ? ( $_ // '' ) : '' } $Value->@*;
    }

    # check if value has changed
    if (
        $Self->ValueIsDifferent(
            DynamicFieldConfig => $DynamicFieldConfig,
            Value1             => $Param{GetParam}{DynamicField}{"DynamicField_$DynamicFieldConfig->{Name}"},
            Value2             => \@CheckedValues,
        )
        )
    {
        $Return{NewValue} = \@CheckedValues;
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
    my %UserIdentifier;
    if ( $Param{UserID} ) {
        %UserIdentifier = ( UserID => $Param{UserID} );
    }
    else {
        %UserIdentifier = ( CustomerUserID => $Param{CustomerUserID} );
    }

    # normalize value into array ref
    my @Value;
    if ( ref $Param{Value} eq 'ARRAY' ) {
        @Value = $Param{Value}->@*;
    }
    else {
        @Value = ( $Param{Value} );
    }

    # validate values
    my @ValidValues;
    VALUEITEM:
    for my $ValueItem (@Value) {

        if ( !$ValueItem ) {
            push @ValidValues, undef;

            next VALUEITEM;
        }

        my @SearchResults = $Self->SearchObjects(
            DynamicFieldConfig => $Param{DynamicFieldConfig},
            ParamObject        => $Param{ParamObject}  // $Kernel::OM->Get('Kernel::System::Web::Request'),
            LayoutObject       => $Param{LayoutObject} // $Kernel::OM->Get('Kernel::Output::HTML::Layout'),
            ObjectID           => $ValueItem,
            Object             => $Param{Object},
            %UserIdentifier,
        );
        if ( any { $_ eq $ValueItem } @SearchResults ) {
            push @ValidValues, $ValueItem;
        }
        else {
            push @ValidValues, undef;
        }
    }

    # pre-filling cache for reference field - necessary for ACL calculation of lens fields
    $Kernel::OM->Get('Kernel::System::Web::FormCache')->SetFormData(
        LayoutObject => $Param{LayoutObject} // $Kernel::OM->Get('Kernel::Output::HTML::Layout'),
        FormID       => $Param{FormID},
        Key          => 'PossibleValues_DynamicField_' . $Param{DynamicFieldConfig}{Name} . ( defined $Param{SetIndex} ? "_$Param{SetIndex}" : '' ),
        Value        => \@ValidValues,
    );

    return \@ValidValues;
}

sub _CreateAutoLinkObjectLink {

    my ( $Self, %Param ) = @_;

    my $LinkObject = $Kernel::OM->Get('Kernel::System::LinkObject');

    for my $Needed (qw(DynamicField ObjectID UserID)) {
        if ( !$Param{$Needed} ) {

            $Kernel::OM->Get('Kernel::System::Log')->Log(
                Priority => 'debug',
                Message  => "Missing Input Param '$Needed' needed to create Link\n",
            );
            return;
        }
    }

    return unless $Param{Value};

    my $DynamicField  = $Param{DynamicField};
    my $LinkDirection = $DynamicField->{Config}->{LinkDirection};
    my $LinkType      = $DynamicField->{Config}->{LinkObjectForReferenceType} || $DynamicField->{Config}->{LinkType};

    # if linking disabled in DF config, do nothing
    return unless $LinkType;

    # object types for linking
    my $TargetObject = $DynamicField->{FieldType};
    $TargetObject =~ s/^ConfigItem/ITSMConfigItem/;
    $TargetObject =~ s/^ITSMConfigItemVersion/ITSMConfigItem/;

    my $SourceObject = $DynamicField->{ObjectType};
    $SourceObject =~ s/^ConfigItem/ITSMConfigItem/;
    $SourceObject =~ s/^ITSMConfigItemVersion/ITSMConfigItem/;

    # object key IDs for linking
    my $TargetKey = $Self->_GetEntityIDForLinking(
        LinkKey  => 'Target',
        TypeName => $DynamicField->{FieldType},
        ID       => $Param{Value},
    );

    my $SourceKey = $Self->_GetEntityIDForLinking(
        LinkKey  => 'Source',
        TypeName => $DynamicField->{ObjectType},
        ID       => $Param{ObjectID},
    );

    # link direction
    if ( $LinkDirection ne 'ReferencingIsSource' ) {

        # swap variables around
        ( $SourceObject, $TargetObject ) = ( $TargetObject, $SourceObject );
        ( $SourceKey,    $TargetKey )    = ( $TargetKey,    $SourceKey );
    }

    # check if link already exists

    my $LinkList = $LinkObject->LinkList(
        Object  => $SourceObject,
        Key     => $SourceKey,
        Object2 => $TargetObject,
        State   => 'Valid',
        UserID  => $Param{UserID},
    );

    my $Links = $LinkList->{$SourceObject}->{$LinkType};
    for my $LinkTypeKey ( keys $Links->%* ) {

        my $References = $Links->{$LinkTypeKey};
        for my $Key ( keys $References->%* ) {

            return if $Key == $SourceKey;
        }
    }

    # and the other way round
    $Links = $LinkList->{$TargetObject}->{$LinkType};
    for my $LinkTypeKey ( keys $Links->%* ) {

        my $References = $Links->{$LinkTypeKey};
        for my $Key ( keys $References->%* ) {

            return if $Key == $TargetKey;
        }
    }

    if ( IsStringWithData($TargetKey) ) {

        # do the actual linking
        my $Success = $LinkObject->LinkAdd(
            SourceObject => $SourceObject,    # eg 'Ticket',
            SourceKey    => $SourceKey,
            TargetObject => $TargetObject,    # eg 'ITSMConfigItem',
            TargetKey    => $TargetKey,
            Type         => $LinkType,        # eg 'RelevantTo',
            State        => 'Valid',
            UserID       => $Param{UserID},
        );

        if ( !$Success ) {

            $Kernel::OM->Get('Kernel::System::Log')->Log(
                Priority => 'error',
                Message  => "Unable to create Link $SourceObject ($SourceKey) -- $LinkType -> $TargetObject $TargetKey\n",
            );
            return;
        }
        else {
            return 1;
        }
    }
    elsif ( IsArrayRefWithData($TargetKey) ) {

        TARGET:
        for my $Target ( @{$TargetKey} ) {
            next TARGET if !IsStringWithData($Target);

            # do the actual linking
            my $Success = $LinkObject->LinkAdd(
                SourceObject => $SourceObject,    # eg 'Ticket',
                SourceKey    => $SourceKey,
                TargetObject => $TargetObject,    # eg 'ITSMConfigItem',
                TargetKey    => $Target,
                Type         => $LinkType,        # eg 'RelevantTo',
                State        => 'Valid',
                UserID       => $Param{UserID},
            );

            if ( !$Success ) {
                $Kernel::OM->Get('Kernel::System::Log')->Log(
                    Priority => 'error',
                    Message  => "Unable to create Link $SourceObject ($SourceKey) -- $LinkType -> $TargetObject $TargetKey\n",
                );
            }
        }
        return 1;
    }

    $Kernel::OM->Get('Kernel::System::Log')->Log(
        Priority => 'error',
        Message  => "Unable to create Link $SourceObject ($SourceKey) -- $LinkType -> $TargetObject \n",
    );

    return;
}

sub _GetEntityIDForLinking {

    my ( $Self, %Param ) = @_;

    my $ID       = $Param{ID};
    my $TypeName = $Param{TypeName};
    my $LinkKey  = $Param{LinkKey};

    # determine name for the K/S/DynamicField/ObjectType/* ObjectTypeHandler class
    # upgrade ConfigItem type names to long form (starting with ITSM*)
    # and treat ConfigItemVersion like ConfigItem
    $TypeName =~ s/^ConfigItem/ITSMConfigItem/;
    $TypeName =~ s/^ITSMConfigItemVersion/ITSMConfigItem/;

    # BackendObject has all the ObjectType Handlers loaded as properties
    my $BackendObject = $Kernel::OM->Get('Kernel::System::DynamicField::Backend');

    # determine the property name for our typename
    my $BackendTypeObjectKey = "DynamicField" . $TypeName . 'HandlerObject';

    # if there is a TypeObject handler object ...
    if ( exists $BackendObject->{$BackendTypeObjectKey} ) {

        my $BackendTypeObject = $BackendObject->{$BackendTypeObjectKey};

        # ask TypeObject if it supports linking ID resolution
        my $HasGetEntityIDforLinking = $BackendTypeObject->can('GetEntityIDforLinking');

        if ($HasGetEntityIDforLinking) {

            return $BackendTypeObject->GetEntityIDforLinking(
                ID       => $ID,
                LinkKey  => $LinkKey,
                TypeName => $Param{TypeName},
            );
        }
    }

    # otherwise ID stays as is
    return $ID;
}

1;
