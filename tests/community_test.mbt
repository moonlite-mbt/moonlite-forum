//! Groups, badges, directory, preferences, drafts and the JSON helpers used by
//! the progressive front end.

///|
async fn group_count(fixture : Fixture, slug : String) -> Int64 {
  let rows = fixture.state.repo().raw_query(
    @model.count_row_model(),
    "SELECT COUNT(*) FROM group_members JOIN groups ON groups.id = group_members.group_id WHERE groups.slug = ?",
    [@record.Text(slug)],
  ) catch {
    err => abort("count: " + @record.DbError::message(err))
  }
  match rows {
    [row, ..] => row.value
    [] => 0L
  }
}

///|
async fn user_row(fixture : Fixture, username : String) -> @model.User {
  let rows = fixture.state.repo().all(
    @model.user_model(),
    conditions=[@record.where_eq("username", @record.Text(username))],
    limit=Some(1),
  ) catch {
    err => abort("user: " + @record.DbError::message(err))
  }
  match rows {
    [user, ..] => user
    [] => abort("user not found")
  }
}

///|
async test "members join and leave groups and staff manage them" {
  let fixture = open_fixture(".test_tmp/community_groups")
  let client = fixture.client
  ignore(login(client, "ruby", demo_password))
  ignore(client.get("/g").assert_status(200).assert_text_contains("Designers"))
  let page = client.get("/g/designers").assert_status(200).text()
  if !page.contains("Join group") {
    fail("a public group must offer a join button")
  }
  let token = csrf_of(page)
  let joined = client.post_form("/g/designers/join", [("_csrf", token)])
  expect_status("join", joined, 303)
  if group_count(fixture, "designers") != 2L {
    fail("joining must add a membership")
  }
  let member_page = client.get("/g/designers").assert_status(200).text()
  if !member_page.contains("Leave group") {
    fail("members must be able to leave")
  }
  let left = client.post_form("/g/designers/leave", [
    ("_method", "delete"),
    ("_csrf", token),
  ])
  expect_status("leave", left, 303)
  if group_count(fixture, "designers") != 1L {
    fail("leaving must remove the membership")
  }
  // Members cannot reach the staff tools.
  ignore(login(client, "moon", demo_password))
  ignore(client.get("/admin/groups").assert_status(403))
  // Staff create a group.
  ignore(login(client, "admin", demo_password))
  let admin_token = csrf_from(client, "/admin/groups")
  let created = client.post_form("/admin/groups", [
    ("name", "Writers"),
    ("color", "445566"),
    ("bio", "Drafting and editing"),
    ("visibility", "0"),
    ("_csrf", admin_token),
  ])
  expect_status("create group", created, 303)
  let groups = fixture.state.repo().all(
    @model.group_model(),
    conditions=[@record.where_eq("slug", @record.Text("writers"))],
  ) catch {
    err => abort("groups: " + @record.DbError::message(err))
  }
  if groups.length() != 1 {
    fail("the group must be persisted")
  }
  ignore(client.get("/admin/groups").assert_status(200).assert_text_contains("Writers"))
}

///|
async test "badges render, grant and revoke" {
  let fixture = open_fixture(".test_tmp/community_badges")
  let client = fixture.client
  let directory = client.get("/badges").assert_status(200).text()
  for needle in ["Welcome", "Appreciated", "Leader", "Badges"] {
    if !directory.contains(needle) {
      fail("badge directory is missing " + needle)
    }
  }
  ignore(login(client, "moon", demo_password))
  ignore(client.get("/admin/badges").assert_status(403))
  ignore(login(client, "admin", demo_password))
  let admin_page = client.get("/admin/badges").assert_status(200)
  let token = csrf_of(admin_page.text())
  let badges = fixture.state.repo().all(
    @model.badge_model(),
    conditions=[@record.where_eq("slug", @record.Text("appreciated"))],
  ) catch {
    err => abort("badges: " + @record.DbError::message(err))
  }
  let badge_id = badges[0].id
  let moon = user_row(fixture, "moon")
  ignore(client.post_form("/admin/badges/grant", [
    ("badge_id", badge_id.to_string()),
    ("username", "moon"),
    ("_csrf", token),
  ]).assert_status(303))
  let profile = client.get("/u/moon").assert_status(200).text()
  if !profile.contains("Appreciated") {
    fail("the profile must list granted badges")
  }
  let revoked = client.post_form(
    "/admin/badges/" + badge_id.to_string() + "/users/" + moon.id.to_string(),
    [("_method", "delete"), ("_csrf", token)],
  )
  expect_status("revoke", revoked, 303)
  let after = client.get("/u/moon").assert_status(200).text()
  if after.contains("Appreciated") {
    fail("revoked badges disappear from the profile")
  }
}

///|
async test "directory, trust levels and user cards" {
  let fixture = open_fixture(".test_tmp/community_directory")
  let client = fixture.client
  let directory = client.get("/u").assert_status(200).text()
  for needle in [
    "Members",
    "admin",
    "ruby",
    "moon",
    "directory-card",
    "aria-label=\"Time\"",
    "aria-label=\"Sort by\"",
  ] {
    if !directory.contains(needle) {
      fail("directory is missing " + needle)
    }
  }
  ignore(
    client.get("/u?order=likes&period=all").assert_status(200).assert_text_contains("directory-card"),
  )
  let card = client.get("/u/ruby/card.json").assert_status(200).text()
  for needle in ["\"username\":\"ruby\"", "\"trust_name\"", "\"badges\"", "\"groups\""] {
    if !card.contains(needle) {
      fail("user card is missing " + needle)
    }
  }
  let profile = client.get("/u/ruby").assert_status(200).text()
  for needle in ["Trust", "Groups", "Badges", "Community Team"] {
    if !profile.contains(needle) {
      fail("profile is missing " + needle)
    }
  }
  let admin = client.get("/u/admin").assert_status(200).text()
  if !admin.contains("Leader") {
    fail("the admin keeps the seeded leader badge")
  }
}

///|
async test "notification preferences suppress inbox entries" {
  let fixture = open_fixture(".test_tmp/community_prefs")
  let client = fixture.client
  ignore(login(client, "moon", demo_password))
  let page = client.get("/preferences/notifications").assert_status(200)
  if !page.text().contains("Email digest") {
    fail("the notification preferences page must render")
  }
  let token = csrf_of(page.text())
  let saved = client.post_form("/preferences/notifications", [
    ("_method", "patch"),
    ("notify_replied", "1"),
    ("notify_mentioned", "1"),
    ("notify_flagged", "1"),
    ("notify_badge_granted", "1"),
    ("email_level", "0"),
    ("_csrf", token),
  ])
  expect_status("save preferences", saved, 303)
  let moon = user_row(fixture, "moon")
  if moon.email_level != 0L || !moon.notification_prefs.contains("liked") {
    fail("preferences must persist the disabled like notification")
  }
  // Ruby likes a post written by moon; moon has likes turned off.
  let before = notification_count(fixture, moon.id)
  ignore(login(client, "ruby", demo_password))
  let post_id = post_id_of(fixture, 2L, 3L)
  let like_token = csrf_from(client, architecture_path)
  ignore(
    client.post_form(
      architecture_path + "/posts/" + post_id.to_string() + "/like",
      [("_csrf", like_token)],
    ).assert_status(303),
  )
  if notification_count(fixture, moon.id) != before {
    fail("a disabled notification type must not create an inbox entry")
  }
}

///|
async test "drafts autosave, restore and delete" {
  let fixture = open_fixture(".test_tmp/community_drafts")
  let client = fixture.client
  ignore(login(client, "admin", demo_password))
  let token = csrf_from(client, "/t/new")
  let saved = client.post_form("/drafts", [
    ("draft_key", "new_topic"),
    ("title", "Half written title"),
    ("raw", "Body **draft**."),
    ("_csrf", token),
  ])
  ignore(saved.assert_status(200).assert_text_contains("\"saved\":true"))
  ignore(client.get("/t/new").assert_status(200).assert_text_contains("Half written title"))
  ignore(client.get("/drafts").assert_status(200).assert_text_contains("Half written title"))
  let cleared = client.post_form("/drafts", [
    ("draft_key", "new_topic"),
    ("title", ""),
    ("raw", ""),
    ("_csrf", token),
  ])
  ignore(cleared.assert_status(200).assert_text_contains("\"saved\":false"))
  let rows = fixture.state.repo().all(@model.draft_model()) catch {
    err => abort("drafts: " + @record.DbError::message(err))
  }
  if !rows.is_empty() {
    fail("clearing the composer deletes the draft")
  }
  ignore(client.get("/drafts").assert_status(200).assert_text_contains("No drafts yet."))
}

///|
async test "preview, autocomplete and notification json respond" {
  let fixture = open_fixture(".test_tmp/community_json")
  let client = fixture.client
  ignore(login(client, "admin", demo_password))
  let token = csrf_from(client, "/t/new")
  let preview = client.post_form("/preview", [
    ("raw", "Hello **world** and `code`."),
    ("_csrf", token),
  ])
  ignore(preview.assert_status(200))
  for needle in ["<strong>world</strong>", "<code>code</code>", "\"words\""] {
    if !preview.text().contains(needle) {
      fail("preview is missing " + needle)
    }
  }
  let suggestions = client.get("/search/autocomplete?q=mo").assert_status(200)
  for needle in ["@moon", "\"items\"", "\"kind\""] {
    if !suggestions.text().contains(needle) {
      fail("autocomplete is missing " + needle)
    }
  }
  ignore(client.get("/search/autocomplete").assert_status(200).assert_text_contains("\"items\":[]"))
  let inbox = client.get("/notifications.json").assert_status(200).text()
  for needle in ["\"unread\"", "\"items\"", "\"summary\""] {
    if !inbox.contains(needle) {
      fail("notification json is missing " + needle)
    }
  }
  let router = @server.router(fixture.state) catch {
    err => abort("router: " + @core.error_message(err))
  }
  let anonymous = @test.TestClient::new(router.to_handler())
  ignore(anonymous.get("/notifications.json").assert_status(401))
}

///|
async test "listing fragments power infinite scrolling" {
  let fixture = open_fixture(".test_tmp/community_partial")
  let client = fixture.client
  let page = client.get("/latest").assert_status(200).text()
  if !page.contains("data-next-url") {
    fail("listings must expose the next page url")
  }
  let fragment = client.get("/latest?partial=1").assert_status(200).text()
  if !fragment.contains("topic-row") || fragment.contains("<html") {
    fail("the partial listing must be a bare fragment")
  }
  let empty = client.get("/latest?partial=1&page=9").assert_status(200).text()
  if empty.contains("topic-row") {
    fail("a page past the end has no rows")
  }
}
