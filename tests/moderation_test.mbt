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

///|
async test "watched words filter content and new accounts await approval" {
  let fixture = open_fixture(".test_tmp/moderation_words_approval")
  let client = fixture.client
  ignore(login(client, "admin", demo_password))
  let token = csrf_from(client, "/admin/watched-words")
  ignore(
    client.post_form("/admin/watched-words", [
      ("word", "badword"),
      ("action", "censor"),
      ("replacement", ""),
      ("_csrf", token),
    ]).assert_status(303),
  )
  ignore(
    client.post_form("/admin/watched-words", [
      ("word", "spammy"),
      ("action", "block"),
      ("replacement", ""),
      ("_csrf", token),
    ]).assert_status(303),
  )
  ignore(
    client.post_form("/admin/watched-words", [
      ("word", "watchme"),
      ("action", "flag"),
      ("replacement", ""),
      ("_csrf", token),
    ]).assert_status(303),
  )
  let words_page = client.get("/admin/watched-words").assert_status(200).text()
  for needle in ["badword", "spammy", "watchme"] {
    if !words_page.contains(needle) {
      fail("the watched word list is missing " + needle)
    }
  }
  let blocked = client.post_form("/t", [
    ("title", "A blocked topic title"),
    ("raw", "This contains spammy language."),
    ("category_id", "2"),
    ("_csrf", csrf_from(client, "/t/new")),
  ])
  expect_status("blocked word", blocked, 422)
  let created = client.post_form("/t", [
    ("title", "A censored topic title"),
    ("raw", "badword watchme content"),
    ("category_id", "2"),
    ("_csrf", csrf_from(client, "/t/new")),
  ])
  ignore(created.assert_status(303))
  let topics = fixture.state.repo().all(
    @model.topic_model(),
    conditions=[@record.where_eq("title", @record.Text("A censored topic title"))],
  ) catch {
    err => abort("topics: " + @record.DbError::message(err))
  }
  if topics.length() != 1 {
    fail("the censored topic must be stored")
  }
  let posts = fixture.state.repo().all(
    @model.post_model(),
    conditions=[@record.where_eq("topic_id", @record.Int64(topics[0].id))],
  ) catch {
    err => abort("posts: " + @record.DbError::message(err))
  }
  if posts[0].raw != "******* watchme content" {
    fail("watched words must censor the stored raw body")
  }
  let signup = client.get("/signup").assert_status(200)
  ignore(
    client.post_form("/users", [
      ("username", "newbie"),
      ("email", "newbie@forum.local"),
      ("password", "newbie-password"),
      ("_csrf", csrf_of(signup.text())),
    ]).assert_status(303),
  )
  let denied = client.post_form("/t", [
    ("title", "A topic before approval"),
    ("raw", "This post should wait for a moderator."),
    ("category_id", "2"),
    ("_csrf", csrf_from(client, "/t/new")),
  ])
  expect_status("unapproved posting", denied, 403)
  ignore(login(client, "admin", demo_password))
  let users_page = client.get("/admin/users").assert_status(200).text()
  if !users_page.contains("pending approval") || !users_page.contains("Approve") {
    fail("the admin must see accounts awaiting approval")
  }
  let newbie = user_row(fixture, "newbie")
  ignore(
    client.post_form("/admin/users/" + newbie.id.to_string() + "/approve", [
      ("_csrf", csrf_from(client, "/admin/users")),
    ]).assert_status(303),
  )
  ignore(login(client, "newbie", "newbie-password"))
  let first = client.post_form("/t", [
    ("title", "My first approved topic"),
    ("raw", "This first post waits for a moderator."),
    ("category_id", "2"),
    ("_csrf", csrf_from(client, "/t/new")),
  ])
  ignore(first.assert_status(303))
  let queued = fixture.state.repo().all(
    @model.reviewable_model(),
    conditions=[@record.where_eq("reason", @record.Text("queued_post"))],
  ) catch {
    err => abort("reviewables: " + @record.DbError::message(err))
  }
  if queued.length() != 1 {
    fail("the first approved post must be queued")
  }
  ignore(login(client, "admin", demo_password))
  let queue = client.get("/admin/flags").assert_status(200).text()
  if !queue.contains("queued_post") || !queue.contains("watched_word") {
    fail("the review queue must mix queued posts and watched words")
  }
  ignore(
    client.post_form("/admin/flags/" + queued[0].id.to_string(), [
      ("decision", "agree"),
      ("_csrf", csrf_of(queue)),
    ]).assert_status(303),
  )
  let queued_post = fixture.state.repo().find(@model.post_model(), queued[0].target_id) catch {
    err => abort("post: " + @record.DbError::message(err))
  }
  match queued_post {
    Some(post) =>
      if post.deleted {
        fail("approving a queued post must publish it")
      }
    None => fail("the queued post disappeared")
  }
}
