# Changelog

## [Unreleased](https://github.com/decidim/decidim/tree/HEAD)

### Fixed

- **decidim-api**: Validate the `operations` and `map` fields of a multipart request and refuse a mapped path which does not resolve to an upload variable, instead of raising an exception or assigning the file to a field of another type.
- **decidim-core**: Filter the `key` parameter in the request log, which the `:_key` entry does not match, and mask the value of a multipart file part, whose name is the part index and whose value carries the client-controlled filename.

...

...

## Previous versions

Please check [0.32-stable](https://github.com/decidim/decidim/blob/release/0.32-stable/CHANGELOG.md) for previous changes.
