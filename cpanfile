# Do not change this file manually.
# Instead adapt bin/otobo.CheckModules.pl and call
#    ./bin/otobo.CheckModules.pl --cpanfile > cpanfile

# Required for compressed file generation (in perlcore).
requires 'Archive::Tar';

# Required for compressed file generation. Needed by Excel::Writer::XSLX, which is used in Kernel::System::CSV
requires 'Archive::Zip';

requires 'Date::Format';

requires 'DateTime', '>= 1.08';

requires 'Convert::BinHex';

# Adapt CGI.pm to the PSGI protocol
requires 'CGI::PSGI';

requires 'DBI';

# Sane persistent database connection
requires 'DBIx::Connector';

# (in perlcore)
requires 'Digest::SHA';

requires 'File::chmod';

requires 'HTTP::Tiny';

requires 'List::AllUtils';

# Required for SSL connections to web and mail servers
# Please consider updating to version 2.066 or higher: This version fixes email sending (bug#14357).
requires 'IO::Socket::SSL';

requires 'LWP::UserAgent';

# Required for random number generator.
requires 'Moo';

# clean up imported methodes
requires 'namespace::autoclean';

# Version 0.60 not supported: This version is broken and not useable! Please upgrade to a higher version.
requires 'Net::DNS', '!= 0.60';

# Required by Kernel/cpan-lib/Mail/Mailer/smtps.pm
requires 'Net::SMTP::SSL';

# Neater path manipulation and some utils
requires 'Path::Class';

# needed by Kernel/cpan-lib/Crypt/Random/Source.pm
requires 'Sub::Exporter';

# Template::Toolkit, the rendering engine of OTOBO.
requires 'Template::Toolkit';

# The fast data stash for Template::Toolkit.
requires 'Template::Stash::XS';

requires 'Text::CSV';

requires 'Text::Trim';

# Required for high resolution timestamps (in perlcore)
requires 'Time::HiRes';

requires 'Try::Tiny';

# for generating properly escaped URLs
requires 'URI';

# Required for XML processing.
requires 'XML::LibXML';

# Required for fast YAML processing.
requires 'YAML::XS';

# For internationalised sorting
requires 'Unicode::Collate';

# Perl Superglue for Web frameworks and Web Servers (PSGI toolkit)
requires 'Plack', '!= 1.0053';

# Set HTTP headers
requires 'Plack::Middleware::Header';

# Twist some HTTP variables so that the reverse proxy is transparent
requires 'Plack::Middleware::ReverseProxy';

# Support for readonly Perl variables
requires 'Const::Fast';


feature 'apache:mod_perl', 'Support for feature apache:mod_perl' => sub {
    # Improves Performance on Apache webservers dramatically.
    requires 'ModPerl::Util';

};

feature 'auth:openidconnect', 'Support for feature auth:openidconnect' => sub {
    # Required for authentication via OpenIDConnect.
    requires 'Crypt::JWT';

};

feature 'db:mysql', 'Support for database MySQL' => sub {
    # Required to connect to a MariaDB or MySQL database.
    # >= 4.00: just to have some minimum version, please use a more recent version
    # != 4.042: This version had encoding related issues. Version 4.043 was a rollback to 4.0.41
    # < 5.001: This version can't be installed with the MariaDB client library
    requires 'DBD::mysql', '>= 4.00, != 4.042, < 5.001';

};

feature 'db:odbc', 'Support for database access via ODBC' => sub {
    # Required to connect to a MS-SQL database.
    # Version 1.23 not supported: This version is broken and not useable! Please upgrade to a higher version.
    requires 'DBD::ODBC', '!= 1.23';

};

feature 'db:oracle', 'Support for database Oracle' => sub {
    # Required to connect to a Oracle database.
    requires 'DBD::Oracle';

};

feature 'db:postgresql', 'Support for database PostgreSQL' => sub {
    # Required to connect to a PostgreSQL database.
    requires 'DBD::Pg';

};

feature 'db:sqlite', 'Support for database SQLLite' => sub {
    # Required to connect to a SQLite database.
    requires 'DBD::SQLite';

};

feature 'devel:encoding', 'Modules for debugging encoding issues' => sub {
    # for deeply inspecting scalars, especially strings
    requires 'Data::Peek';

    # for deeply inspecting strings
    requires 'String::Dump';

};

feature 'devel:profiling', 'Modules for profiling Perl code' => sub {
    # for profiling Perl code
    requires 'Devel::NYTProf', '>= 6.12';

    # plack middleware for profiling a plack app like otobo.psgi
    requires 'Plack::Middleware::Profiler::NYTProf', '>= 0.17';

};

feature 'devel:test', 'Modules for running the test suite' => sub {
    # for deeply inspecting scalars, especially strings
    requires 'Data::Peek';

    # used by Kernel::System::UnitTest::Selenium
    requires 'Selenium::Remote::Driver', '>= 1.40';

    # a quick compile check
    requires 'Test::Compile';

    # check for strictures and warnings
    requires 'Test::Strict';

    # check whether the test script emits warnings
    requires 'Test::Warnings';

    # basic test functions
    requires 'Test2::Suite';

    # contains Test2::API which is used in Kernel::System::UnitTest::Driver, (in perlcore)
    requires 'Test::Simple';

    # testing PSGI apps and URLs
    requires 'Test2::Tools::HTTP';

    # bring explain() back to test scripts
    requires 'Test2::Tools::Explain';

};

feature 'div:bcrypt', 'Support for feature div:bcrypt' => sub {
    # For strong password hashing.
    requires 'Crypt::Eksblowfish::Bcrypt';

};

feature 'div:hanextra', 'Support for feature div:hanextra' => sub {
    # Required to handle mails with several Chinese character sets.
    requires 'Encode::HanExtra', '>= 0.23';

};

feature 'div:ldap', 'Support for feature div:ldap' => sub {
    # Required for directory authentication.
    requires 'Net::LDAP';

};

feature 'div:locallib', 'Support for feature div:locallib' => sub {
    # create and use a local lib/ for perl modules with PERL5LIB
    requires 'local::lib';

};

feature 'div:perl_core_modules', 'Support for feature div:perl_core_modules' => sub {
    # Core module. Version 3.17 fixes CVE-2026-40558
    requires 'Net::FTP', '>= 3.17';

    # Core module. Version 0.022 fixes CVE-2026-148636
    requires 'CPAN::Meta::YAML', '>= 0.022';

};

feature 'div:xmlparser', 'Support for feature div:xmlparser' => sub {
    # Recommended for XML processing.
    requires 'XML::Parser';

};

feature 'div:xslt', 'Support for feature div:xslt' => sub {
    # Required for Generic Interface XSLT mapping module.
    requires 'XML::LibXSLT';

};

feature 'div:zlib', 'Support for feature div:zlib' => sub {
    # create and use a local lib/ for perl modules with PERL5LIB
    requires 'Compress::Raw::Zlib';

};

feature 'gazelle', 'Required packages if you want to use Gazelle webserver' => sub {
    # High-performance preforking PSGI/Plack web server
    requires 'Gazelle';

    # Used when plackup is run with the -R option. This option restarts the server when files have changed.
    requires 'Linux::Inotify2';

};

feature 'mail:imap', 'Support for feature mail:imap' => sub {
    # Required for IMAP TLS connections.
    requires 'Mail::IMAPClient', '>= 3.22';

};

feature 'mail:ntlm', 'Support for feature mail:ntlm' => sub {
    # Required for NTLM authentication mechanism in IMAP connections.
    requires 'Authen::NTLM';

};

feature 'mail:sasl', 'Support for feature mail:sasl' => sub {
    # Required for MD5 authentication mechanisms in IMAP connections.
    requires 'Authen::SASL';

};

feature 'optional', 'Support for feature optional' => sub {
    # support for the REST requests to the S3 storage
    requires 'Mojolicious', '>= 9.22';

    # correct and fast JSON support, used by Mojo::JSON
    requires 'Cpanel::JSON::XS';

    # support for S3 using Mojo::UserAgent
    requires 'Mojolicious::Plugin::AWS';

    # Required to connect to a MariaDB or MySQL database.
    # >= 4.00: just to have some minimum version, please use a more recent version
    # != 4.042: This version had encoding related issues. Version 4.043 was a rollback to 4.0.41
    # < 5.001: This version can't be installed with the MariaDB client library
    requires 'DBD::mysql', '>= 4.00, != 4.042, < 5.001';

    # Required to connect to a MS-SQL database.
    # Version 1.23 not supported: This version is broken and not useable! Please upgrade to a higher version.
    requires 'DBD::ODBC', '!= 1.23';

    # Required to connect to a Oracle database.
    requires 'DBD::Oracle';

    # Required to connect to a PostgreSQL database.
    requires 'DBD::Pg';

    # Required to connect to a SQLite database.
    requires 'DBD::SQLite';

    # Improves Performance on Apache webservers dramatically.
    requires 'ModPerl::Util';

    # Required for IMAP TLS connections.
    requires 'Mail::IMAPClient', '>= 3.22';

    # Required for MD5 authentication mechanisms in IMAP connections.
    requires 'Authen::SASL';

    # Required for NTLM authentication mechanism in IMAP connections.
    requires 'Authen::NTLM';

    # Recommended for faster AJAX/JavaScript handling.
    requires 'JSON::XS';

    # Recommended for faster CSV handling.
    requires 'Text::CSV_XS';

    # For usage with Redis Cache Server.
    requires 'Redis';

    # Recommended for usage with Redis Cache Server. (it`s compatible with `Redis`, but **~2x faster**)
    requires 'Redis::Fast';

    # High-performance preforking PSGI/Plack web server
    requires 'Gazelle';

    # Used when plackup is run with the -R option. This option restarts the server when files have changed.
    requires 'Linux::Inotify2';

    # Required for authentication via OpenIDConnect.
    requires 'Crypt::JWT';

    # Required to handle mails with several Chinese character sets.
    requires 'Encode::HanExtra', '>= 0.23';

    # Required for directory authentication.
    requires 'Net::LDAP';

    # create and use a local lib/ for perl modules with PERL5LIB
    requires 'local::lib';

    # create and use a local lib/ for perl modules with PERL5LIB
    requires 'Compress::Raw::Zlib';

    # For strong password hashing.
    requires 'Crypt::Eksblowfish::Bcrypt';

    # Required for Generic Interface XSLT mapping module.
    requires 'XML::LibXSLT';

    # Recommended for XML processing.
    requires 'XML::Parser';

    # Core module. Version 3.17 fixes CVE-2026-40558
    requires 'Net::FTP', '>= 3.17';

    # Core module. Version 0.022 fixes CVE-2026-148636
    requires 'CPAN::Meta::YAML', '>= 0.022';

    # for deeply inspecting scalars, especially strings
    requires 'Data::Peek';

    # for deeply inspecting strings
    requires 'String::Dump';

    # used by Kernel::System::UnitTest::Selenium
    requires 'Selenium::Remote::Driver', '>= 1.40';

    # a quick compile check
    requires 'Test::Compile';

    # check for strictures and warnings
    requires 'Test::Strict';

    # check whether the test script emits warnings
    requires 'Test::Warnings';

    # basic test functions
    requires 'Test2::Suite';

    # contains Test2::API which is used in Kernel::System::UnitTest::Driver, (in perlcore)
    requires 'Test::Simple';

    # testing PSGI apps and URLs
    requires 'Test2::Tools::HTTP';

    # bring explain() back to test scripts
    requires 'Test2::Tools::Explain';

    # for profiling Perl code
    requires 'Devel::NYTProf', '>= 6.12';

    # plack middleware for profiling a plack app like otobo.psgi
    requires 'Plack::Middleware::Profiler::NYTProf', '>= 0.17';

};

feature 'performance:csv', 'Support for feature performance:csv' => sub {
    # Recommended for faster CSV handling.
    requires 'Text::CSV_XS';

};

feature 'performance:json', 'Fast JSON handling' => sub {
    # Recommended for faster AJAX/JavaScript handling.
    requires 'JSON::XS';

};

feature 'performance:redis', 'Modules for running with Redis Cache Server' => sub {
    # For usage with Redis Cache Server.
    requires 'Redis';

    # Recommended for usage with Redis Cache Server. (it`s compatible with `Redis`, but **~2x faster**)
    requires 'Redis::Fast';

};

feature 'storage:s3', 'AWS S3 compatible storage' => sub {
    # support for the REST requests to the S3 storage
    requires 'Mojolicious', '>= 9.22';

    # correct and fast JSON support, used by Mojo::JSON
    requires 'Cpanel::JSON::XS';

    # support for S3 using Mojo::UserAgent
    requires 'Mojolicious::Plugin::AWS';

};
