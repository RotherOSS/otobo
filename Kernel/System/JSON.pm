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

package Kernel::System::JSON;

use v5.24;
use strict;
use warnings;
use namespace::autoclean;
use utf8;

# core modules

# CPAN modules
use Cpanel::JSON::XS 4.0 ();
use Types::Serialiser ();
use Try::Tiny;

# OTOBO modules

our @ObjectDependencies = (
    'Kernel::System::Log',
);

=for stopwords CESU

=head1 NAME

Kernel::System::JSON - JSON lib that wraps Cpanel::JSON::XS

=head1 DESCRIPTION

Provide support for serializing Perl data structures to JSON
and for deserializing JSON to Perl data structures.

Also included are helper methods for dealing with boolean values.

=head1 PUBLIC INTERFACE

=head2 new()

create a JSON object. Do not use it directly, instead use:

    my $JSONObject = $Kernel::OM->Get('Kernel::System::JSON');

=cut

sub new {
    my ($Type) = @_;

    # allocate a new hash for object, even though that hash is never used
    return bless {}, $Type;
}

=head2 Encode()

Serialise a Perl data structure into a string that contains JSON.
Supported data structures are hashrefs, arrayrefs and simple scalars like strings and numbers.
An undefined value is fine too.
The result will be Perl string that may have code points greater 255.

    my $JSONString = $JSONObject->Encode(
        Data     => $Data,
        SortKeys => 1, # (optional) (0|1) default 0, to sort the keys of the JSON data
        Pretty   => 1, # (optional) (0|1) default 0, to pretty print
    );

This method may throw an exception when there is invalid UTF-8 encountered in the input.
Surrogate pairs, like in CESU-8, are transformed into the corresponding code point.
Lone high or low surrogate code points are replaces by the replacement character U+FFFD.

=cut

sub Encode {
    my ( $Self, %Param ) = @_;

    # an undefined value is fine for the parameter Data
    if ( !exists $Param{Data} ) {
        $Kernel::OM->Get('Kernel::System::Log')->Log(
            Priority => 'error',
            Message  => 'Need Data!',
        );

        return;
    }

    # create a JSON::XS compatible object
    my $JSONObject = Cpanel::JSON::XS->new;

    # Accept non-reference data, data that is neither a hash- nor an array reference.
    # This is actually the default since JSON::XS 4.0 which was released in 2018.
    $JSONObject->allow_nonref(1);

    # sort the keys of the JSON data
    if ( $Param{SortKeys} ) {
        $JSONObject->canonical(1);
    }

    # pretty print - can be useful for debugging purposes
    if ( $Param{Pretty} ) {
        $JSONObject->pretty(1);
    }

    # JSON::XS emitted numbers as strings. Let's do the same if requested.
    if ( $Param{StringifyScalars} ) {
        $Param{Data} = $Self->_StringifyScalarsProcess( Data => $Param{Data} );
    }

    # Serialise the Perl data structure into the format JSON.
    #
    # The attribute utf8 of $JSONObject is not set. This means
    # that the result of encode() will be a Perl string that may
    # contain character with a code point greater 255.
    # Unicode LS and PS are not replaced. But see below.
    # $Param{Data}->{sample_newline} = "\x{2028}" if ref $Param{Data} eq 'HASH';
    #
    # The method encode() croaks on error, so there should be no circumstances
    # where undef or an empty list is returned. But, just in case, return the JSON
    # for an empty string in that case.
    # Note that the string `q{0}` is valid JSON and thus should not be
    # turned into the string `q{""}`.
    my $JSONEncoded = try {
        $JSONObject->encode( $Param{Data} ) // q{""};
    }
    catch {
        my $Error = $_;

        # Check if error is related to surrogates or malformed unicode
        # Rethrow if there was an other error
        die $Error unless $Error =~ m/malformed or illegal unicode|surrogate/i;

        # Make a deep copy of the data to avoid modifying the original
        my $CleanData = $Self->_DeepCopySurrogateClean( $Param{Data} );

        # Try encoding again with cleaned data
        my $JSONEncodedSecondTry = try {
            $JSONObject->encode($CleanData) // q{""};
        }
        catch {

            # do not try again
            $Kernel::OM->Get('Kernel::System::Log')->Log(
                Priority => 'error',
                Message  => "JSON encoding still failed after surrogate cleaning: $_",
            );

            die $_;
        };

        return $JSONEncodedSecondTry;
    };

    # Special handling of problematic unicode code points:
    #   U+02028 - LINE SEPARATOR
    #   U+02029 - PARAGRAPH SEPARATOR
    # These two characters are valid in JSON but not in JavaScript.
    # See http://timelessrepo.com/json-isnt-a-javascript-subset or
    # https://www.cnblogs.com/rubylouvre/archive/2011/05/16/2048198.html
    #
    # In Kernel::System::JSON the stance is that the generated JSON should
    # be both valid JSON and valid JavaScript. Therefore the two characters
    # are coded as \u escapes.
    #
    # Nevertheless, using the generated JSON as JavaScript is strongly discouraged.
    $JSONEncoded =~ s/\x{2028}/\\u2028/xmsg;
    $JSONEncoded =~ s/\x{2029}/\\u2029/xmsg;

    return $JSONEncoded;
}

=head2 Decode()

Deserialize a JSON string to a Perl data structure. Booleans are mapped to the values C<0> and C<1>.

    my $PerlStructureScalar = $JSONObject->Decode(
        Data => '{"Key1":"Value1","Key2":42,"Key3":"Another Value", "Key4":true, "Key5":false}'
    );

Returns:

    $PerlStructureScalar = {
            Key1   => 'Value1',
            Key2   => 42,
            Key3   => 'Another Value'
            Key4   => 1,
            Key5   => 0,
    }

In case of an error, an empty list is returned.

=cut

sub Decode {
    my ( $Self, %Param ) = @_;

    # check for needed data
    return unless defined $Param{Data};

    # create a JSON::XS compatible object that does the actual parsing
    my $JSONObject = Cpanel::JSON::XS->new;

    # Accept non-reference data, data that is neither a hash- nor an array reference.
    # This is actually the default since JSON::XS 4.0 which was released in 2018.
    $JSONObject->allow_nonref(1);

    # In OTOBO 10.0.x and OTOBO 10.1.x there is a tree walker that
    # replaces the boolean values, that is instances of JSON::PP::Boolean,
    # with the plain integer values 0 and 1.
    #
    # OTOBO 11.0.x uses the method JSON::XS::boolean_values(0, 1) for that purpose.
    #
    # For OTOBO 11.1.x, the desired behavior can't easily be achieved
    # with the method Cpanel::JSON::XS::unblessed_bool(1). This is because
    # unblessed_bool(1) turn the booleans into dualvar variables. The value for false
    # would be stringified as the empty string.
    # Therefore the tree walker for handling booleans is resurrected.

    # Deserialize JSON and get a Perl data structure.
    # Use Try::Tiny as JSON::XS->decode() dies when providing a malformed JSON string.
    # In that case we want to return an empty list.
    my $Success = 1;
    my $Scalar  = try {
        $JSONObject->decode( $Param{Data} );
    }
    catch {
        $Success = 0;

        $Kernel::OM->Get('Kernel::System::Log')->Log(
            Priority => 'error',
            Message  => 'Decoding the JSON string failed: ' . $_,
        );

        undef;    # keep $Scalar undefined
    };

    # sanitize leftover boolean objects
    $Scalar = $Self->_BooleansProcess(
        JSON => $Scalar,
    );

    return unless $Success;    # decode threw an exception
    return $Scalar;            # return the data structure, which might also be 0, '', or undef.
}

=head2 True()

returns a constant that can be mapped to a boolean true value
in JSON rather than a string with "true".

    my $Constant = $JSONObject->True();
    my $JSON     = $JSONObject->Encode(
        Data => $Constant,
    );

This will return the string C<q{true}>.
If you pass the perl string C<q{true}> to JSON, it will return C<q{"true"}>
as a JSON string instead.

=cut

sub True {
    return Types::Serialiser::true;
}

=head2 False()

like C<True()>, but for a false boolean value.

    my $Constant = $JSONObject->False();
    my $JSON     = $JSONObject->Encode(
        Data => $Constant,
    );

This returns the String C<q{false}>.

=cut

sub False {
    return Types::Serialiser::false;
}

=head2 ToBoolean()

Return a boolean constant depending on whether the parameter evaluates to B<true> or B<false>
in a Perl context.

    my $Constant = $JSONObject->ToBoolean( 2 > 3 );
    my $JSON = $JSONObject->Encode(
        Data => $Constant,
    );

In this case the returned JSON will be C<q{false}>. For true expressions we get C<q{true}>.

=cut

sub ToBoolean {
    my ( $Self, $Scalar ) = @_;

    return $Scalar ? $Self->True : $Self->False;
}

=head2 IsBool()

Indicates whether the passed in variable is a boolean value. Specifically whether it is an
instance of C<Types::Serialiser::Boolean>. Note that C<Types::Serialiser::Boolean> is an alias for C<JSON::PP::Boolean>.

    my $IsBool1 = $JSONObject->IsBool(1);                   # assigns undef
    my $IsBool2 = $JSONObject->IsBool( $JSONObject->False); # assigns 1

In this case the returned JSON will be C<q{false}>. For true expressions we get C<q{true}>.

=cut

sub IsBool {
    my ( $Self, $Scalar ) = @_;

    return Types::Serialiser::is_bool($Scalar);
}

=begin Internal:

=head2 _BooleansProcess()

decode boolean values leftover from JSON decoder to simple scalar values

    my $ProcessedJSON = $JSONObject->_BooleansProcess(
        JSON => $JSONData,
    );

=cut

sub _BooleansProcess {
    my ( $Self, %Param ) = @_;

    # convert scalars if needed
    if ( Cpanel::JSON::XS::is_bool( $Param{JSON} ) ) {
        $Param{JSON} = ( $Param{JSON} ? 1 : 0 );
    }

    # recurse into arrays, modify in place
    elsif ( ref $Param{JSON} eq 'ARRAY' ) {

        for my $Value ( @{ $Param{JSON} } ) {
            $Value = $Self->_BooleansProcess(
                JSON => $Value,
            );
        }
    }

    # recurse into hashes, modify in place
    elsif ( ref $Param{JSON} eq 'HASH' ) {

        for my $Value ( values %{ $Param{JSON} } ) {
            $Value = $Self->_BooleansProcess(
                JSON => $Value,
            );
        }
    }

    return $Param{JSON};
}

=head2 _StringifyScalarsProcess()

pass numbers as strings

    my $ProcessedJSON = $JSONObject->_StringifyScalarsProcess(
        Data => $Data,
    );

=cut

sub _StringifyScalarsProcess {
    my ( $Self, %Param ) = @_;

    # dont fiddle with booleans
    return $Param{Data} if Cpanel::JSON::XS::is_bool( $Param{Data} );

    # dont fiddle with undefined values
    return $Param{Data} unless defined $Param{Data};

    # recurse into arrays, modify in place
    if ( ref $Param{Data} eq 'ARRAY' ) {

        for my $Value ( @{ $Param{Data} } ) {
            $Value = $Self->_StringifyScalarsProcess(
                Data => $Value,
            );
        }

        return $Param{Data};
    }

    # recurse into hashes, modify in place
    if ( ref $Param{Data} eq 'HASH' ) {

        for my $Value ( values %{ $Param{Data} } ) {
            $Value = $Self->_StringifyScalarsProcess(
                Data => $Value,
            );
        }

        return $Param{Data};
    }

    # Force stringification of numbers.
    # See https://metacpan.org/pod/Cpanel::JSON::XS#simple-scalars
    return $Param{Data} . '';
}

=head2 _DeepCopySurrogateClean()

Internal helper to recursively traverse data structures and clean UTF-16 surrogates.
Surrogate pairs (U+D800-U+DBFF followed by U+DC00-U+DFFF) are combined into their
corresponding codepoint. Single surrogates are replaced with U+FFFD (replacement character).

=cut

sub _DeepCopySurrogateClean {
    my ( $Self, $Data ) = @_;

    return unless defined $Data;

    # Handle scalar strings
    if ( !ref $Data ) {
        my $CleanedString = $Data;

        # Combine surrogate pairs into proper characters
        # No special case for numbers needed as numbers are already stringified.
        $CleanedString =~ s{ ([\x{D800}-\x{DBFF}])([\x{DC00}-\x{DFFF}]) }{
            chr(0x10000 + ((ord($1) - 0xD800) << 10) + (ord($2) - 0xDC00))
        }gex;

        # Replace lone surrogates with U+FFFD
        $CleanedString =~ s/[\x{D800}-\x{DFFF}]/\x{FFFD}/g;

        return $CleanedString;
    }

    # Handle array references
    if ( ref $Data eq 'ARRAY' ) {
        return [ map { $Self->_DeepCopySurrogateClean($_) } $Data->@* ];
    }

    # Handle hash references
    if ( ref $Data eq 'HASH' ) {
        my %CleanedHash;
        for my $Key ( keys $Data->%* ) {
            $CleanedHash{$Key} = $Self->_DeepCopySurrogateClean( $Data->{$Key} );
        }

        return \%CleanedHash;
    }

    # For other references, return as-is
    return $Data;
}

=end Internal:

=cut

1;
