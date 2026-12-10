//! Milestone 4 E2E tests: site settings center, category templates & watch levels,
//! global vs category pins, user avatars & custom titles & summary isolation,
//! TOTP two-factor authentication and logout-all session revocation.

///|
async fn m4_user(fixture : Fixture, username : String) -> @gen.User {
  let rows = fixture.state.repo().all(
    @gen.user_model(),
    conditions=[@record.where_eq("username", @record.Text(username))],
    limit=Some(1),
  ) catch {
    err => abort("user query: " + @record.DbError::message(err))
  }
  match rows {
    [u, ..] => u
    [] => abort("missing user: " + username)
  }
}

///|
async fn m4_category(fixture : Fixture, slug : String) -> @gen.Category {
  let rows = fixture.state.repo().all(
    @gen.category_model(),
    conditions=[@record.where_eq("slug", @record.Text(slug))],
    limit=Some(1),
  ) catch {
    err => abort("category query: " + @record.DbError::message(err))
  }
  match rows {
    [c, ..] => c
    [] => abort("missing category: " + slug)
  }
}

///|
async fn m4_topic_by_title(fixture : Fixture, title : String) -> @gen.Topic {
  let rows = fixture.state.repo().all(
    @gen.topic_model(),
    conditions=[@record.where_eq("title", @record.Text(title))],
    limit=Some(1),
  ) catch {
    err => abort("topic query: " + @record.DbError::message(err))
  }
  match rows {
    [t, ..] => t
    [] => abort("missing topic: " + title)
  }
}

///|
fn m4_repeat(ch : String, count : Int) -> String {
  let buf = StringBuilder()
  for i = 0; i < count; i = i + 1 {
    buf.write_string(ch)
  }
  buf.to_string()
}

///|
fn m4_png_multipart(
  boundary : String,
  field : String,
  filename : String,
  media_type : String,
  payload : String,
) -> Bytes {
  @utf8.encode(
    "--" + boundary + "\r\n" +
    "Content-Disposition: form-data; name=\"" + field + "\"; filename=\"" + filename + "\"\r\n" +
    "Content-Type: " + media_type + "\r\n\r\n" +
    payload + "\r\n" +
    "--" + boundary + "--\r\n",
  )
}

///|
fn m4_new_client(fixture : Fixture) -> @test.TestClient {
  let router = @server.router(fixture.state) catch {
    err => abort("router: " + @core.error_message(err))
  }
  @test.TestClient::new(router.to_handler())
}

///|
fn m4_expect(
  step : String,
  res : @test.TestResponse,
  expected : Int,
) -> @test.TestResponse raise Failure {
  let got = res.status().code()
  if got != expected {
    fail(
      step +
      ": expected " +
      expected.to_string() +
      ", got " +
      got.to_string() +
      " body=" +
      @core.truncate(res.text(), 240),
    )
  }
  res
}

///|
async test "admin site settings persist and enforce live gates" {
  let fixture = open_fixture(".test_tmp/m4_settings")
  let admin_client = fixture.client

  // Non-admin member & moderator are blocked from /admin/settings.
  let mod_client = m4_new_client(fixture)
  ignore(login(mod_client, "ruby", demo_password))
  ignore(m4_expect("mod /admin/settings", mod_client.get("/admin/settings"), 403))
  let member_client = m4_new_client(fixture)
  ignore(login(member_client, "moon", demo_password))
  ignore(m4_expect("member /admin/settings", member_client.get("/admin/settings"), 403))

  // Admin creates a write/read API key BEFORE enabling login_required.
  ignore(login(admin_client, "admin", demo_password))
  let api_token = csrf_from(admin_client, "/admin/api-keys")
  let created_key = m4_expect(
    "create api key",
    admin_client.post_form("/admin/api-keys", [
      ("username", "admin"),
      ("name", "m4-test"),
      ("scopes", "read"),
      ("_csrf", api_token),
    ]),
    200,
  )
  let raw_key = match extract_after(created_key.text(), "<code>") {
    Some(value) => {
      let rest = value.trim().to_owned()
      match rest.find("<") {
        Some(end) => rest[:end.to_int()].to_owned()
        None => rest
      }
    }
    None =>
      match created_key.text().find("ml_") {
        Some(start) => {
          let rest = created_key.text()[start.to_int():]
          match rest.find("<") {
            Some(end) => rest[:end.to_int()].to_owned()
            None => rest.to_owned()
          }
        }
        None => fail("api key not rendered")
      }
  }

  // Create an invite code for invite_only signup test later.
  let invite_token = csrf_from(admin_client, "/admin/invites")
  ignore(
    m4_expect(
      "create invite",
      admin_client.post_form("/admin/invites", [
        ("email", "invited@forum.local"),
        ("uses", "1"),
        ("_csrf", invite_token),
      ]),
      303,
    ),
  )
  let invites = fixture.state.repo().all(@gen.invite_model(), limit=Some(5)) catch {
    err => abort("invites query: " + @record.DbError::message(err))
  }
  let invite_code = match invites {
    [inv, ..] => inv.code
    [] => fail("expected invite row")
  }

  // Toggle post #1 as wiki so we can verify min_trust_to_edit_wiki=2 enforcement.
  let wiki_csrf = csrf_from(admin_client, welcome_path)
  ignore(
    m4_expect(
      "toggle wiki",
      admin_client.post_form("/posts/1/wiki", [("_csrf", wiki_csrf)]),
      303,
    ),
  )

  // Admin updates all site settings cleanly.
  let settings_csrf = csrf_from(admin_client, "/admin/settings")
  ignore(
    m4_expect(
      "save settings",
      admin_client.post_form("/admin/settings", [
        ("site_name", "Lunar Discourse"),
        ("site_description", "Custom community description"),
        ("default_locale", "zh"),
        ("login_required", "on"),
        ("invite_only", "on"),
        ("min_trust_to_create_topic", "2"),
        ("min_trust_to_edit_wiki", "2"),
        ("max_upload_kb", "64"),
        ("_csrf", settings_csrf),
      ]),
      303,
    ),
  )

  // Verify settings reflect in rendered HTML (brand title + ZH default locale without cookie).
  let anon = m4_new_client(fixture)
  let latest_anon = anon.get("/latest")
  if latest_anon.status().code() != 303 ||
    latest_anon.header("location") != Some("/login?next=/latest") {
    fail("login_required must redirect anon to /login?next=/latest, got: " + latest_anon.status().code().to_string())
  }
  // Anonymous JSON endpoint & unauthenticated API return 401 when login_required is on.
  ignore(m4_expect("anon notifications.json", anon.get("/notifications.json"), 401))
  ignore(m4_expect("anon api/v1/topics", anon.get("/api/v1/topics"), 401))
  let api_authed = m4_new_client(fixture)
  api_authed.set_header("authorization", "Bearer " + raw_key)
  ignore(m4_expect("authed api/v1/topics", api_authed.get("/api/v1/topics"), 200))

  // Login and signup remain accessible and render updated site name + ZH default locale.
  let login_html = m4_expect("anon login page", anon.get("/login"), 200).text()
  if !login_html.contains("Lunar Discourse") {
    fail("custom site_name must render when login_required is enabled")
  }
  if !login_html.contains("lang=\"zh-CN\"") {
    fail("default_locale=zh must render lang=\"zh-CN\" when no locale cookie is set")
  }
  let signup_html = m4_expect("anon signup page", anon.get("/signup"), 200).text()
  if !signup_html.contains("invite") {
    fail("signup page must display invite-only notice/field")
  }

  // Signup without invite code returns 422; with valid invite code succeeds.
  let signup_csrf = csrf_of(signup_html)
  ignore(
    m4_expect(
      "signup without invite",
      anon.post_form("/users", [
        ("username", "inviteduser"),
        ("email", "invited@forum.local"),
        ("name", "Invited User"),
        ("password", "secretpass123"),
        ("invite", ""),
        ("_csrf", signup_csrf),
      ]),
      422,
    ),
  )
  let invited_ok = anon.post_form("/users", [
    ("username", "inviteduser"),
    ("email", "invited@forum.local"),
    ("name", "Invited User"),
    ("password", "secretpass123"),
    ("invite", invite_code),
    ("_csrf", signup_csrf),
  ])
  if invited_ok.status().code() != 303 {
    fail("valid invite signup must succeed with 303, got " + invited_ok.status().code().to_string())
  }

  // Upload larger than 64KB is rejected cleanly.
  let up_csrf = csrf_from(admin_client, "/t/new")
  let big_payload = m4_repeat("A", 65 * 1024)
  let big_res = admin_client.request(
    @http.Method::Post,
    "/uploads",
    body=@http.Body::from_bytes(
      m4_png_multipart("bigup", "file", "big.png", "image/png", big_payload),
    ),
    headers=[
      ("content-type", "multipart/form-data; boundary=bigup"),
      ("x-csrf-token", up_csrf),
    ],
  )
  if big_res.status().code() < 400 {
    fail("upload exceeding max_upload_kb=64 must fail, got " + big_res.status().code().to_string())
  }

  // TL1 member ("moon") is blocked from creating topics and editing wiki posts when min trust = 2.
  let general = m4_category(fixture, "general")
  let member_csrf = csrf_from(member_client, "/t/new")
  ignore(
    m4_expect(
      "tl1 blocked topic",
      member_client.post_form("/t", [
        ("title", "Trust level gated topic title"),
        ("raw", "Trying to create a topic with TL1 when TL2 is required."),
        ("category_id", general.id.to_string()),
        ("tags", ""),
        ("_csrf", member_csrf),
      ]),
      403,
    ),
  )
  ignore(m4_expect("tl1 blocked wiki edit", member_client.get("/posts/1/edit"), 403))

  // Raise moon to trust_level=2 and confirm both topic creation and wiki edit now succeed.
  let moon_user = m4_user(fixture, "moon")
  ignore(
    fixture.state.repo().execute(
      "UPDATE users SET trust_level = 2 WHERE id = ?",
      [@record.Int64(moon_user.id)],
    ),
  )
  ignore(
    m4_expect(
      "tl2 allowed topic",
      member_client.post_form("/t", [
        ("title", "Trust level 2 unlocked topic"),
        ("raw", "This topic succeeds once trust level meets min_trust_to_create_topic."),
        ("category_id", general.id.to_string()),
        ("tags", ""),
        ("_csrf", member_csrf),
      ]),
      303,
    ),
  )
  ignore(m4_expect("tl2 allowed wiki edit", member_client.get("/posts/1/edit"), 200))

  // Verify staff audit log recorded update_site_settings.
  let logs = fixture.state.repo().all(
    @gen.staff_log_model(),
    conditions=[@record.where_eq("action", @record.Text("update_site_settings"))],
    limit=Some(1),
  ) catch {
    err => abort("staff log query: " + @record.DbError::message(err))
  }
  if logs.is_empty() {
    fail("update_site_settings must be recorded in staff_logs")
  }
}

///|
async test "category templates, watch levels, mute filtering and global vs category pins" {
  let fixture = open_fixture(".test_tmp/m4_cat_watch_pins")
  let admin_client = fixture.client
  let member_client = m4_new_client(fixture)
  let outsider_client = m4_new_client(fixture)
  ignore(login(admin_client, "admin", demo_password))
  ignore(login(member_client, "moon", demo_password))
  ignore(login(outsider_client, "ruby", demo_password))

  // Admin creates a templated category via /admin/categories.
  let cat_csrf = csrf_from(admin_client, "/admin/categories")
  ignore(
    admin_client.post_form("/admin/categories", [
      ("name", "Bug Reports"),
      ("slug", "bugs"),
      ("color", "e45735"),
      ("description", "Reproducible defects."),
      ("topic_template", "Steps to reproduce:\n1. Open app\n2. Observe bug"),
      ("position", "5"),
      ("parent_id", "0"),
      ("groups", ""),
      ("_csrf", cat_csrf),
    ]).assert_status(303),
  )
  let bugs_cat = m4_category(fixture, "bugs")
  let composer_html = member_client.get("/t/new?category=bugs").assert_status(200).text()
  if !composer_html.contains("Steps to reproduce:") ||
    !composer_html.contains("data-category-templates") {
    fail("composer must prefill category topic_template and expose data-category-templates")
  }

  // Create a hidden category restricted to group "staff" (seeded or admins only) via category_groups.
  ignore(
    admin_client.post_form("/admin/categories", [
      ("name", "Vault Secret"),
      ("slug", "vault"),
      ("color", "111827"),
      ("description", "Restricted area"),
      ("topic_template", ""),
      ("position", "9"),
      ("parent_id", "0"),
      ("groups", "admins:see,admins:create,admins:reply"),
      ("_csrf", cat_csrf),
    ]).assert_status(303),
  )
  // Bind designers group with 'see' only in case 'admins' slug doesn't exist, or create admins group first.
  let grp_csrf = csrf_from(admin_client, "/admin/groups")
  ignore(
    admin_client.post_form("/admin/groups", [
      ("name", "SecretKeepers"),
      ("slug", "secretkeepers"),
      ("color", "111827"),
      ("bio", "Holders of vault"),
      ("visibility", "0"),
      ("_csrf", grp_csrf),
    ]).assert_status(303),
  )
  let vault_cat = m4_category(fixture, "vault")
  let sk_groups = fixture.state.repo().all(
    @gen.group_model(),
    conditions=[@record.where_eq("slug", @record.Text("secretkeepers"))],
    limit=Some(1),
  ) catch { _ => [] }
  let sk_id = match sk_groups {
    [g, ..] => g.id
    [] => fail("secretkeepers group missing")
  }
  ignore(
    fixture.state.repo().insert(
      @gen.category_group_model(),
      { id: 0L, category_id: vault_cat.id, group_id: sk_id, permission: "see" },
    ) catch { _ => None },
  )
  let moon_user = m4_user(fixture, "moon")
  // Seed a direct watch row for moon on the now-restricted vault category before testing notification leak protection.
  ignore(
    fixture.state.repo().execute(
      "INSERT INTO category_users (category_id, user_id, notification_level, created_at, updated_at) VALUES (?, ?, 3, ?, ?)",
      [
        @record.Int64(vault_cat.id),
        @record.Int64(moon_user.id),
        @record.TimestampUtc(fixed_now),
        @record.TimestampUtc(fixed_now),
      ],
    ),
  )

  // Admin creates a topic in restricted "vault" -> moon lacks group membership so MUST NOT get watching_category notification.
  let vault_csrf = csrf_from(admin_client, "/t/new")
  ignore(
    admin_client.post_form("/t", [
      ("title", "Confidential vault internal memo"),
      ("raw", "Nobody outside SecretKeepers should see or be notified about this."),
      ("category_id", vault_cat.id.to_string()),
      ("tags", "secret-tag"),
      ("_csrf", vault_csrf),
    ]).assert_status(303),
  )
  let moon_notifs_before = fixture.state.repo().all(
    @gen.notification_model(),
    conditions=[@record.where_eq("user_id", @record.Int64(moon_user.id))],
  ) catch { _ => [] }
  for n in moon_notifs_before {
    if n.notification_type == "watching_category" {
      fail("restricted category must not notify unpermitted watcher")
    }
  }

  // Member watches "bugs" category (level 3) and watches tag "release-notes" (level 3).
  let watch_cat_csrf = csrf_from(member_client, "/c/bugs")
  ignore(
    member_client.post_form("/c/bugs/watch", [
      ("notification_level", "3"),
      ("_csrf", watch_cat_csrf),
    ]).assert_status(303),
  )
  // Create initial tag or directly watch tag "release-notes".
  ignore(
    member_client.post_form("/tag/release-notes/watch", [
      ("notification_level", "3"),
      ("_csrf", watch_cat_csrf),
    ]).assert_status(303),
  )

  // Admin creates ONE topic in "bugs" with tag "release-notes" -> member should receive 1 deduplicated watch notification.
  ignore(
    admin_client.post_form("/t", [
      ("title", "Release v2 bug report tracker"),
      ("raw", "Tracking release v2 issues in watched bugs category and tag."),
      ("category_id", bugs_cat.id.to_string()),
      ("tags", "release-notes"),
      ("_csrf", vault_csrf),
    ]).assert_status(303),
  )
  let moon_notifs_after = fixture.state.repo().all(
    @gen.notification_model(),
    conditions=[@record.where_eq("user_id", @record.Int64(moon_user.id))],
  ) catch { _ => [] }
  let mut watch_notifs = 0
  for n in moon_notifs_after {
    if n.notification_type == "watching_category" || n.notification_type == "watching_tag" {
      watch_notifs = watch_notifs + 1
    }
  }
  if watch_notifs != 1 {
    fail("expected exactly 1 deduplicated watch notification, got " + watch_notifs.to_string())
  }

  // Member creates another topic in "general" tagged "noisy-tag", then mutes "bugs" category and "noisy-tag".
  let general = m4_category(fixture, "general")
  ignore(
    admin_client.post_form("/t", [
      ("title", "Noisy tag topic in general"),
      ("raw", "This topic carries noisy-tag inside the general category."),
      ("category_id", general.id.to_string()),
      ("tags", "noisy-tag"),
      ("_csrf", vault_csrf),
    ]).assert_status(303),
  )
  ignore(
    member_client.post_form("/c/bugs/watch", [
      ("notification_level", "0"),
      ("_csrf", watch_cat_csrf),
    ]).assert_status(303),
  )
  ignore(
    member_client.post_form("/tag/noisy-tag/watch", [
      ("notification_level", "0"),
      ("_csrf", watch_cat_csrf),
    ]).assert_status(303),
  )

  // Muted category & muted tag topics must disappear from /latest and /top for member,
  // while remaining directly visible on /c/bugs and /tag/noisy-tag.
  let latest_html = member_client.get("/latest").assert_status(200).text()
  if latest_html.contains("Release v2 bug report tracker") {
    fail("muted category topic must not appear on /latest")
  }
  if latest_html.contains("Noisy tag topic in general") {
    fail("muted tag topic must not appear on /latest")
  }
  let top_html = member_client.get("/top").assert_status(200).text()
  if top_html.contains("Release v2 bug report tracker") ||
    top_html.contains("Noisy tag topic in general") {
    fail("muted category/tag topics must not appear on /top")
  }
  ignore(
    member_client.get("/c/bugs").assert_status(200).assert_text_contains("Release v2 bug report tracker"),
  )
  ignore(
    member_client.get("/tag/noisy-tag").assert_status(200).assert_text_contains("Noisy tag topic in general"),
  )

  // Global pin vs Category pin test:
  // Create Topic A (general) and Topic B (feedback).
  let feedback = m4_category(fixture, "feedback")
  ignore(
    admin_client.post_form("/t", [
      ("title", "Global Pinned Alpha Topic"),
      ("raw", "This topic gets pinned globally across the whole forum."),
      ("category_id", general.id.to_string()),
      ("tags", ""),
      ("_csrf", vault_csrf),
    ]).assert_status(303),
  )
  ignore(
    admin_client.post_form("/t", [
      ("title", "Category Pinned Beta Topic"),
      ("raw", "This topic gets pinned inside Feedback category only."),
      ("category_id", feedback.id.to_string()),
      ("tags", ""),
      ("_csrf", vault_csrf),
    ]).assert_status(303),
  )
  let topic_a = m4_topic_by_title(fixture, "Global Pinned Alpha Topic")
  let topic_b = m4_topic_by_title(fixture, "Category Pinned Beta Topic")

  let mod_csrf_a = csrf_from(admin_client, "/t/" + topic_a.slug + "/" + topic_a.id.to_string())
  ignore(
    admin_client.post_form(
      "/t/" + topic_a.slug + "/" + topic_a.id.to_string() + "/moderate",
      [("action", "pin_globally"), ("_csrf", mod_csrf_a)],
    ).assert_status(303),
  )
  ignore(
    admin_client.post_form(
      "/t/" + topic_b.slug + "/" + topic_b.id.to_string() + "/moderate",
      [("action", "pin_category"), ("_csrf", mod_csrf_a)],
    ).assert_status(303),
  )

  // On /latest (global), Global Pinned Alpha Topic sorts ahead of Category Pinned Beta Topic.
  let outsider_latest = outsider_client.get("/latest").assert_status(200).text()
  let pos_global = match outsider_latest.find("Global Pinned Alpha Topic") {
    Some(i) => i.to_int()
    None => fail("global pinned topic missing on /latest")
  }
  let pos_cat_only = match outsider_latest.find("Category Pinned Beta Topic") {
    Some(i) => i.to_int()
    None => fail("category pinned topic missing on /latest")
  }
  if pos_global > pos_cat_only {
    fail("global pinned topic must appear before category-only pinned topic on /latest")
  }
  // On /c/feedback, Category Pinned Beta Topic appears with pin marker.
  ignore(
    outsider_client.get("/c/feedback").assert_status(200).assert_text_contains("Category Pinned Beta Topic"),
  )
  // Unpin clears both flags.
  ignore(
    admin_client.post_form(
      "/t/" + topic_a.slug + "/" + topic_a.id.to_string() + "/moderate",
      [("action", "unpin"), ("_csrf", mod_csrf_a)],
    ).assert_status(303),
  )
  let refreshed_a = m4_topic_by_title(fixture, "Global Pinned Alpha Topic")
  if refreshed_a.pinned || refreshed_a.pinned_globally {
    fail("unpin must clear both pinned and pinned_globally flags")
  }
}

///|
async test "user avatars, custom titles and isolated summary metrics" {
  let fixture = open_fixture(".test_tmp/m4_avatars_summary")
  let admin_client = fixture.client
  let moon_client = m4_new_client(fixture)
  let outsider_client = m4_new_client(fixture)
  ignore(login(admin_client, "admin", demo_password))
  ignore(login(moon_client, "moon", demo_password))
  ignore(login(outsider_client, "ruby", demo_password))

  // Member uploads avatar via multipart POST /preferences/avatar with x-csrf-token.
  let prefs_csrf = csrf_from(moon_client, "/preferences")
  let av_res = moon_client.request(
    @http.Method::Post,
    "/preferences/avatar",
    body=@http.Body::from_bytes(
      m4_png_multipart("avboundary", "avatar", "face.png", "image/png", "png-avatar-bytes"),
    ),
    headers=[
      ("content-type", "multipart/form-data; boundary=avboundary"),
      ("x-csrf-token", prefs_csrf),
    ],
  )
  if av_res.status().code() != 303 {
    fail("multipart avatar upload must redirect 303, got " + av_res.status().code().to_string())
  }
  let profile_with_avatar = m4_expect("profile with avatar", moon_client.get("/u/moon"), 200).text()
  if !profile_with_avatar.contains("avatar-img") || !profile_with_avatar.contains("/uploads/") {
    fail("avatar image must render on /u/moon")
  }

  // Test urlencoded avatar_upload_id path after removing avatar.
  let uploaded_rows = fixture.state.repo().all(
    @gen.upload_model(),
    order=Some("id"),
    direction=@record.Desc,
    limit=Some(1),
  ) catch { _ => [] }
  let upload_id = match uploaded_rows {
    [u, ..] => u.id
    [] => fail("expected upload row for avatar")
  }
  ignore(
    m4_expect(
      "delete avatar",
      moon_client.post_form("/preferences/avatar", [
        ("_method", "delete"),
        ("_csrf", prefs_csrf),
      ]),
      303,
    ),
  )
  let no_avatar_html = m4_expect("profile no avatar", moon_client.get("/u/moon"), 200).text()
  if no_avatar_html.contains("avatar-img") {
    fail("DELETE /preferences/avatar must revert to monogram avatar")
  }
  ignore(
    m4_expect(
      "reattach avatar upload_id",
      moon_client.post_form("/preferences/avatar", [
        ("avatar_upload_id", upload_id.to_string()),
        ("_csrf", prefs_csrf),
      ]),
      303,
    ),
  )
  let reattached_html = m4_expect("profile reattached avatar", moon_client.get("/u/moon"), 200).text()
  if !reattached_html.contains("avatar-img") {
    fail("urlencoded avatar_upload_id must attach uploaded avatar")
  }

  // Regular member cannot pick an unearned title (422).
  ignore(
    m4_expect(
      "unearned title 422",
      moon_client.post_form("/preferences", [
        ("_method", "patch"),
        ("name", "Moon Moon"),
        ("bio", "Bio text"),
        ("location", "Earth"),
        ("website", "https://example.com"),
        ("title", "Grandmaster Hacked Title"),
        ("_csrf", prefs_csrf),
      ]),
      422,
    ),
  )

  // Moon is a seeded member of "Designers" group -> can select "Designers" as title.
  ignore(
    m4_expect(
      "earned title",
      moon_client.post_form("/preferences", [
        ("_method", "patch"),
        ("name", "Moon Moon"),
        ("bio", "Design enthusiast"),
        ("location", "Earth"),
        ("website", "https://example.com"),
        ("title", "Designers"),
        ("_csrf", prefs_csrf),
      ]),
      303,
    ),
  )
  ignore(
    m4_expect("moon profile", moon_client.get("/u/moon"), 200).assert_text_contains("Designers"),
  )
  let card_json = m4_expect("moon card.json", outsider_client.get("/u/moon/card.json"), 200).text()
  if !card_json.contains("\"title\":\"Designers\"") || !card_json.contains("\"avatar_upload_id\":" + upload_id.to_string()) {
    fail("user card JSON must expose title and avatar_upload_id: " + card_json)
  }

  // Staff can set arbitrary free-text title.
  let admin_prefs_csrf = csrf_from(admin_client, "/preferences")
  ignore(
    m4_expect(
      "staff custom title",
      admin_client.post_form("/preferences", [
        ("_method", "patch"),
        ("name", "Ada Admin"),
        ("bio", ""),
        ("location", ""),
        ("website", ""),
        ("title", "Chief Architect"),
        ("_csrf", admin_prefs_csrf),
      ]),
      303,
    ),
  )
  let admin_card = m4_expect("admin card.json", outsider_client.get("/u/admin/card.json"), 200).text()
  if !admin_card.contains("\"title\":\"Chief Architect\"") {
    fail("staff custom title must save cleanly")
  }

  // Setup isolated content authored by moon:
  // 1) A normal reply by moon in public topic #2
  // 2) A private message by moon to admin
  // 3) A topic inside a secret 'see'-restricted category
  let reply_csrf = csrf_from(moon_client, architecture_path)
  ignore(
    m4_expect(
      "moon reply",
      moon_client.post_form(architecture_path + "/posts", [
        ("raw", "Public insightful reply from moon for summary page!"),
        ("reply_to_post_number", "1"),
        ("_csrf", reply_csrf),
      ]),
      303,
    ),
  )

  let pm_csrf = csrf_from(moon_client, "/my/messages/new")
  ignore(
    m4_expect(
      "moon pm",
      moon_client.post_form("/my/messages", [
        ("recipients", "admin"),
        ("title", "Super Secret Private Message Summary Leak Test"),
        ("raw", "PM body that must never leak to outsiders summary page."),
        ("_csrf", pm_csrf),
      ]),
      303,
    ),
  )

  let cat_csrf = csrf_from(admin_client, "/admin/categories")
  ignore(
    m4_expect(
      "create private vault",
      admin_client.post_form("/admin/categories", [
        ("name", "Private Vault"),
        ("slug", "private-vault"),
        ("color", "111827"),
        ("description", "Staff only"),
        ("topic_template", ""),
        ("position", "8"),
        ("parent_id", "0"),
        ("groups", ""),
        ("_csrf", cat_csrf),
      ]),
      303,
    ),
  )
  let pvault = m4_category(fixture, "private-vault")
  let moon_vault_csrf = csrf_from(moon_client, "/t/new")
  ignore(
    m4_expect(
      "moon vault topic",
      moon_client.post_form("/t", [
        ("title", "Hidden Vault Confidential Topic"),
        ("raw", "This confidential vault content belongs to moon and privatecrew."),
        ("category_id", pvault.id.to_string()),
        ("tags", ""),
        ("_csrf", moon_vault_csrf),
      ]),
      303,
    ),
  )
  let pcrew_id = match (
    fixture.state.repo().insert(
      @gen.group_model(),
      {
        id: 0L,
        name: "PrivateCrew",
        slug: "privatecrew",
        color: "111827",
        bio: "Secret crew",
        visibility: 0L,
        member_count: 1L,
        created_at: fixed_now,
      },
    ) catch {
      err => fail("group insert err: " + @record.DbError::message(err))
    }
  ) {
    Some(id) => id
    None => fail("privatecrew insert returned None")
  }
  let moon_user = m4_user(fixture, "moon")
  ignore(
    fixture.state.repo().insert(
      @gen.group_member_model(),
      { id: 0L, group_id: pcrew_id, user_id: moon_user.id, created_at: fixed_now },
    ) catch {
      err => fail("group_member err: " + @record.DbError::message(err))
    },
  )
  // Bind `see` permission after topic creation so outsiders cannot view Private Vault.
  ignore(
    fixture.state.repo().insert(
      @gen.category_group_model(),
      { id: 0L, category_id: pvault.id, group_id: pcrew_id, permission: "see" },
    ) catch {
      err => fail("cat_group see err: " + @record.DbError::message(err))
    },
  )
  // Staff posts a whisper in public topic #2; anonymous summary must never expose whispers.
  let whisper_csrf = csrf_from(admin_client, architecture_path)
  ignore(
    m4_expect(
      "admin whisper post",
      admin_client.post_form(architecture_path + "/posts", [
        ("raw", "Secret Staff Whisper Marker OnlyForMods"),
        ("whisper", "1"),
        ("_csrf", whisper_csrf),
      ]),
      303,
    ),
  )

  // Anonymous viewer visits /u/moon/summary and /u/admin/summary:
  // - Sees moon's public reply and public category
  // - NEVER sees PM title, hidden vault category/topic, or staff whispers
  let anon_client = m4_new_client(fixture)
  let admin_summary_html = m4_expect("anon admin summary", anon_client.get("/u/admin/summary"), 200).text()
  if admin_summary_html.contains("Secret Staff Whisper Marker OnlyForMods") {
    fail("summary page must NOT expose staff whispers to outsiders")
  }
  let summary_html = m4_expect("anon moon summary", anon_client.get("/u/moon/summary"), 200).text()
  if !summary_html.contains("Public insightful reply from moon") {
    fail("summary page must include public replies: " + summary_html)
  }
  if summary_html.contains("Super Secret Private Message Summary Leak Test") {
    fail("summary page must NOT expose private messages")
  }
  if summary_html.contains("Hidden Vault Confidential Topic") ||
    summary_html.contains("Private Vault") {
    fail("summary page must NOT expose hidden categories/topics to outsiders")
  }
}

///|
async test "totp 2fa lifecycle and logout-all invalidates concurrent sessions" {
  let fixture = open_fixture(".test_tmp/m4_totp_logout_all")
  let client1 = fixture.client
  ignore(login(client1, "moon", demo_password))

  // Setup 2FA on /preferences/security.
  let sec_csrf = csrf_from(client1, "/preferences/security")
  ignore(
    m4_expect("2fa setup", client1.post_form("/preferences/2fa/setup", [("_csrf", sec_csrf)]), 303),
  )
  let setup_html = m4_expect("2fa setup page", client1.get("/preferences/security"), 200).text()
  let secret = match extract_after(setup_html, "totp-secret-code\">") {
    Some(chunk) =>
      match chunk.find("<") {
        Some(end) => chunk[:end.to_int()].to_owned()
        None => fail("closing </code> missing for secret")
      }
    None =>
      match setup_html.find("totp-secret-code") {
        Some(idx) => {
          let after = setup_html[idx.to_int():]
          match after.find(">") {
            Some(gt) => {
              let body = after[gt.to_int() + 1:]
              match body.find("<") {
                Some(lt) => body[:lt.to_int()].trim().to_owned()
                None => fail("missing end tag for totp secret")
              }
            }
            None => fail("missing > for totp secret")
          }
        }
        None => fail("setup page must display totp-secret-code")
      }
  }

  // Enable 2FA with valid TOTP code generated for fixture clock.
  let now_secs = fixture.state.now_micros() / 1000000L
  let valid_code = match @server.totp_code(secret, now_secs) {
    Some(c) => c
    None => fail("invalid totp secret generated")
  }
  let enable_csrf = csrf_from(client1, "/preferences/security")
  ignore(
    m4_expect(
      "2fa enable",
      client1.post_form("/preferences/2fa/enable", [
        ("code", valid_code),
        ("_csrf", enable_csrf),
      ]),
      303,
    ),
  )

  // Log out, then sign in with password -> redirects to /login/2fa without granting session yet.
  let logout_csrf = csrf_from(client1, "/latest")
  ignore(
    m4_expect(
      "logout",
      client1.post_form("/logout", [("_method", "delete"), ("_csrf", logout_csrf)]),
      303,
    ),
  )
  let login_step = login(client1, "moon", demo_password)
  if login_step.status().code() != 303 || login_step.header("location") != Some("/login/2fa") {
    fail("password login with 2FA enabled must redirect to /login/2fa")
  }
  // Protected endpoint remains unauthenticated before OTP verification.
  let pre_otp = client1.get("/notifications.json")
  if pre_otp.status().code() != 401 {
    fail("user must not be signed in before verifying 2FA code, got " + pre_otp.status().code().to_string())
  }

  // Wrong OTP fails with 401; valid OTP signs in cleanly.
  let otp_csrf = csrf_from(client1, "/login/2fa")
  ignore(
    m4_expect(
      "wrong otp",
      client1.post_form("/login/2fa", [
        ("code", "000000"),
        ("_csrf", otp_csrf),
      ]),
      401,
    ),
  )
  let otp_ok = client1.post_form("/login/2fa", [
    ("code", valid_code),
    ("_csrf", otp_csrf),
  ])
  if otp_ok.status().code() != 303 || otp_ok.header("location") != Some("/latest") {
    fail("valid 2FA code must complete login to /latest")
  }
  ignore(m4_expect("c1 prefs", client1.get("/preferences"), 200))

  // Second independent session signs in with password + TOTP.
  let client2 = m4_new_client(fixture)
  let l2 = login(client2, "moon", demo_password)
  if l2.status().code() != 303 || l2.header("location") != Some("/login/2fa") {
    fail("client2 login must challenge for 2FA")
  }
  let c2_otp_csrf = csrf_from(client2, "/login/2fa")
  ignore(
    m4_expect(
      "c2 otp",
      client2.post_form("/login/2fa", [
        ("code", valid_code),
        ("_csrf", c2_otp_csrf),
      ]),
      303,
    ),
  )
  ignore(m4_expect("c2 prefs", client2.get("/preferences"), 200))

  // Client 1 disables 2FA with password + valid OTP.
  let sec_csrf_disable = csrf_from(client1, "/preferences/security")
  ignore(
    m4_expect(
      "disable 2fa",
      client1.post_form("/preferences/2fa/disable", [
        ("password", demo_password),
        ("code", valid_code),
        ("_csrf", sec_csrf_disable),
      ]),
      303,
    ),
  )
  let refreshed_moon = m4_user(fixture, "moon")
  if refreshed_moon.totp_enabled {
    fail("disable_2fa must turn off totp_enabled")
  }

  // Client 1 invokes logout-all -> Client 2 session is immediately revoked!
  let logout_all_csrf = csrf_from(client1, "/preferences/security")
  ignore(
    m4_expect(
      "logout all",
      client1.post_form("/preferences/logout-all", [
        ("_csrf", logout_all_csrf),
      ]),
      303,
    ),
  )
  let revoked_prefs = client2.get("/preferences")
  if revoked_prefs.status().code() != 401 {
    fail("client2 session must be rejected after logout-all, got " + revoked_prefs.status().code().to_string())
  }
  ignore(m4_expect("c2 revoked json", client2.get("/notifications.json"), 401))

  // Fresh login works after logout-all (and without 2FA now that it was disabled).
  let client3 = m4_new_client(fixture)
  let fresh = login(client3, "moon", demo_password)
  if fresh.status().code() != 303 || fresh.header("location") != Some("/latest") {
    fail("fresh login must work after logout-all and disabling 2FA")
  }
  ignore(m4_expect("c3 prefs", client3.get("/preferences"), 200))
}
