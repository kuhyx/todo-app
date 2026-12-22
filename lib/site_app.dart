/// Whether this is the public browser build at kuhy.duckdns.org/apps/todo/.
///
/// That build has no backend: notes and attachments stay in the visitor's own
/// browser, and there is no desktop wrapper, no sync and no error reporting.
/// Set by `scripts/build_site_app.sh`. A const, so the compiler drops what the
/// build cannot use, private URLs included.
library;

/// True only in the public browser build.
const bool siteApp = bool.fromEnvironment('SITE_APP');

/// `createdBy` of a note typed into the app. A visitor is nobody by name.
const String? kHumanAuthor = siteApp ? null : 'kuhy';
