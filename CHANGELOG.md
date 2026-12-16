# Changelog

## [Unreleased](https://github.com/decidim/decidim/tree/HEAD)

### Fixed

- **decidim-api**: Validate the `operations` and `map` fields of a multipart request and refuse a mapped path which does not resolve to an upload variable, instead of raising an exception or assigning the file to a field of another type.
- **decidim-core**: Filter the `key` parameter in the request log, which the `:_key` entry does not match, and mask the value of a multipart file part, whose name is the part index and whose value carries the client-controlled filename.
- **decidim-core**, **decidim-proposals**: Skip badge scoring for a model which cannot earn a badge (`Decidim::Gamification.scoreable?`), so a machine account such as the API user no longer raises inside the transaction of the command which created the record.
- **decidim-core**: Give the private download token an expiry (24 hours by default, `DECIDIM_PRIVATE_DOWNLOAD_TOKEN_TTL` in seconds) so a capability which stays in a log line, an email, or a browser history does not remain valid for as long as the record exists.
- **decidim-core**: Preload the file attachment and the blob when the API resolves a list of attachments, so a list with several rows costs one query per table instead of one query per row and is not refused as an N+1 by Bullet.
- **decidim-api**: Check the blocked accounts in the API base controller, so a blocked participant or a blocked machine account is refused before the operation runs with the JSON error, instead of reaching the operation with a credential the website refuses.
- **decidim-core**: Write the audit trail for a file uploaded through the API, referencing the blob rather than the client filename, so the only file operation which stored a record without an audit trail now has one.
- **decidim-core**: Report an empty `key` in the attachment collection input as an empty key. The missing-value check treated an empty string as a missing key, so the message for an empty key was unreachable through the API.

...

...

## Previous versions

Please check [0.32-stable](https://github.com/decidim/decidim/blob/release/0.32-stable/CHANGELOG.md) for previous changes.
