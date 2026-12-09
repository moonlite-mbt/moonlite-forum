# MoonLite Forum

A community forum modelled on [Discourse](https://www.discourse.org), built end
to end with the MoonLite framework for MoonBit. The server is a single native
binary: server rendered pages, a cookie session store, CSRF protected forms,
SQLite persistence and a small moderation workflow.

## Quick start

```bash
cd moonlite-forum          # the workspace also mounts ../moonlite
moon run app/main        # http://127.0.0.1:3000
moon test                # framework + forum end to end tests
```

On the first boot the database (`db/forum.db`, or `DATABASE_URL`) is migrated and
seeded with three accounts and five topics:

| Account | Email | Role | Password |
| :--- | :--- | :--- | :--- |
| `admin` | `admin@forum.local` | administrator | `moonlite-demo` |
| `ruby` | `ruby@forum.local` | moderator | `moonlite-demo` |
| `moon` | `moon@forum.local` | member | `moonlite-demo` |

`MOONLITE_DEMO_PASSWORD` overrides the seeded password,
`MOONLITE_SECRET_KEY_BASE` must be at least 32 bytes in production and
`MOONLITE_PORT` moves the listener. `MOONLITE_BASE_URL` is used in outgoing
email links. Setting `SMTP_HOST` (plus `SMTP_PORT`, `SMTP_USERNAME`,
`SMTP_PASSWORD`, `SMTP_SECURITY=tls|starttls|plain`) switches the email log
from queued to real delivery.

## What is implemented

| Area | Behaviour |
| :--- | :--- |
| Accounts | Signup with username/email/password validation, login by username or email, logout, bcrypt hashing, throttled presence, editable profile (name, bio, location, website) |
| Categories | Colour coded categories with descriptions and ordering, topic and post counters, admin CRUD, category pages |
| Topics | Latest / Top / category listings with pinned first ordering, pagination, read tracking with unread badges, bookmark and watch levels, pin/close/archive/delete moderation |
| Posts | Markdown composers, replies with quotes, likes and unlikes, edit history version bump, soft deletion, per post flags |
| Discovery | Substring search across titles and bodies, tag pages and a tag directory |
| Notifications | Reply, quote, mention, like, flag and badge notifications, unread badge, inbox, mark read, live SSE stream |
| Email | Notification email logged per recipient, SMTP delivery when SMTP_HOST is set, staff email log at /admin/emails |
| Moderation | Flag reasons, review queue with agree/disagree, reviewer audit fields, staff role toggles, silences and suspensions with deadlines, staff action log |
| Views | Server rendered pages with a two column layout, responsive CSS, flash messages, CSRF fields, RFC 9457 errors |
| Community | Member directory with periods and ordering, groups with visibility and membership, gold/silver/bronze badges with automatic and staff grants, trust levels with progress, hover profile cards |
| Messages | Private messages with participant access control, inbox with unread state, hidden from public listings and search, administrators can audit |
| Uploads | Composer image uploads (png/jpeg/gif/webp, 1 MB) parsed from multipart, stored under `data/uploads`, served immutably and embedded as Markdown |
| Composer | Autosaved drafts per composer, server rendered live preview, search suggestions, @mentions |
| Front end | moonlight theme (full template port in `app/assets/styles/moonlight.css`), light/dark mode, notification bell with polling, hover cards, keyboard shortcuts, infinite scrolling, progressive enhancement without a build step |
| API | Read only JSON endpoints for categories, topic lists, a topic with its posts and public profiles |

## Routes

```
GET  /                        /latest  /top  /c/:slug
GET  /t/:slug/:id             topic detail (?page=N, ?quote=N)
GET  /t/new   POST /t         create a topic
POST /t/:slug/:id/posts       reply (optionally quoting a post number)
POST /t/:slug/:id/posts/:post_id/like
POST /t/:slug/:id/bookmark    /watch  /moderate
GET  /posts/:post_id/edit     PATCH/DELETE /posts/:post_id
POST /posts/:post_id/flag
GET  /signup  POST /users     GET /login  POST /login  DELETE /logout
GET  /u                       member directory (?period=&order=)
GET  /u/:username             GET /u/:username/card.json
GET  /g  /g/:slug             join/leave a group
GET  /badges                  badge directory
GET  /drafts  POST /drafts    DELETE /drafts/:key
GET  /preferences/notifications
POST /preview                 render Markdown for the composer
POST /uploads                 multipart image upload (1 MB cap)
GET  /uploads/:id             immutable image bytes
GET  /search/autocomplete     GET /notifications.json
GET/PATCH /preferences
GET  /my/messages             GET /my/messages/new  POST /my/messages
GET  /notifications           POST /notifications/read_all  /:id/read
GET  /notifications.json      GET /notifications/stream (SSE)
GET  /admin/emails  /admin/emails/:id
GET  /search?q=               /tags  /tag/:name
GET  /about                   example page from the app/views package
GET  /latest.rss  /top.rss    /sitemap.xml  /robots.txt
GET  /admin  /admin/categories  /admin/flags  /admin/users  /admin/logs
POST /admin/users/:id/sanction (silence, suspend, unsilence, unsuspend)
GET  /admin/groups  /admin/badges (+ writes)
GET  /health                  /assets/*path
```

The read only JSON API mirrors the pages for integrations:

```
GET /api/v1/categories             all categories with counters
GET /api/v1/topics?sort=&category=&page=
GET /api/v1/topics/:id             topic plus its posts, tags and author
GET /api/v1/users/:username        public profile
```

## Layout

```
app/main      native entry point (env, keyring, database, server)
app/db        migrations, seed data, denormalised counter recount
app/model     row structs, ModelDefs, associations, scalar count model
app/server    state, sessions, actions, views and the router
app/assets    the stylesheet and the progressive enhancement script
docs          the Discourse parity matrix
db            schema snapshot and SQLite migrations
tests         end to end assertions through the real router and database
```

## Framework pieces added while building this

Two gaps were closed inside the framework rather than worked around here:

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
moon test                # framework suite plus 56 forum tests (622 in total)
```

The end to end tests create a throwaway SQLite directory per test, drive the
real middleware stack (sessions, CSRF, rate limiting), and assert persistence
through the repository.
