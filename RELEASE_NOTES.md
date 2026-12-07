# Release Notes

NOTE: This is the draft for the releases notes. If you are an implementer or someone that is upgrading a Decidim installation, you need to follow
the instructions for all the patch releases in GitHub:

- <https://github.com/decidim/decidim/releases/tag/v0.31.0>
- <https://github.com/decidim/decidim/releases/tag/v0.31.1>
- <https://github.com/decidim/decidim/releases/tag/v0.31.2>
- <https://github.com/decidim/decidim/releases/tag/v0.31.3>
- <https://github.com/decidim/decidim/releases/tag/v0.31.4>
- <https://github.com/decidim/decidim/releases/tag/v0.31.5>
- <https://github.com/decidim/decidim/releases/tag/v0.31.6>
- <https://github.com/decidim/decidim/releases/tag/v0.31.7>
- <https://github.com/decidim/decidim/releases/tag/v0.31.8>
- <https://github.com/decidim/decidim/releases/tag/v0.31.9>

## 1. Upgrade notes

As usual, we recommend that you have a full backup, of the database, application code and static files.

### 1.1. Update your Gemfile

```ruby
gem "decidim", github: "decidim/decidim", branch: "release/0.31-stable"
gem "decidim-dev", github: "decidim/decidim", branch: "release/0.31-stable"
```

### 1.3. Run these commands

Note that there were several big updates in this version, most notably Rails and Shakapacker.

```console
bundle update decidim
bin/rails decidim:upgrade
bin/rails db:migrate
bin/rails data:migrate
```

### 1.4. Follow the steps and commands detailed in these notes

## 2. General notes

### 2.1. `DECIDIM_SYSTEM_ACCESSLIST_IPS` now works as an allow-list

`DECIDIM_SYSTEM_ACCESSLIST_IPS` (`Decidim.config.system_accesslist_ips`) is documented as the list of addresses allowed to access the `/system` area, but the `Rack::Attack` rule that implemented it was inverted: it blocked the requests from the addresses in the list and allowed all the others.

The rule now behaves as documented:

- When the list is empty, access to the system area is not restricted, as before.
- When the list has entries, only the addresses it contains — single IPs such as `1.2.3.4` or ranges such as `1.2.3.4/24` — can access the system area and its sub-paths. Any other address gets `403 Forbidden`.
- Requests from an address that cannot be read, and configured entries that are not valid addresses, are blocked instead of raising an error inside the middleware.
- The rule matches the system mount itself using `PATH_INFO`, so it also applies when the app is deployed under a subpath, and it no longer matches a public route that only contains a `system` segment.

What to check when upgrading: if `DECIDIM_SYSTEM_ACCESSLIST_IPS` is set in production, make sure it includes the addresses used by the administrators, by the proxy or load balancer that forwards the requests, and by any monitoring tool that checks the system area, as after this change those are the only addresses that can reach it. An installation that relied on the previous behavior — blocking some addresses while leaving the rest open — cannot keep that configuration, since the list is now the only way to grant access.

You can read more about this change on PR [#17933](https://github.com/decidim/decidim/pull/17933).

### 2.7. [[TITLE OF THE ACTION]]

You can read more about this change on PR [#XXXX](https://github.com/decidim/decidim/pull/XXXX).

## 3. One time actions

These are one time actions that need to be done after the code is updated in the production database.

### 3.1. [[TITLE OF THE ACTION]]

You can read more about this change on PR [#XXXX](https://github.com/decidim/decidim/pull/XXXX).

## 4. Scheduled tasks

Implementers need to configure these changes it in your scheduler task system in the production server. We give the examples
with `crontab`, although alternatively you could use `whenever` gem or the scheduled jobs of your hosting provider.

### 4.1. [[TITLE OF THE TASK]]

```bash
4 0 * * * cd /home/user/decidim_application && RAILS_ENV=production bundle exec rails decidim:TASK
```

You can read more about this change on PR [#XXXX](https://github.com/decidim/decidim/pull/XXXX).

## 5. Changes in APIs

### 5.1. [[TITLE OF THE CHANGE]]

In order to [[REASONING (e.g. improve the maintenance of the code base)]] we have changed...

If you have used code as such:

```ruby
# Explain the usage of the API as it was in the previous version
result = 1 + 1 if before
```

You need to change it to:

```ruby
# Explain the usage of the API as it is in the new version
result = 1 + 1 if after
```
