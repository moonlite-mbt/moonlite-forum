//! Silences, suspensions and the staff action log.

///|
async test "silenced users can read but not post" {
  let fixture = open_fixture(".test_tmp/moderation_silence")
  let client = fixture.client
  ignore(login(client, "admin", demo_password))
  let moon = user_row(fixture, "moon")
  let token = csrf_from(client, "/admin/users")
  let silenced = client.post_form(
    "/admin/users/" + moon.id.to_string() + "/sanction",
    [
      ("action", "silence"),
      ("hours", "24"),
      ("reason", "test silence"),
      ("_csrf", token),
    ],
  )
  expect_status("silence", silenced, 303)
  if user_row(fixture, "moon").silenced_until <= 0L {
    fail("the silence must persist a deadline")
  }
  ignore(login(client, "moon", demo_password))
  ignore(client.get("/latest").assert_status(200))
  ignore(
    client.post_form(architecture_path + "/posts", [
      ("raw", "silenced reply"),
      ("_csrf", csrf_from(client, architecture_path)),
    ]).assert_status(403),
  )
  ignore(
    client.post_form("/my/messages", [
      ("recipients", "ruby"),
      ("title", "Should not send"),
      ("raw", "blocked"),
      ("_csrf", csrf_from(client, "/my/messages/new")),
    ]).assert_status(403),
  )
  ignore(login(client, "admin", demo_password))
  let admin_token = csrf_from(client, "/admin/users")
  ignore(
    client.post_form(
      "/admin/users/" + moon.id.to_string() + "/sanction",
      [("action", "unsilence"), ("_csrf", admin_token)],
    ).assert_status(303),
  )
  ignore(login(client, "moon", demo_password))
  ignore(
    client.post_form(architecture_path + "/posts", [
      ("raw", "after the silence"),
      ("_csrf", csrf_from(client, architecture_path)),
    ]).assert_status(303),
  )
}

///|
async test "suspended users cannot sign in and staff actions are logged" {
  let fixture = open_fixture(".test_tmp/moderation_suspend")
  let client = fixture.client
  ignore(login(client, "admin", demo_password))
  let moon = user_row(fixture, "moon")
  let token = csrf_from(client, "/admin/users")
  ignore(
    client.post_form(
      "/admin/users/" + moon.id.to_string() + "/sanction",
      [
        ("action", "suspend"),
        ("hours", "48"),
        ("reason", "test suspend"),
        ("_csrf", token),
      ],
    ).assert_status(303),
  )
  let attempted = login(client, "moon", demo_password)
  expect_status("suspended login", attempted, 403)
  // Non staff cannot sanction and staff can read the log.
  let signup = client.get("/signup").assert_status(200)
  ignore(
    client.post_form("/users", [
      ("username", "outsider"),
      ("email", "outsider@forum.local"),
      ("password", "outsider-pass-1"),
      ("_csrf", csrf_of(signup.text())),
    ]).assert_status(303),
  )
  ignore(
    client.post_form(
      "/admin/users/" + moon.id.to_string() + "/sanction",
      [("action", "unsilence"), ("_csrf", csrf_from(client, "/login"))],
    ).assert_status(403),
  )
  ignore(login(client, "admin", demo_password))
  let logs = client.get("/admin/logs").assert_status(200).text()
  for needle in ["Staff log", "suspend_user", "moon", "test suspend"] {
    if !logs.contains(needle) {
      fail("the staff log is missing " + needle)
    }
  }
}

///|
async test "weighted flags feed the review queue and auto hide posts" {
  let fixture = open_fixture(".test_tmp/moderation_review")
  let client = fixture.client
  let target = post_id_of(fixture, 1L, 2L)
  ignore(login(client, "moon", demo_password))
  ignore(
    client.post_form("/posts/" + target.to_string() + "/flag", [
      ("reason", "inappropriate"),
      ("_csrf", csrf_from(client, welcome_path)),
    ]).assert_status(303),
  )
  ignore(login(client, "admin", demo_password))
  ignore(
    client.post_form("/posts/" + target.to_string() + "/flag", [
      ("reason", "spam"),
      ("_csrf", csrf_from(client, welcome_path)),
    ]).assert_status(303),
  )
  let flags = fixture.state.repo().all(@model.flag_model()) catch {
    err => abort("flags: " + @record.DbError::message(err))
  }
  if flags.length() != 2 {
    fail("both flags must be stored")
  }
  let mut moon_weight = 0L
  let mut admin_weight = 0L
  for flag in flags {
    if flag.reason == "inappropriate" {
      moon_weight = flag.weight
    }
    if flag.reason == "spam" {
      admin_weight = flag.weight
    }
  }
  if moon_weight != 2L || admin_weight != 9L {
    fail("reason and trust must determine flag weight")
  }
  let flagged = fixture.state.repo().find(@model.post_model(), target) catch {
    err => abort("post: " + @record.DbError::message(err))
  }
  match flagged {
    Some(post) =>
      if !post.deleted {
        fail("a high score must auto hide the post")
      }
    None => fail("the flagged post disappeared")
  }
  let reviewables = fixture.state.repo().all(@model.reviewable_model()) catch {
    err => abort("reviewables: " + @record.DbError::message(err))
  }
  if reviewables.length() != 2 {
    fail("every flag must create a reviewable")
  }
  let queue = client.get("/admin/flags").assert_status(200).text()
  if !queue.contains("reported by moon") || !queue.contains("score 2") {
    fail("the review queue must show reporters and scores")
  }
  let moon = user_row(fixture, "moon")
  let moon_flag = flags[0].user_id == moon.id
  let moon_flag_id = if moon_flag { flags[0].id } else { flags[1].id }
  let mut pending_id = 0L
  for item in reviewables {
    if item.flag_id == moon_flag_id {
      pending_id = item.id
    }
  }
  let claim_token = csrf_from(client, "/admin/flags")
  ignore(
    client.post_form("/admin/flags/" + pending_id.to_string() + "/claim", [
      ("_csrf", claim_token),
    ]).assert_status(303),
  )
  let claimed = client.get("/admin/flags").assert_status(200).text()
  if !claimed.contains("Claimed by admin") {
    fail("the review item must be claimed")
  }
  let review_token = csrf_of(claimed)
  ignore(
    client.post_form("/admin/flags/" + pending_id.to_string(), [
      ("decision", "agree"),
      ("_csrf", review_token),
    ]).assert_status(303),
  )
  let handled = fixture.state.repo().find(@model.reviewable_model(), pending_id) catch {
    err => abort("reviewable: " + @record.DbError::message(err))
  }
  match handled {
    Some(item) =>
      if item.status != "agreed" {
        fail("agreeing must resolve the reviewable")
      }
    None => fail("reviewable disappeared")
  }
  ignore(login(client, "moon", demo_password))
  ignore(
    client.post_form("/u/ruby/flag", [
      ("reason", "spam"),
      ("_csrf", csrf_from(client, "/u/ruby")),
    ]).assert_status(303),
  )
  ignore(
    client.post_form(architecture_path + "/flag", [
      ("reason", "off_topic"),
      ("_csrf", csrf_from(client, architecture_path)),
    ]).assert_status(303),
  )
  ignore(login(client, "admin", demo_password))
  let mixed = client.get("/admin/flags").assert_status(200).text()
  if !mixed.contains("user:") || !mixed.contains("topic:") {
    fail("the review queue must include user and topic flags")
  }
}
