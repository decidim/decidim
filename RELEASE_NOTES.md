# Release Notes

## 1. Upgrade notes

NOTE: This is the draft for the releases notes. If you are an implementer or someone that is upgrading a Decidim installation, we recommend
checking out the last version of this document in the [GitHub page for the releases of this branch](https://github.com/decidim/decidim/releases/).

As usual, we recommend that you have a full backup, of the database, application code and static files.

To update, follow these steps:

### 1.1. Update your ruby version

If you're using rbenv, this is done with the following commands:

```console
rbenv install 3.x.x
rbenv local 3.x.x
```

You may need to change your `.ruby-version` file too.

If not, you need to adapt it to your environment, for instance by changing the decidim docker image to use ruby:3.x.x.

### 1.2. Update your Gemfile

```ruby
gem "decidim", github: "decidim/decidim"
gem "decidim-dev", github: "decidim/decidim"
```

### 1.3. Run these commands

```console
bundle update decidim
bin/rails decidim:upgrade
bin/rails db:migrate
bin/rails data:migrate
```

### 1.4. Follow the steps and commands detailed in these notes

## 2. General notes

### 2.1. Unconfirmed and managed participants are now hidden by default

Participants that have not confirmed their account or accepted the terms of service of the website and managed participants are now hidden by default. This means that these profiles do not appear publicly on the website before the participant has accepted the terms of service. It is assumed that the consent to publish the participant's personal details on the website is mandated by the terms of service.

The profiles will be considered hidden by default and visible after the participant has accepted the terms of service or after a managed participant account is elevated to a regular participant account. The details of the hidden profiles are not displayed on the website and the API.

This change is based on the GDPR regulation:

> [...] In particular, such measures shall ensure that by default personal data are not made accessible without the individual’s intervention to an indefinite number of natural persons.
>
> GDPR Art. 25 (2)

You can read more about this change on PR [#11036](https://github.com/decidim/decidim/pull/11036).

### 2.2. Sidekiq configuration overwrite

As we are doing changes in the default sidekiq.yml configuration and we want to do them automatically, this file will be overwritten during the upgrade process (on the `bin/rails decidim:upgrade` command).

If you have queues or any configuration particular to your environment that you do not want to get overwritten, you can do so by calling another configuration file on the sidekiq daemon call. For instance:

```bash
sidekiq -C config/sidekiq.yml -C config/sidekiq.local.yml
```

You can read more about this change on PR [#17596](https://github.com/decidim/decidim/pull/17596).

### 2.3. Verification code security hardening

The verification code confirmation flow has been enhanced with multiple security improvements. Failed attempt tracking has been moved from client-side session to server-side database storage, with three layers of protection:

1. **Server-side failed attempt tracking**: Failed attempts are now tracked in the database with automatic lockout after 5 failed attempts (configurable via `DECIDIM_VERIFICATION_MAX_FAILED_ATTEMPTS`) and automatic unlock after 30 minutes (configurable via `DECIDIM_VERIFICATION_UNLOCK_IN`).

2. **Code expiration**: SMS verification codes now expire after 10 minutes (configurable via `DECIDIM_VERIFICATION_CODE_EXPIRY_MINUTES`), reducing the window of opportunity for unauthorized access.

3. **HTTP-level rate limiting**: Rack::Attack now throttles verification confirmation endpoints to 10 requests per minute per IP.

Server-side failed attempt tracking applies to all verification handlers (SMS, postal letter, ID documents, CSV census). Code expiration applies only to SMS verification. HTTP-level rate limiting applies only to SMS and postal letter authorization paths.

We strongly recommend that implementers review any custom authorization handlers for code that may still rely on the old session-based attempt tracking patterns, which have been replaced by the new server-side mechanism.

You can read more about this change on PR [#17639](https://github.com/decidim/decidim/pull/17639).

### 2.4. Bullet initializer defaults changed

The generated Bullet initializer (`config/initializers/bullet.rb`, only created when the app is generated with the `--profiling` option) changed its defaults:

- `Bullet.enable` is now set to `Rails.env.local?` instead of `true`, so Bullet only runs on development and test environments. Bullet errors no longer affect production or staging environments.
- `Bullet.raise = true` was added, which means that detected queries raise errors instead of only logging warnings.
- Three new settings can now be controlled with environment variables:

| Environment variable           | Default  | Setting                             |
|--------------------------------|----------|-------------------------------------|
| `DECIDIM_BULLET_N_PLUS_ONE`    | enabled  | `Bullet.n_plus_one_query_enable`    |
| `DECIDIM_BULLET_UNUSED_EAGER`  | disabled | `Bullet.unused_eager_loading_enable`|
| `DECIDIM_BULLET_COUNTER_CACHE` | enabled  | `Bullet.counter_cache_enable`       |

Any of these variables can be disabled by setting it to `0`, `false` or `no`. Note that `DECIDIM_BULLET_UNUSED_EAGER` is disabled by default, as it can trigger false positives on pages with a single result.

This initializer is not overwritten automatically during the upgrade (`bin/rails decidim:upgrade` does not touch it). If your app was generated with the `--profiling` option and you have a custom `config/initializers/bullet.rb`, review it and update it manually to match the [new template](https://github.com/decidim/decidim/blob/develop/decidim-generators/lib/decidim/generators/app_templates/bullet_initializer.rb) if you want to keep the same behavior as newly generated applications.

You can read more about this change on PR [#17160](https://github.com/decidim/decidim/pull/17160).

### 2.5. Personal URL field removed from participant profiles

The personal URL field has been removed from participant profiles and the account settings form. This field was being widely used to publish spam links on the platform, so participants can no longer add or edit it, and it is no longer displayed on public profiles. The field has also been removed from the API.

Existing values stored in the database are no longer displayed. This field will get removed from the database on v0.34.0.

This change is part of the work to reduce profile spam tracked in issue [#17955](https://github.com/decidim/decidim/issues/17955).

### 2.6. `DECIDIM_SYSTEM_ACCESSLIST_IPS` now works as an allow-list

`DECIDIM_SYSTEM_ACCESSLIST_IPS` (`Decidim.config.system_accesslist_ips`) is documented as the list of addresses allowed to access the `/system` area, but the `Rack::Attack` rule that implemented it was inverted: it blocked the requests from the addresses in the list and allowed all the others.

The rule now behaves as documented:

- When the list is empty, access to the system area is not restricted, as before.
- When the list has entries, only the addresses it contains — single IPs such as `1.2.3.4` or ranges such as `1.2.3.4/24` — can access the system area and its sub-paths. Any other address gets `403 Forbidden`.
- Requests from an address that cannot be read, and configured entries that are not valid addresses, are blocked instead of raising an error inside the middleware.
- The rule matches the system mount itself using `PATH_INFO`, so it also applies when the app is deployed under a subpath, and it no longer matches a public route that only contains a `system` segment.

What to check when upgrading: if `DECIDIM_SYSTEM_ACCESSLIST_IPS` is set in production, make sure it includes the addresses used by the administrators, by the proxy or load balancer that forwards the requests, and by any monitoring tool that checks the system area, as after this change those are the only addresses that can reach it. An installation that relied on the previous behavior — blocking some addresses while leaving the rest open — cannot keep that configuration, since the list is now the only way to grant access.

You can read more about this change on PR [#17933](https://github.com/decidim/decidim/pull/17933).

### 2.7. Collaborative texts no longer render media or embedded content

Collaborative text documents and suggestion previews are now sanitized with `Decidim::UserInputScrubber`. As a consequence, collaborative texts only support text formatting: images, videos, audio and embedded content (including iframes) are no longer rendered in document bodies or in suggestion previews.

Suggestions store the identifiers of the first-level document nodes they affect. Because media elements are no longer rendered, the nodes that follow a top-level media element can be renumbered. Existing pending suggestions on documents that contain images, videos, audio or embedded content may therefore no longer match the document. Decidim now records the render format of each suggestion in a new nullable `render_format` column. Suggestions created before this change have no recorded format: they are only considered applicable when the first-level structure of their document did not change. Suggestions on documents whose first-level structure changed are marked as not applicable even when their text still matches the rendered document, because their stored identifiers may point to a different node with identical text. Suggestions whose replacement contains only unsupported content are also marked as not applicable. This breakage is an accepted trade-off of the security hardening. After upgrading, implementers should review the pending suggestions of the affected collaborative text documents and ask participants to recreate the ones that are no longer applicable. New suggestions created after the upgrade, and suggestions on documents without top-level media elements, are not affected. Suggestions submitted from a page rendered with an older format are rejected, and the participant is asked to reload the page.

You can read more about this change on PR [#18225](https://github.com/decidim/decidim/pull/18225).

### 2.8. Meeting embed domains are no longer added automatically to the CSP

Meeting and live event pages no longer append the meeting embed URL to the `frame-src` directive of the Content Security Policy at request time. The meetings engine also no longer adds `player.twitch.tv` and `meet.jit.si` to the global `Decidim.content_security_policies_extra` configuration at boot. Both hosts are now part of the default `frame-src` directive, together with `'self'`, `www.youtube-nocookie.com` and `player.vimeo.com`.

Decidim rewrites the common YouTube URL forms (`watch?v=ID`, `/embed/ID`, `/live/ID` and `/shorts/ID`) to `https://www.youtube-nocookie.com/embed/ID`, so they keep working with the default policy.

For other services, or for URLs that Decidim does not rewrite (for example `https://www.youtube.com/@channel/live`), the iframe loads from the host written in the URL. Add that host to `frame-src` through `Decidim.content_security_policies_extra` in the initializer or through the organization's System panel, otherwise the browser blocks the embedded service.

The default hosts are appended before the organization settings, so the System panel can add sources but cannot remove the defaults.

You can read more about this change on PR [#18199](https://github.com/decidim/decidim/pull/18199).

### 2.8. Sessions are stored to database

As of this release, the user sessions are stored in the database, for improved security.

Existing sessions end after the upgrade, so all signed-in participants and admins must log in again. This only applies to applications that adopt the default store: if your application already configured its own session store, it keeps it (see the note below) and its existing sessions are not affected.

There is a new cron job that you need to set, in order to clean obsolete values.

```console
rake db:sessions:trim
```

Additionally, you can set `SESSION_DAYS_TRIM_THRESHOLD` to purge expired sessions (e.g., when a user closes the browser without logging out).
The task selects the sessions by the time since their last update, not by their expiry time, so an expired session can remain in the database for longer than the configured threshold.
The task uses 30 days when this variable is not set, so the cron example below sets it to 3 days. This setting is independent of `DECIDIM_EXPIRE_SESSION_AFTER`, but it should typically be greater than the session expiry to avoid removing still-valid sessions.

If your application already configures a session store, Decidim keeps that configuration. For `cookie_store`, the database session cleanup and revocation do not apply; review your custom configuration and remove it if you want to adopt the new default.

You can read more about this change on PR [#17611](https://github.com/decidim/decidim/pull/17611).

### 2.9. [[TITLE OF THE ACTION]]

You can read more about this change on PR [#XXXX](https://github.com/decidim/decidim/pull/XXXX).

### 2.7. Proposal states renamed to proposal statuses

Proposals now use "status"/"statuses" instead of "state"/"states".

The migration renames the `decidim_proposals_proposal_states` table and the proposal `decidim_proposals_proposal_state_id`/`state_published_at` columns to status equivalents, and updates PaperTrail/action logs. Update custom code from `ProposalState`/`proposal_state`/`assign_state` to `ProposalStatus`/`proposal_status`/`assign_status`. In GraphQL, proposal `state` and `proposalState` become `status` and `proposalStatus`; amendment `state` is unchanged.

Existing proposal answer templates are migrated automatically by the `RenameProposalAnswerTemplateFieldValues` migration.

You can read more about this change on PR [#17995](https://github.com/decidim/decidim/pull/17995).

### 2.8. [[TITLE OF THE ACTION]]

You can read more about this change on PR [#XXXX](https://github.com/decidim/decidim/pull/XXXX).

## 3. One time actions

These are one time actions that need to be done after the code is updated in the production database.

### 3.1. New Active Storage Sidekiq queue

Active Storage jobs now run in the dedicated Sidekiq queue `active_storage` to avoid blocking the default queue.
Please add this queue to your `config/sidekiq.yml` and ensure at least one Sidekiq process is consuming it.

You can read more about this change on PR [#17520](https://github.com/decidim/decidim/pull/17520).

### 3.2. [[TITLE OF THE ACTION]]

You can read more about this change on PR [#XXXX](https://github.com/decidim/decidim/pull/XXXX).

## 4. Scheduled tasks

Implementers need to configure these changes it in your scheduler task system in the production server. We give the examples
with `crontab`, although alternatively you could use `whenever` gem or the scheduled jobs of your hosting provider.

### 4.1. Remove obsolete sessions

```bash
# Remove obsolete sessions
0 3 * * * cd /home/user/decidim_application && RAILS_ENV=production SESSION_DAYS_TRIM_THRESHOLD=3 bundle exec rake db:sessions:trim
```

You can read more about this change on PR [#17611](https://github.com/decidim/decidim/pull/17611).

### 4.2. Remove unattached blobs

Back in [#11851](https://github.com/decidim/decidim/pull/11851) we have added as a migration step a rake task aimed to clean up the unattached blobs (`decidim:upgrade:attachments_cleanup`)
We add this as a permanent cron task, so that we can handle better the failed downloads or abandoned file uploads.

```bash
# Delete unattached upload blobs
0 * * * * cd /home/user/decidim_application && RAILS_ENV=production bundle exec rake decidim:attachments_cleanup
```

By default, the task deletes unattached blobs older than 60 minutes. This window is intentional, as we want to remove abandoned or potentially dangerous uploads as soon as possible. Note that files uploaded in a form that is still open (not yet submitted) are also unattached, so submissions done after the cleanup window may lose that file. Keep in mind that 60 minutes is only the earliest time a blob becomes eligible for deletion: the cron above runs hourly and the task queues deletions with `purge_later`, so files are usually removed some time after the window, not exactly at the 60-minute mark. If needed, the window can be configured with the `clean_up_unattached_blobs_after_in_minutes` argument, e.g. `bundle exec rake decidim:attachments_cleanup[1440]` keeps unattached blobs for at least 24 hours.

You can read more about this change on PR [#17790](https://github.com/decidim/decidim/pull/17790).

### 4.3. [[TITLE OF THE TASK]]

```bash
4 0 * * * cd /home/user/decidim_application && RAILS_ENV=production bundle exec rails decidim:TASK
```

You can read more about this change on PR [#XXXX](https://github.com/decidim/decidim/pull/XXXX).

## 5. Changes in APIs

### 5.1. `initFoundation` Javascript function has been removed

In order to fully remove Foundation CSS, we need to remove any dependency to Foundation-Sites. In the latest releases we started to rely more on Stimulus controllers and plain Javascript.

If you are a developer or implementer, and you are upgrading your module or application, make sure that you do not have `foundation-sites` related code.

You can read more about this change on PR [#16889](https://github.com/decidim/decidim/pull/16889).

### 5.2. Participatory process 'steps' for 'phases'

In order to unify the terminology used across the platform, what used to be called "steps" in the context of participatory process are now called "phases" everywhere. .

This affects the public API of the `decidim-participatory_processes` module and every component that stores per-step settings:

- The `Decidim::ParticipatoryProcessStep` model is now `Decidim::ParticipatoryProcessPhase`.
- The `allows_steps?` method is now `allows_phases?` (and `has_steps?` is now `has_phases?`), and `active_step` is now `active_phase`.
- Component manifests declare per-phase settings with `settings(:phase)` instead of `settings(:step)`.
- The component settings JSON keys `steps` and `default_step` are now `phases` and `default_phase`. This is handled automatically by the data migration when running `bin/rails data:migrate`.
- The `decidim_participatory_process_steps` database table is renamed to `decidim_participatory_process_phases`, handled by `bin/rails db:migrate`.
- The scheduled rake task `decidim_participatory_processes:change_active_step` is renamed to `decidim_participatory_processes:change_active_phase`. The old name is kept as a deprecated alias, but you should update your scheduler configuration.
- Jobs queued before the upgrade still reference the old class names. Drain the `events` and `mailers` queues before stopping Sidekiq for the upgrade, and restart Sidekiq only after running `bin/rails db:migrate` and `bin/rails data:migrate`.

You can read more about this change on PR [#17781](https://github.com/decidim/decidim/pull/17781).

### 5.3. Map marker popups no longer use jQuery Templates

The popup of the map markers is now built from a plain `<template>` element and the `jquery-tmpl` library has been removed. The `${...}`, `{{each}}` and `{{html}}` tags are not processed anymore.

If you have your own popup template (the `popup_template_id` option of `dynamic_map_for`, or an override of the `decidim/map` cell template), it has to be a `<template>` element and the elements to be filled are marked with these attributes instead:

```erb
<template id="marker-popup">
  <a data-popup-link>
    <h3 data-popup-title></h3>
    <div data-popup-items></div>
  </a>
</template>
```

The text of the items is now rendered as HTML, as the proposal status label needs it. The `decidim/map` cell escapes it unless it is HTML safe. If the `items_for_map` method of your metadata cell calls `html_safe` on the text, as the cells of Decidim used to do, remove that call unless the text is HTML that you trust. If you pass the markers to the map yourself, without the `decidim/map` cell, escape the text of their items.

You can read more about this change on PR [#18330](https://github.com/decidim/decidim/pull/18330).

### 5.4. [[TITLE OF THE CHANGE]]
