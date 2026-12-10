//! Topic timers, wiki posts and staff whispers.

///
async test "a moderator can schedule and cancel an automatic topic close" {
  let fixture = open_fixture(".test_tmp/automation_timer")
  let client = fixture.client
  ignore(login(client, "ruby", demo_password))
  let token = csrf_from(client, architecture_path)
  let scheduled = client.post_form(architecture_path + "/timer", [
    ("action", "schedule"),
    ("hours", "24"),
    ("_csrf", token),
  ])
  expect_status("schedule timer", scheduled, 303)

  let timers = fixture.state.repo().all(
    @gen.topic_timer_model(),
    conditions=[@record.where_eq("topic_id", @record.Int64(2L))],
  )
  if timers.length() != 1 {
    fail("expected one close timer")
  }
  if timers[0].timer_type != "close" || timers[0].user_id != 2L {
    fail("timer must be a close timer created by the moderator")
  }

  let page = client.get(architecture_path).assert_status(200).text()
  if !page.contains("auto-closes") {
    fail("the topic page must show the pending auto-close badge")
  }
  if !page.contains("Cancel auto-close") {
    fail("staff must see a cancel timer control")
  }

  let cancel_token = csrf_from(client, architecture_path)
  ignore(
    client.post_form(architecture_path + "/timer", [
      ("action", "cancel"),
      ("_csrf", cancel_token),
    ]).assert_status(303),
  )
  let remaining = fixture.state.repo().all(
    @gen.topic_timer_model(),
    conditions=[@record.where_eq("topic_id", @record.Int64(2L))],
  )
  if !remaining.is_empty() {
    fail("cancelling must remove the timer")
  }
}

///
async test "a member cannot schedule a topic timer" {
  let fixture = open_fixture(".test_tmp/automation_timer_forbidden")
  let client = fixture.client
  ignore(login(client, "moon", demo_password))
  let token = csrf_from(client, architecture_path)
  ignore(
    client.post_form(architecture_path + "/timer", [
      ("action", "schedule"),
      ("hours", "24"),
      ("_csrf", token),
    ]).assert_status(403),
  )
  let timers = fixture.state.repo().all(@gen.topic_timer_model())
  if !timers.is_empty() {
    fail("a member must not be able to schedule timers")
  }
}

///
async test "due timers close topics on the next visit" {
  let fixture = open_fixture(".test_tmp/automation_due_timer")
  let client = fixture.client
  ignore(login(client, "ruby", demo_password))
  let token = csrf_from(client, architecture_path)
  ignore(
    client.post_form(architecture_path + "/timer", [
      ("action", "schedule"),
      ("hours", "24"),
      ("_csrf", token),
    ]).assert_status(303),
  )
  ignore(
    fixture.state.repo().execute(
      "UPDATE topic_timers SET execute_at = ? WHERE topic_id = ?",
      [@record.Int64(fixed_now - 1000000L), @record.Int64(2L)],
    ),
  )
  ignore(client.get("/latest").assert_status(200))
  let topic = topic_row(fixture, 2L)
  if !topic.closed {
    fail("a due timer must close its topic")
  }
  let timers = fixture.state.repo().all(
    @gen.topic_timer_model(),
    conditions=[@record.where_eq("topic_id", @record.Int64(2L))],
  )
  if !timers.is_empty() {
    fail("a fired timer must be removed")
  }
  let logs = fixture.state.repo().all(
    @gen.staff_log_model(),
    conditions=[@record.where_eq("action", @record.Text("timer_close"))],
  )
  if logs.is_empty() {
    fail("the automatic close must be recorded in the staff log")
  }
}

///
async test "staff can toggle wiki posts and trusted members can edit them" {
  let fixture = open_fixture(".test_tmp/automation_wiki")
  let client = fixture.client
  ignore(login(client, "admin", demo_password))
  let admin_token = csrf_from(client, welcome_path)
  let post = fixture.state.repo().all(
    @gen.post_model(),
    conditions=[@record.where_eq("topic_id", @record.Int64(1L))],
  )
  let post_id = match post {
    [first, ..] => first.id
    [] => abort("welcome post missing")
  }
  ignore(
    client.post_form("/posts/" + post_id.to_string() + "/wiki", [
      ("_csrf", admin_token),
    ]).assert_status(303),
  )
  let wiki_post = fixture.state.repo().find(@gen.post_model(), post_id)
  match wiki_post {
    Some(row) => if !row.wiki { fail("wiki flag must be set") }
    None => fail("post missing")
  }

  // The member (trust level 1) can open the edit form for a wiki post.
  ignore(login(client, "moon", demo_password))
  ignore(client.get("/posts/" + post_id.to_string() + "/edit").assert_status(200))
}

///
async test "whispers are visible to staff and hidden from members" {
  let fixture = open_fixture(".test_tmp/automation_whisper")
  let client = fixture.client
  ignore(login(client, "ruby", demo_password))
  let token = csrf_from(client, architecture_path)
  ignore(
    client.post_form(architecture_path + "/posts", [
      ("raw", "A staff-only whisper about this topic."),
      ("whisper", "1"),
      ("_csrf", token),
    ]).assert_status(303),
  )
  let whisper = fixture.state.repo().all(
    @gen.post_model(),
    conditions=[
      @record.where_eq("topic_id", @record.Int64(2L)),
      @record.where_eq("post_type", @record.Int64(4L)),
    ],
  )
  if whisper.length() != 1 {
    fail("expected one whisper post")
  }

  let staff_page = client.get(architecture_path).assert_status(200).text()
  if !staff_page.contains("A staff-only whisper about this topic.") {
    fail("staff must see whispers")
  }
  ignore(login(client, "moon", demo_password))
  let member_page = client.get(architecture_path).assert_status(200).text()
  if member_page.contains("A staff-only whisper about this topic.") {
    fail("members must not see whispers")
  }
}
