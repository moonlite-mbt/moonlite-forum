//! End-to-end tests for Milestone 1: topic timeline scrubber, post jumps,
//! permalink share & reply drawers, solved answers, multi-emoji reactions,
//! bookmark notes & timed reminders, plus PM and hidden-category isolation.

///|
fn topic_id_from_location(location : String) -> Int64 {
  let mut last = ""
  for part in location.split("/") {
    if !part.is_empty() {
      last = part.to_owned()
    }
  }
  match @server.parse_int64(last) {
    Some(id) => id
    None => abort("expected topic id in location: " + location)
  }
}

///|
async test "topic timeline scrubber, ?post=N jump, parent summary and replies drawer isolation" {
  let fixture = open_fixture(".test_tmp/interactions_timeline")
  let client = fixture.client
  // Create a direct reply to post #1 so both parent preview and replies drawer render.
  ignore(login(client, "moon", demo_password))
  let arch_tok = csrf_from(client, architecture_path)
  expect_status(
    "threaded reply to p1",
    client.post_form(architecture_path + "/posts", [
      ("raw", "Threaded reply pointing at post number one."),
      ("reply_to", "1"),
      ("_csrf", arch_tok),
    ]),
    303,
  )
  // Topic page includes timeline scrubber, share controls and reply UI.
  let seeded_html = client.get(architecture_path).assert_status(200).text()
  for needle in [
    "timeline-scrubber",
    "timeline-jump-form",
    "data-share-post",
    "post-replies-toggle",
    "reply-parent-toggle",
  ] {
    if !seeded_html.contains(needle) {
      fail("topic page missing " + needle)
    }
  }
  // Parent post summary & replies JSON work for public posts.
  let sum1 = client.get(architecture_path + "/posts/1/summary.json").assert_status(200)
  match sum1.json() {
    Some(Object(obj)) =>
      match obj.get("post_number") {
        Some(Number(n, ..)) =>
          if n.to_int() != 1 {
            fail("expected post_number 1 in summary.json")
          }
        _ => fail("missing post_number in summary.json")
      }
    _ => fail("expected JSON object from summary.json")
  }
  let rep1 = client.get(architecture_path + "/posts/1/replies.json").assert_status(200)
  match rep1.json() {
    Some(Object(obj)) =>
      match obj.get("replies") {
        Some(Array(items)) =>
          if items.is_empty() {
            fail("expected at least one direct reply to post #1")
          }
        _ => fail("expected replies array in replies.json")
      }
    _ => fail("expected JSON object from replies.json")
  }

  // Create a topic with 22 replies to verify ?post=22 jumps directly to page 2.
  let new_csrf = csrf_from(client, "/t/new")
  let created = client.post_form("/t", [
    ("title", "Long conversation pagination verification topic"),
    ("category_id", "2"),
    ("raw", "Opening post number one for long pagination testing."),
    ("_csrf", new_csrf),
  ])
  expect_status("create long topic", created, 303)
  let long_path = match created.header("location") {
    Some(loc) => loc
    None => fail("missing created topic redirect")
  }
  let long_id = topic_id_from_location(long_path)
  let mut i = 2
  while i <= 23 {
    let body = "Reply body number " + i.to_string() + " for timeline jump verification."
    let at = fixed_now + i.to_int64() * 1000000L
    ignore(
      fixture.state.repo().execute(
        "INSERT INTO posts (topic_id, user_id, post_number, raw, cooked, reply_to_post_number, like_count, reads, word_count, version, deleted, created_at, updated_at, wiki, post_type) VALUES (?, 3, ?, ?, ?, 0, 0, 0, 8, 1, FALSE, ?, ?, FALSE, 1)",
        [
          @record.Int64(long_id),
          @record.Int64(i.to_int64()),
          @record.Text(body),
          @record.Text("<p>" + body + "</p>"),
          @record.TimestampUtc(at),
          @record.TimestampUtc(at),
        ],
      ),
    )
    i = i + 1
  }
  ignore(
    fixture.state.repo().execute(
      "UPDATE topics SET posts_count = 23, reply_count = 22, highest_post_number = 23 WHERE id = ?",
      [@record.Int64(long_id)],
    ),
  )
  let jumped = client.get(long_path + "?post=22").assert_status(200).text()
  if !jumped.contains("id=\"post-22\"") || !jumped.contains("Reply body number 22") {
    fail("?post=22 must land directly on page 2 containing post #22")
  }
  if jumped.contains("id=\"post-1\"") {
    fail("?post=22 must not remain on page 1")
  }

  // Whisper replies are visible to staff and hidden from non-staff & anonymous viewers.
  let staff_client = @test.TestClient::new(fixture.client.handler)
  ignore(login(staff_client, "ruby", demo_password))
  let staff_csrf = csrf_from(staff_client, architecture_path)
  let whisper_resp = staff_client.post_form(architecture_path + "/posts", [
    ("raw", "Confidential moderator whisper note."),
    ("reply_to", "1"),
    ("whisper", "1"),
    ("_csrf", staff_csrf),
  ])
  expect_status("create whisper", whisper_resp, 303)
  let whisper_posts = fixture.state.repo().all(
    @gen.post_model(),
    conditions=[
      @record.where_eq("topic_id", @record.Int64(2L)),
      @record.where_eq("post_type", @record.Int64(4L)),
    ],
    limit=Some(1),
  )
  let whisper_num = match whisper_posts {
    [p, ..] => p.post_number
    [] => fail("expected whisper post row")
  }
  // Staff sees whisper in summary.json & replies.json.
  ignore(
    staff_client.get(
      architecture_path + "/posts/" + whisper_num.to_string() + "/summary.json",
    ).assert_status(200),
  )
  let staff_replies = staff_client.get(architecture_path + "/posts/1/replies.json").assert_status(200).text()
  if !staff_replies.contains("Confidential moderator whisper note.") {
    fail("staff replies.json must include whisper reply")
  }
  // Regular member & anonymous must get 404 on whisper summary/replies and not see it in parent replies.
  ignore(
    client.get(
      architecture_path + "/posts/" + whisper_num.to_string() + "/summary.json",
    ).assert_status(404),
  )
  let member_replies = client.get(architecture_path + "/posts/1/replies.json").assert_status(200).text()
  if member_replies.contains("Confidential moderator whisper note.") {
    fail("non-staff replies.json must exclude whisper replies")
  }

  // Hidden category topics reject outsider summary/replies/bookmark/watch/react/accept with 404.
  let repo = fixture.state.repo()
  let grp_id = match repo.insert(@gen.group_model(), {
    id: 0L,
    name: "SecretGroup",
    slug: "secretgroup",
    color: "0088CC",
    bio: "",
    visibility: 0L,
    member_count: 1L,
    created_at: fixed_now,
  }) {
    Some(id) => id
    None => fail("insert secret group")
  }
  ignore(
    repo.insert(@gen.category_group_model(), {
      id: 0L,
      category_id: 1L,
      group_id: grp_id,
      permission: "see",
    }),
  )
  let p1_welcome = post_id_of(fixture, 1L, 1L)
  let moon_tok = csrf_from(client, architecture_path)
  ignore(client.get(welcome_path + "/posts/1/summary.json").assert_status(404))
  ignore(client.get(welcome_path + "/posts/1/replies.json").assert_status(404))
  ignore(client.post_form(welcome_path + "/bookmark", [("_csrf", moon_tok)]).assert_status(404))
  ignore(client.post_form(welcome_path + "/watch", [("_csrf", moon_tok)]).assert_status(404))
  ignore(
    client.post_form(
      welcome_path + "/posts/" + p1_welcome.to_string() + "/react",
      [("reaction", "heart"), ("_csrf", moon_tok)],
    ).assert_status(404),
  )
  ignore(
    client.post_form(
      welcome_path + "/posts/" + p1_welcome.to_string() + "/accept",
      [("_csrf", moon_tok)],
    ).assert_status(404),
  )

  // Private messages strictly isolate non-participants.
  let pm_tok = csrf_from(staff_client, "/my/messages/new")
  let pm_created = staff_client.post_form("/my/messages", [
    ("recipients", "admin"),
    ("title", "Staff only DM"),
    ("raw", "Private message content that moon cannot access."),
    ("_csrf", pm_tok),
  ])
  expect_status("create PM", pm_created, 303)
  let pm_path = match pm_created.header("location") {
    Some(loc) => loc
    None => fail("missing PM redirect")
  }
  let pm_tid = topic_id_from_location(pm_path)
  let pm_p1 = post_id_of(fixture, pm_tid, 1L)
  ignore(client.get(pm_path + "/posts/1/summary.json").assert_status(404))
  ignore(client.get(pm_path + "/posts/1/replies.json").assert_status(404))
  ignore(client.post_form(pm_path + "/bookmark", [("_csrf", moon_tok)]).assert_status(404))
  ignore(
    client.post_form(
      pm_path + "/posts/" + pm_p1.to_string() + "/react",
      [("reaction", "heart"), ("_csrf", moon_tok)],
    ).assert_status(404),
  )
}

///|
async test "solved answers lifecycle, permissions, filters, delete cleanup, badges and directory" {
  let fixture = open_fixture(".test_tmp/interactions_solved")
  let author_client = fixture.client
  // Sign up a third member so we can verify 403 for unrelated users cleanly.
  let helper_client = @test.TestClient::new(fixture.client.handler)
  let helper_csrf = csrf_from(helper_client, "/signup")
  expect_status(
    "signup helper",
    helper_client.post_form("/users", [
      ("username", "solverone"),
      ("name", "Solver One"),
      ("email", "solverone@forum.local"),
      ("password", "super-secret-1"),
      ("_csrf", helper_csrf),
    ]),
    303,
  )
  ignore(
    fixture.state.repo().execute(
      "UPDATE users SET approved = 1, trust_level = 1 WHERE username = 'solverone'",
      [],
    ),
  )

  ignore(login(author_client, "moon", demo_password))
  let new_tok = csrf_from(author_client, "/t/new")
  let created = author_client.post_form("/t", [
    ("title", "How do I configure custom backups?"),
    ("category_id", "2"),
    ("raw", "Looking for the recommended backup workflow."),
    ("_csrf", new_tok),
  ])
  expect_status("create question topic", created, 303)
  let q_path = match created.header("location") {
    Some(loc) => loc
    None => fail("missing question topic redirect")
  }
  let q_id = topic_id_from_location(q_path)

  // Reply #2 by ruby and reply #3 by solverone.
  let ruby_client = @test.TestClient::new(fixture.client.handler)
  ignore(login(ruby_client, "ruby", demo_password))
  let ruby_tok = csrf_from(ruby_client, q_path)
  expect_status(
    "ruby reply",
    ruby_client.post_form(q_path + "/posts", [
      ("raw", "Use sqlite backup command followed by checksum verify."),
      ("_csrf", ruby_tok),
    ]),
    303,
  )
  let helper_q_tok = csrf_from(helper_client, q_path)
  expect_status(
    "helper reply",
    helper_client.post_form(q_path + "/posts", [
      ("raw", "Alternative approach using pg_dump snapshots."),
      ("_csrf", helper_q_tok),
    ]),
    303,
  )
  let p2 = post_id_of(fixture, q_id, 2L)
  let p3 = post_id_of(fixture, q_id, 3L)

  // Unrelated member cannot accept a solution.
  ignore(
    helper_client.post_form(
      q_path + "/posts/" + p2.to_string() + "/accept",
      [("_csrf", helper_q_tok)],
    ).assert_status(403),
  )

  // Author marks post #2 (ruby) as accepted solution.
  let moon_tok = csrf_from(author_client, q_path)
  expect_status(
    "accept solution p2",
    author_client.post_form(
      q_path + "/posts/" + p2.to_string() + "/accept",
      [("_csrf", moon_tok)],
    ),
    303,
  )
  if topic_row(fixture, q_id).accepted_post_id != p2 {
    fail("topic accepted_post_id must point to post #2")
  }
  let rubys = fixture.state.repo().all(
    @gen.user_model(),
    conditions=[@record.where_eq("username", @record.Text("ruby"))],
    limit=Some(1),
  )
  match rubys {
    [ruby_user, ..] => {
      if ruby_user.solutions_count != 1L {
        fail("expected ruby solutions_count = 1, got " + ruby_user.solutions_count.to_string())
      }
      if notification_count(fixture, ruby_user.id) < 1L {
        fail("expected solved notification for ruby")
      }
    }
    [] => fail("ruby missing")
  }
  let q_html = author_client.get(q_path).assert_status(200).text()
  for needle in ["accepted-solution-card", "post-solved", "topic-solved-badge"] {
    if !q_html.contains(needle) {
      fail("solved topic page missing " + needle)
    }
  }
  // Listings filter correctly on ?status=solved and ?status=unsolved.
  let solved_list = author_client.get("/latest?status=solved").assert_status(200).text()
  if !solved_list.contains("How do I configure custom backups?") ||
    solved_list.contains("Welcome to the MoonLite forum") {
    fail("status=solved filter mismatch")
  }
  let unsolved_list = author_client.get("/latest?status=unsolved").assert_status(200).text()
  if unsolved_list.contains("How do I configure custom backups?") ||
    !unsolved_list.contains("Welcome to the MoonLite forum") {
    fail("status=unsolved filter mismatch")
  }
  // Badge "first_solution" was granted to ruby; directory & profile expose solutions_count.
  let ruby_badges_html = author_client.get("/u/ruby").assert_status(200).text()
  if !ruby_badges_html.contains("First Solution") || !ruby_badges_html.contains("solutions") {
    fail("user profile must render First Solution badge and solutions stat")
  }
  let dir_html = author_client.get("/u?order=solutions").assert_status(200).text()
  if !dir_html.contains("ruby") {
    fail("directory ?order=solutions must load cleanly")
  }

  // Switch solution from post #2 (ruby) to post #3 (solverone) — updates both counters!
  expect_status(
    "switch solution p3",
    author_client.post_form(
      q_path + "/posts/" + p3.to_string() + "/accept",
      [("_csrf", moon_tok)],
    ),
    303,
  )
  if topic_row(fixture, q_id).accepted_post_id != p3 {
    fail("topic accepted_post_id must switch to p3")
  }
  match (fixture.state.repo().all(@gen.user_model(), conditions=[@record.where_eq("username", @record.Text("ruby"))], limit=Some(1))) {
    [u, ..] => if u.solutions_count != 0L { fail("ruby solutions_count must drop back to 0") }
    [] => fail("ruby missing")
  }
  match (fixture.state.repo().all(@gen.user_model(), conditions=[@record.where_eq("username", @record.Text("solverone"))], limit=Some(1))) {
    [u, ..] => if u.solutions_count != 1L { fail("solverone solutions_count must become 1") }
    [] => fail("solverone missing")
  }

  // Whisper post cannot be marked as accepted solution even by staff.
  expect_status(
    "ruby whisper reply",
    ruby_client.post_form(q_path + "/posts", [
      ("raw", "Internal mod whisper"),
      ("whisper", "1"),
      ("_csrf", ruby_tok),
    ]),
    303,
  )
  let whisper_id = post_id_of(fixture, q_id, 4L)
  ignore(
    ruby_client.post_form(
      q_path + "/posts/" + whisper_id.to_string() + "/accept",
      [("_csrf", ruby_tok)],
    ).assert_status(400),
  )

  // Deleting the currently accepted post #3 resets accepted_post_id and solutions_count.
  expect_status(
    "delete accepted post",
    helper_client.post_form("/posts/" + p3.to_string(), [
      ("_method", "delete"),
      ("_csrf", helper_q_tok),
    ]),
    303,
  )
  if topic_row(fixture, q_id).accepted_post_id != 0L {
    fail("deleting accepted post must reset topic accepted_post_id to 0")
  }
  match (fixture.state.repo().all(@gen.user_model(), conditions=[@record.where_eq("username", @record.Text("solverone"))], limit=Some(1))) {
    [u, ..] => if u.solutions_count != 0L { fail("deleting accepted post must decrement solverone solutions_count to 0") }
    [] => fail("solverone missing")
  }

  // Staff marks p2 and then explicitly unmarks via DELETE /accept.
  expect_status(
    "staff mark p2",
    ruby_client.post_form(
      q_path + "/posts/" + p2.to_string() + "/accept",
      [("_csrf", ruby_tok)],
    ),
    303,
  )
  if topic_row(fixture, q_id).accepted_post_id != p2 {
    fail("staff must be able to mark accepted answer")
  }
  expect_status(
    "unmark p2",
    author_client.post_form(
      q_path + "/posts/" + p2.to_string() + "/accept",
      [("_method", "delete"), ("_csrf", moon_tok)],
    ),
    303,
  )
  if topic_row(fixture, q_id).accepted_post_id != 0L {
    fail("unaccepting solution must clear accepted_post_id")
  }
}

///|
async test "multi-emoji reactions add, switch, remove, ajax json, validation and notifications" {
  let fixture = open_fixture(".test_tmp/interactions_reactions")
  let client = fixture.client
  ignore(login(client, "moon", demo_password))
  let tok = csrf_from(client, architecture_path)
  let p1 = post_id_of(fixture, 2L, 1L)
  let react_url = architecture_path + "/posts/" + p1.to_string() + "/react"

  // HTML POST adds reaction and notifies topic author (ruby).
  let before_notes = notification_count(fixture, 2L)
  expect_status(
    "add rocket reaction",
    client.post_form(react_url, [("reaction", "rocket"), ("_csrf", tok)]),
    303,
  )
  let topic_html = client.get(architecture_path).assert_status(200).text()
  if !topic_html.contains("🚀 1") || !topic_html.contains("reaction-chip-active") {
    fail("topic page must display active rocket reaction chip")
  }
  if notification_count(fixture, 2L) <= before_notes {
    fail("reacting must notify post author")
  }

  // Invalid reaction key is rejected cleanly.
  ignore(
    client.post_form(react_url, [("reaction", "banana"), ("_csrf", tok)]).assert_status(400),
  )

  // Accept: application/json client switches reaction (enforcing 1 reaction per user per post).
  let json_client = @test.TestClient::new(fixture.client.handler)
  ignore(login(json_client, "moon", demo_password))
  let json_tok = csrf_from(json_client, architecture_path)
  json_client.set_header("accept", "application/json")
  let switched = json_client.post_form(react_url, [
    ("reaction", "heart"),
    ("_csrf", json_tok),
  ]).assert_status(200)
  ignore(switched.assert_json_field("action", "switched").assert_json_field("reaction", "heart"))
  let rows_after_switch = fixture.state.repo().all(
    @gen.post_reaction_model(),
    conditions=[@record.where_eq("post_id", @record.Int64(p1))],
  )
  if rows_after_switch.length() != 1 || rows_after_switch[0].reaction != "heart" {
    fail("switching reaction must leave exactly one active reaction per user/post")
  }

  // Reacting with the same reaction again removes it cleanly.
  let removed = json_client.post_form(react_url, [
    ("reaction", "heart"),
    ("_csrf", json_tok),
  ]).assert_status(200)
  ignore(removed.assert_json_field("action", "removed"))
  let rows_after_remove = fixture.state.repo().all(
    @gen.post_reaction_model(),
    conditions=[@record.where_eq("post_id", @record.Int64(p1))],
  )
  if !rows_after_remove.is_empty() {
    fail("toggling same reaction must delete post_reactions row")
  }
}

///|
async test "bookmark notes and due reminders fire single in-app notification" {
  let fixture = open_fixture(".test_tmp/interactions_bookmarks")
  let client = fixture.client
  ignore(login(client, "moon", demo_password))
  let tok = csrf_from(client, architecture_path)
  expect_status(
    "save bookmark with reminder",
    client.post_form(architecture_path + "/bookmark", [
      ("mode", "save"),
      ("bookmark_name", "Check module split checklist"),
      ("reminder_hours", "24"),
      ("_csrf", tok),
    ]),
    303,
  )
  let bookmarks_page = client.get("/my/bookmarks").assert_status(200).text()
  if !bookmarks_page.contains("Check module split checklist") ||
    !bookmarks_page.contains("topic-reminder-badge") {
    fail("/my/bookmarks must display bookmark note and reminder badge")
  }
  let rows = fixture.state.repo().all(
    @gen.topic_user_model(),
    conditions=[
      @record.where_eq("topic_id", @record.Int64(2L)),
      @record.where_eq("user_id", @record.Int64(3L)),
    ],
    limit=Some(1),
  )
  match rows {
    [row, ..] =>
      if !row.bookmarked ||
        row.bookmark_name != "Check module split checklist" ||
        row.bookmark_reminder_at <= fixed_now ||
        row.bookmark_reminder_sent {
        fail("bookmark note and future reminder timestamp must be persisted cleanly")
      }
    [] => fail("expected topic_users row for moon")
  }

  // Make reminder due and visit /notifications — triggers exactly one bookmark_reminder.
  let notes_before = notification_count(fixture, 3L)
  ignore(
    fixture.state.repo().execute(
      "UPDATE topic_users SET bookmark_reminder_at = ? WHERE topic_id = 2 AND user_id = 3",
      [@record.Int64(fixed_now - 1000L)],
    ),
  )
  let notif_html = client.get("/notifications").assert_status(200).text()
  let notes_after = notification_count(fixture, 3L)
  if notes_after != notes_before + 1L {
    fail("due bookmark reminder must fire one notification (before=" + notes_before.to_string() + ", after=" + notes_after.to_string() + ")")
  }
  if !notif_html.contains("reminded you about a bookmarked topic") {
    fail("notifications page must render bookmark reminder text")
  }
  // Second visit must not duplicate the reminder.
  ignore(client.get("/notifications").assert_status(200))
  if notification_count(fixture, 3L) != notes_after {
    fail("due bookmark reminder must fire only once")
  }

  // Removing bookmark via mode=remove clears note and reminder.
  let tok2 = csrf_from(client, architecture_path)
  expect_status(
    "remove bookmark",
    client.post_form(architecture_path + "/bookmark", [
      ("mode", "remove"),
      ("_csrf", tok2),
    ]),
    303,
  )
  match (fixture.state.repo().all(
    @gen.topic_user_model(),
    conditions=[
      @record.where_eq("topic_id", @record.Int64(2L)),
      @record.where_eq("user_id", @record.Int64(3L)),
    ],
    limit=Some(1),
  )) {
    [row, ..] =>
      if row.bookmarked || row.bookmark_name != "" || row.bookmark_reminder_at != 0L {
        fail("mode=remove must clear bookmarked flag, note and reminder")
      }
    [] => ()
  }
}
