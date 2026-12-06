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

### 2.1. Meeting embed domains are no longer added automatically to the CSP

Meeting and live event pages no longer append the meeting embed URL to the `frame-src` directive of the Content Security Policy at request time. The meetings engine also no longer adds `player.twitch.tv` and `meet.jit.si` to the global `Decidim.content_security_policies_extra` configuration at boot. Both hosts are now part of the default `frame-src` directive, together with `'self'`, `www.youtube-nocookie.com` and `player.vimeo.com`.

Decidim rewrites the common YouTube URL forms (`watch?v=ID`, `/embed/ID`, `/live/ID` and `/shorts/ID`) to `https://www.youtube-nocookie.com/embed/ID`, so they keep working with the default policy.

For other services, or for URLs that Decidim does not rewrite (for example `https://www.youtube.com/@channel/live`), the iframe loads from the host written in the URL. Add that host to `frame-src` through `Decidim.content_security_policies_extra` in the initializer or through the organization's System panel, otherwise the browser blocks the embedded service.

The default hosts are appended before the organization settings, so the System panel can add sources but cannot remove the defaults.

You can read more about this change on PR [#18199](https://github.com/decidim/decidim/pull/18199).

### 2.2. [[TITLE OF THE ACTION]]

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
