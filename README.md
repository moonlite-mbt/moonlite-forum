# MoonLite Forum

A community forum modelled on [Discourse](https://www.discourse.org), built end
to end with the MoonLite framework for MoonBit. The server is a single native
binary: server rendered pages, a cookie session store, CSRF protected forms,
SQLite persistence and a small moderation workflow.

Source: [github.com/moonlite-mbt/moonlite-forum](https://github.com/moonlite-mbt/moonlite-forum)

## Quick start

```bash
git clone https://github.com/moonlite-mbt/moonlite-forum.git
cd moonlite-forum
```

The project depends on the published framework (`laplaceliu/moonlite@0.2.3` from
mooncakes), so a fresh clone builds on its own — no sibling checkout of the
framework and no `moon.work` workspace is needed.

```bash
moon check               # type check
moon test                # 82 end to end tests
moon run app/main        # http://127.0.0.1:3000
```

### Working with the MoonLite CLI

```bash
curl -fsSL https://raw.githubusercontent.com/moonlite-mbt/moonlite/main/scripts/install.sh | bash
```

```bash
moonlite build                                            # native build
moonlite dev --server=_build/native/debug/build/app/main/main.exe
moonlite schema:check                                     # migrations vs db/schema.sql
moonlite schema:pull --url=sqlite:db/forum.db             # refresh the schema snapshot
moonlite verify                                           # check + test + guardrail lint
```

`moonlite dev` watches `app`, `config` and `db`, rebuilds on change and restarts
the server. `moonlite verify` chains `moon check`, `moon test` and the guardrail
linter; it passes here. The linter works line by line, so a hit is a pointer to
review rather than a proven defect.

In development the first boot migrates the database (`db/forum.db`, or
`DATABASE_URL`) and seeds three accounts and five topics:

| Account | Email | Role | Password |
| :--- | :--- | :--- | :--- |
| `admin` | `admin@forum.local` | administrator | `moonlite-demo` |
| `ruby` | `ruby@forum.local` | moderator | `moonlite-demo` |
| `moon` | `moon@forum.local` | member | `moonlite-demo` |

`MOONLITE_DEMO_PASSWORD` overrides the seeded password. `MOONLITE_PORT` moves
the listener and `MOONLITE_BASE_URL` is used in outgoing email links. Setting
`SMTP_HOST` (plus `SMTP_PORT`, `SMTP_USERNAME`, `SMTP_PASSWORD`,
`SMTP_SECURITY=tls|starttls|plain`) switches the email log from queued to real
delivery.

`MOONLITE_ENV=production` changes the bootstrap: `MOONLITE_SECRET_KEY_BASE` is
required (at least 32 bytes — the development fallback in `app/main` is public
and the process aborts without it), and the demo fixtures above are never
seeded. On an empty database the first boot creates a single administrator from
`MOONLITE_ADMIN_EMAIL` and `MOONLITE_ADMIN_PASSWORD` (`MOONLITE_ADMIN_USERNAME`
defaults to `admin`, `MOONLITE_ADMIN_NAME` to the username), the equivalent of
Discourse's `rake admin:create`. Missing or too short credentials make the
process print what is missing and exit, so a production deployment never carries
the well known `moonlite-demo` password.

### PostgreSQL

`DATABASE_URL=postgres://user:pass@host/db` moves every layer to PostgreSQL:
`Forum::open` replays `db/migrations/postgres` instead of the SQLite set, the
repository compiles `$n` placeholders, and `db/schema.postgres.sql` is the
matching schema snapshot.

```bash
moonlite migrate      --url=postgres://moonlite:moonlite@127.0.0.1:5432/forum
moonlite schema:check --schema=db/schema.postgres.sql --url=postgres://...
moonlite schema:pull  --url=postgres://... --out=db/schema.postgres.sql
```

The hand written SQL stays dialect neutral: statements use `?` placeholders and
booleans are written as `TRUE`/`FALSE`, both of which SQLite and PostgreSQL
accept. Instants are stored as `TIMESTAMP` while the models keep UTC
microseconds, so `Int64` arithmetic on `now_micros` keeps working.

> This needs `laplaceliu/moonlite` 0.2.1 or newer, the release that rewrites `?`
> into `$n` for PostgreSQL. On 0.2.0 the statements reach the server unchanged.

## What is implemented

| Area | Behaviour |
| :--- | :--- |
| Accounts | Signup with username/email/password validation, invite-only gate, login by username/email, TOTP two-factor authentication (`/preferences/security`, `/login/2fa`), all-device session revocation (`/preferences/logout-all`), logout, bcrypt hashing, throttled presence, password reset by email token, invite codes, editable profile with uploaded avatar & badge/group-backed custom titles |
| Categories | Colour coded categories with descriptions, ordering, per-category topic templates (auto-filled in composer), per-user watch levels (Watching / Tracking / Muted), topic and post counters, admin CRUD, category pages |
| Topics | Latest / Top / New / Unread / category listings (`?status=solved|unsolved`) with muted category/tag filtering, global vs category-only pin ordering (`pin_globally` / `pin_category`), pagination, read tracking with unread badges, timeline scrubber with `?post=N` jump, bookmark notes & timed reminders, accepted answers, watch levels, pin/close/archive/delete moderation, topic merge, configurable minimum trust levels |
| Posts | Markdown composers with Insert Poll builder, built-in polls (single/multiple choice, public/anonymous voters, auto/manual close), Discourse Markdown extensions (`[details]`, `[spoiler]`, tables, task lists) + code block copy, replies with quotes, inline parent preview and reply drawers, permalink share popovers, likes, multi-emoji reactions (❤️ 👍 🎉 😄 🤔 🚀), solved answers, revision history, soft deletion, move to another topic, per post flags |
| Discovery | Advanced Discourse-style search (`in:title`, `category:`, `#tag`, `@author`, `status:`, `before:`/`after:`, quoted phrases, sorting, XSS-safe highlights, strict PM/hidden category/whisper ACL isolation), visibility-filtered autocomplete, tag pages with watch controls and a tag directory |
| Notifications | Reply, quote, `@user` and `@group` mention, watching category/tag alerts (ACL checked & deduplicated), like, reaction, accepted solution, due bookmark reminder, flag and badge notifications, unread badge, inbox, mark read, live SSE stream |
| Email | Notification email logged per recipient, SMTP delivery when SMTP_HOST is set, daily and weekly digests, staff email log at /admin/emails |
| Moderation | Persistent Site Settings center (`/admin/settings` with login-required mode, invite-only gate, default locale, trust thresholds, max upload size), flag reasons, review queue with agree/disagree, reviewer audit fields, staff role toggles, silences and suspensions with deadlines, watched words, muted users, staff action log |
| Views | Server rendered pages with a two column layout, responsive CSS, flash messages, CSRF fields, RFC 9457 errors, complete English and Simplified Chinese UI with configurable site default locale and language switcher |
| Community | Member directory with periods and ordering (`solutions`), user activity Summary pages (`/u/:username/summary` with top replies/topics/interactions/categories & strict visibility isolation), groups with visibility and membership, gold/silver/bronze badges with automatic (`First Solution` / `Problem Solver`) and staff grants, trust levels with progress, hover profile cards |
| Messages | Private messages with participant access control, inbox with unread state, hidden from public listings and search, administrators can audit |
| Uploads | Composer image & user avatar uploads (png/jpeg/gif/webp, configurable KB limit) parsed from multipart, stored under `data/uploads`, served immutably and embedded as Markdown or `<img class="avatar-img">` |
| Composer | Plain-text Write tab with autosaved drafts, server rendered live preview, search suggestions, @mentions, automatic category topic template filling |
| Conversations | Staff topic splitting with a link back to the source, participant lists on topic pages, and a staff-wide private message inbox |
| Automation | Staff can schedule automatic topic close timers (1–8760 hours) with cancel support; due timers fire on the next page visit, close the topic and record a staff log entry |
| Collaboration | Wiki posts editable above configurable trust level (`min_trust_to_edit_wiki`), with revision history; staff whispers (post type 4) visible only to staff |
| Front end | moonlight theme (full template port in `app/assets/styles/moonlight.css`), reusable component kits in `shared/views/component_ui.mbt` and `shared/views/component_moonlight.mbt` used across all views, light/dark mode, notification bell with polling, hover cards, keyboard shortcuts, infinite scrolling, progressive enhancement without a build step |
| API | Full read/write JSON REST API (`/api/v1/*`) supporting category, topic, post, like/reaction and user CRUD with `read`/`write` bearer API key scopes, category/PM visibility ACLs, rate limiting and RFC 9457 `application/problem+json` error responses; plus outgoing Webhooks (`/admin/webhooks`) with HMAC-SHA256 signatures, delivery logs and retries |

## Internationalization

All UI copy, flash messages, validation errors, notification summaries and email text live in
`config/locales/en.json` and `config/locales/zh-CN.json`. Running `moonlite generate` writes
`gen/i18n_keys.mbt`, which contains a typed `I18nKey` enum plus an `en_messages()` and
`zh_cn_messages()` table. Views call `frame.t_key(@gen.I18nKey::...)` and handlers call
`t_req_key(...)` / `t_args_req_key(...)`; a misspelled key is a compile error. `moonlite verify`
also checks that every locale covers the reference keys (`ML-I18N-001/002`).

`app/server/i18n.mbt` resolves the locale from `?lang=`, the `ml-locale` cookie and
`Accept-Language`. To add a language, add a JSON file under `config/locales/`, run
`moonlite generate`, and load its generated message table in `i18n_for()`.

The navbar has a language switcher linked to `/locale/:lang`, which sets the cookie and returns to
the latest listing. The document `lang` attribute and RSS `<language>` follow the active locale.

## Routes

```
Listings   GET /  /latest  /top  /new  /unread  /categories  /c/:slug (?status=solved|unsolved)
           POST /c/:slug/watch                category watch/track/mute preference
           GET /my/bookmarks  /my/likes      GET /locale/:lang (switch the UI language)

Topics     GET /t/new  POST /t
           GET /t/:slug/:id                   topic detail (?page=N, ?post=N, ?quote=N)
           POST /t/:slug/:id/posts            reply (optionally quoting a post number)
           POST /t/:slug/:id/posts/:post_id/like
           POST /t/:slug/:id/posts/:post_id/react
           POST|DELETE /t/:slug/:id/posts/:post_id/accept
           GET /t/:slug/:id/posts/:post_number/replies.json
           GET /t/:slug/:id/posts/:post_number/summary.json
           POST /t/:slug/:id/bookmark  /watch  /moderate  /flag
           POST /t/:slug/:id/merge            merge another topic into this one
           POST /t/:slug/:id/split            split posts from a number into a new topic
           POST /t/:slug/:id/timer            schedule or cancel auto-close

Posts      GET /posts/:post_id/edit  /posts/:post_id/revisions
           PATCH|DELETE /posts/:post_id
           POST /posts/:post_id/flag  /posts/:post_id/move
           POST /posts/:post_id/wiki          toggle wiki (collaborative editing)

Polls      POST /polls/:poll_id/vote        cast or update poll vote
           POST /polls/:poll_id/toggle      close or reopen a poll

Accounts   GET /signup  POST /users      GET /login  POST /login  DELETE /logout
           GET|POST /login/2fa            TOTP two-factor login verification
           GET|POST /forgot-password     GET|POST /reset-password/:token
           GET /invites/:code             sign up with an invite code
           GET|PATCH /preferences         GET|PATCH /preferences/notifications
           POST|DELETE /preferences/avatar
           GET /preferences/security      POST /preferences/2fa/setup  /enable  /disable
           POST /preferences/logout-all   invalidate all active sessions

Community  GET /u  /u/:username  /u/:username/summary  /u/:username/card.json
           POST /u/:username/flag  /u/:username/mute   DELETE /u/:username/mute
           GET /g  /g/:slug  POST /g/:slug/join  DELETE /g/:slug/leave
           GET /badges

Discovery  GET /search?q=&category=&status=&author=&tag=&in_title=&after=&before=&order=  /search/autocomplete  /tags  /tag/:name
           POST /tag/:name/watch          tag watch/track/mute preference

Composer   POST /preview                  render Markdown for the composer
           POST /uploads  GET /uploads/:id    multipart image upload (configurable KB limit)
           GET /drafts  POST /drafts  DELETE /drafts/:key

Inbox      GET /notifications  POST /notifications/read_all  /notifications/:id/read
           GET /notifications.json  /notifications/stream (SSE)
           GET /my/messages  /my/messages/new  POST /my/messages

Ops        GET /latest.rss  /top.rss  /sitemap.xml  /robots.txt
           GET /health  /assets/*path  /about (example page from `shared/views`)

Admin      GET /admin  /admin/logs  /admin/messages
           GET|POST /admin/settings       persistent site settings center
           GET|POST /admin/categories  GET /admin/categories/:id/edit  PATCH|DELETE /admin/categories/:id
           GET /admin/flags  POST /admin/flags/:id  /admin/flags/:id/claim
           GET|POST /admin/watched-words  POST /admin/watched-words/:id/delete
           GET /admin/users  POST /admin/users/:id/role  /approve
           POST /admin/users/:id/sanction (silence, suspend, unsilence, unsuspend)
           GET /admin/emails  /admin/emails/:id  POST /admin/digests/:period
           GET|POST /admin/api-keys  POST /admin/api-keys/:id/revoke
           GET|POST /admin/webhooks  POST /admin/webhooks/:id  /delete  /ping
           POST /admin/webhooks/deliveries/:id/retry
           GET|POST /admin/invites
           GET|POST /admin/groups  GET /admin/groups/:id  PATCH|DELETE /admin/groups/:id
           POST /admin/groups/:id/members  DELETE /admin/groups/:id/members/:user_id
           GET|POST /admin/badges  POST /admin/badges/grant  DELETE /admin/badges/:id/users/:user_id
```

The read/write JSON REST API (`/api/v1/*`) mirrors forum workflows for integrations with bearer API keys (`read`/`write` scopes), rate limits, ACL isolation and RFC 9457 `application/problem+json` error responses:

```
GET|POST /api/v1/categories                   list visible categories / create category (admin)
GET|POST /api/v1/topics?sort=&category=&status=&page=  list topics / create topic
GET|PATCH|DELETE /api/v1/topics/:id           read / update / soft-delete topic
POST /api/v1/topics/:id/posts                 create reply (or staff whisper)
PATCH|DELETE /api/v1/posts/:id                edit reply (with revision) / delete reply
POST /api/v1/posts/:id/like                   toggle like on post
POST /api/v1/posts/:id/react                  toggle emoji reaction on post
GET /api/v1/users?q=&page=                    list public user profiles
GET /api/v1/users/:username                   public profile
PATCH /api/v1/users/:id                       admin update user trust level / role / active status
GET /api/v1/me                                current bearer token owner & scopes
```

## Layout

```
app/main      native entry point (env, keyring, database, server)
app/db        migrations, seed data, denormalised counter recount
app/model     associations and scalar count model over the generated rows
app/server    state, sessions, actions, views and the router
app/islands   the shared page island compiled to JS/Wasm-GC
app/assets    the stylesheet, the progressive enhancement script and fonts
shared/views  view components shared by the server and the islands
config        the import map and locale catalogs
db            schema snapshots and the SQLite / PostgreSQL migrations
gen           generated row models, typed i18n keys and package interfaces
editor        the Vite project that builds the composer bundle
tests         end to end assertions through the real router and database
```

## Framework pieces added while building this

Two gaps were closed inside the framework rather than worked around here, and
both first shipped in the published `laplaceliu/moonlite@0.2.0`:

- `laplaceliu/moonlite/view/markdown`: an escaped CommonMark subset renderer (headings, fences,
  quotes, lists, inline emphasis, links and images with scheme restrictions,
  plain text and CJK aware word counts) used for every post body, bio and
  excerpt.
- `@core.slugify` and `SelectBuilder::order_by_expr` / `Repo::all(order_expr~=)`
  for URL slugs and multi term orderings such as
  `pinned DESC, last_posted_at DESC`.

## Verification

```bash
moon check --deny-warn   # 0 warnings, 0 errors
moon test                # 113 tests, all passing
moonlite lint            # clean guardrail lint
moonlite schema:check    # db/schema.sql matches the replayed migrations
moonlite verify          # check + test + lint in one gate
```

The end to end tests create a throwaway SQLite directory per test, drive the
real middleware stack (sessions, CSRF, rate limiting), and assert persistence
through the repository.
