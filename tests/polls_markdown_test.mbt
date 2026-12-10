//! End-to-end tests for Milestone 2: built-in polls (single/multi-choice, public/anonymous,
//! auto/manual close, vote preservation on edit), Discourse markdown extensions with XSS
//! sanitization, and @group mention notifications with category ACL isolation.

///|
async test "single-choice poll voting, vote switching, public voters and manage permissions" {
  let fixture = open_fixture(".test_tmp/polls_single")
  let author_client = fixture.client
  // Create a third regular user to verify non-author cannot close/reopen poll.
  let outsider_client = @test.TestClient::new(fixture.client.handler)
  let reg_csrf = csrf_from(outsider_client, "/signup")
  expect_status(
    "signup outsider",
    outsider_client.post_form("/users", [
      ("username", "pollvoter"),
      ("name", "Poll Voter"),
      ("email", "pollvoter@forum.local"),
      ("password", "super-secret-1"),
      ("_csrf", reg_csrf),
    ]),
    303,
  )
  ignore(
    fixture.state.repo().execute(
      "UPDATE users SET approved = 1, trust_level = 1 WHERE username = 'pollvoter'",
      [],
    ),
  )

  ignore(login(author_client, "moon", demo_password))
  let new_tok = csrf_from(author_client, "/t/new")
  let body =
    #|Which language should we highlight first?
    #|
    #|[poll name=lang type=regular public=true]
    #|- Rust
    #|- Go
    #|- MoonBit
    #|[/poll]
    #|
    #|[details="Benchmark methodology"]
    #|Tests run on Linux native binaries with [spoiler]debug assertions off[/spoiler].
    #|[/details]
    #|
    #|Language | Speed
    #|--- | ---:
    #|MoonBit | Fast
    #|
    #|- [ ] Publish benchmark repo
    #|- [x] Prepare Poll feature
  let created = author_client.post_form("/t", [
    ("title", "Favorite systems language community poll"),
    ("category_id", "2"),
    ("raw", body),
    ("_csrf", new_tok),
  ])
  expect_status("create poll topic", created, 303)
  let topic_url = match created.header("location") {
    Some(loc) => loc
    None => fail("missing poll topic redirect")
  }
  let html = author_client.get(topic_url).assert_status(200).text()
  for needle in [
    "poll-card",
    "Poll · lang",
    "MoonBit",
    "Public voters",
    "md-details",
    "Benchmark methodology",
    "md-spoiler",
    "md-table",
    "md-task-list",
  ] {
    if !html.contains(needle) {
      fail("poll topic page missing " + needle)
    }
  }
  if html.contains("[poll") || html.contains("[details") || html.contains("[spoiler]") {
    fail("raw BBCode markers must not leak in rendered topic HTML")
  }

  let topic_id = topic_id_from_location(topic_url)
  let p1_id = post_id_of(fixture, topic_id, 1L)
  let polls = fixture.state.repo().all(
    @gen.poll_model(),
    conditions=[@record.where_eq("post_id", @record.Int64(p1_id))],
  )
  let poll_id = match polls {
    [p, ..] => p.id
    [] => fail("expected synchronized poll row")
  }
  let options = fixture.state.repo().all(
    @gen.poll_option_model(),
    conditions=[@record.where_eq("poll_id", @record.Int64(poll_id))],
    order=Some("position"),
  )
  if options.length() != 3 {
    fail("expected 3 poll options")
  }
  let rust_id = options[0].id
  let moonbit_id = options[2].id

  // Author votes for MoonBit; pollvoter votes for Rust.
  let moon_tok = csrf_from(author_client, topic_url)
  expect_status(
    "moon vote moonbit",
    author_client.post_form("/polls/" + poll_id.to_string() + "/vote", [
      ("option_id", moonbit_id.to_string()),
      ("_csrf", moon_tok),
    ]),
    303,
  )
  let outsider_tok = csrf_from(outsider_client, topic_url)
  expect_status(
    "outsider vote rust",
    outsider_client.post_form("/polls/" + poll_id.to_string() + "/vote", [
      ("option_id", rust_id.to_string()),
      ("_csrf", outsider_tok),
    ]),
    303,
  )
  let after_two_votes = author_client.get(topic_url).assert_status(200).text()
  if !after_two_votes.contains("2 voters") ||
    !after_two_votes.contains("@moon") ||
    !after_two_votes.contains("@pollvoter") {
    fail("public voters and 2 voters count must render cleanly")
  }

  // Switching vote via JSON leaves 1 active vote for moon and recomputes percentages to 100%.
  let json_client = @test.TestClient::new(fixture.client.handler)
  ignore(login(json_client, "moon", demo_password))
  let json_tok = csrf_from(json_client, topic_url)
  json_client.set_header("accept", "application/json")
  let switched = json_client.post_form("/polls/" + poll_id.to_string() + "/vote", [
    ("option_id", rust_id.to_string()),
    ("_csrf", json_tok),
  ]).assert_status(200)
  match switched.json() {
    Some(Object(obj)) =>
      match obj.get("poll") {
        Some(Object(poll_obj)) =>
          match poll_obj.get("total_voters") {
            Some(Number(n, ..)) =>
              if n.to_int() != 2 {
                fail("expected total_voters == 2 after vote switch")
              }
            _ => fail("missing total_voters")
          }
        _ => fail("missing poll object in JSON vote response")
      }
    _ => fail("expected JSON object from vote")
  }
  let rust_row = fixture.state.repo().find(@gen.poll_option_model(), rust_id)
  match rust_row {
    Some(opt) => if opt.votes_count != 2L { fail("expected Rust votes_count == 2") }
    None => fail("rust option missing")
  }

  // Non-author regular user gets 403 when trying to close the poll.
  ignore(
    outsider_client.post_form(
      "/polls/" + poll_id.to_string() + "/toggle",
      [("_csrf", outsider_tok)],
    ).assert_status(403),
  )

  // Author closes the poll -> late votes rejected with 403; staff reopens -> voting works.
  expect_status(
    "author close poll",
    author_client.post_form("/polls/" + poll_id.to_string() + "/toggle", [
      ("_csrf", moon_tok),
    ]),
    303,
  )
  ignore(
    outsider_client.post_form("/polls/" + poll_id.to_string() + "/vote", [
      ("option_id", moonbit_id.to_string()),
      ("_csrf", outsider_tok),
    ]).assert_status(403),
  )
  let mod_client = @test.TestClient::new(fixture.client.handler)
  ignore(login(mod_client, "ruby", demo_password))
  let mod_tok = csrf_from(mod_client, topic_url)
  expect_status(
    "staff reopen poll",
    mod_client.post_form("/polls/" + poll_id.to_string() + "/toggle", [
      ("_csrf", mod_tok),
    ]),
    303,
  )
  expect_status(
    "vote after reopen",
    outsider_client.post_form("/polls/" + poll_id.to_string() + "/vote", [
      ("option_id", moonbit_id.to_string()),
      ("_csrf", outsider_tok),
    ]),
    303,
  )
}

///|
async test "multi-choice anonymous poll validation, vote preservation on edit and auto-close" {
  let fixture = open_fixture(".test_tmp/polls_multi")
  let client = fixture.client
  ignore(login(client, "ruby", demo_password))
  let new_tok = csrf_from(client, "/t/new")
  let raw =
    #|Vote on up to two roadmap themes:
    #|
    #|[poll type=multiple min=1 max=2 public=false close=2027-06-01T00:00]
    #|- Alpha
    #|- Beta
    #|- Gamma
    #|[/poll]
  let created = client.post_form("/t", [
    ("title", "Multi choice roadmap poll with deadline"),
    ("category_id", "2"),
    ("raw", raw),
    ("_csrf", new_tok),
  ])
  expect_status("create multi poll", created, 303)
  let topic_url = match created.header("location") {
    Some(loc) => loc
    None => fail("missing redirect")
  }
  let topic_id = topic_id_from_location(topic_url)
  let p1_id = post_id_of(fixture, topic_id, 1L)
  let polls = fixture.state.repo().all(
    @gen.poll_model(),
    conditions=[@record.where_eq("post_id", @record.Int64(p1_id))],
  )
  let poll_id = polls[0].id
  let options = fixture.state.repo().all(
    @gen.poll_option_model(),
    conditions=[@record.where_eq("poll_id", @record.Int64(poll_id))],
    order=Some("position"),
  )
  let a_id = options[0].id
  let b_id = options[1].id
  let c_id = options[2].id
  let tok = csrf_from(client, topic_url)

  // Selecting 0 options or 3 options violates min=1 max=2 -> 400.
  ignore(
    client.post_form("/polls/" + poll_id.to_string() + "/vote", [
      ("_csrf", tok),
    ]).assert_status(400),
  )
  ignore(
    client.post_form("/polls/" + poll_id.to_string() + "/vote", [
      ("option_id", a_id.to_string()),
      ("option_id", b_id.to_string()),
      ("option_id", c_id.to_string()),
      ("_csrf", tok),
    ]).assert_status(400),
  )

  // Valid 2-choice vote succeeds; anonymous poll hides voter usernames!
  expect_status(
    "multi vote 2 choices",
    client.post_form("/polls/" + poll_id.to_string() + "/vote", [
      ("option_id", a_id.to_string()),
      ("option_id", b_id.to_string()),
      ("_csrf", tok),
    ]),
    303,
  )
  let html = client.get(topic_url).assert_status(200).text()
  if !html.contains("Anonymous poll") || html.contains("Voters: @ruby") {
    fail("anonymous poll must never expose voter list")
  }

  // Editing the post to add a 4th option preserves existing votes on Alpha and Beta.
  let edit_tok = csrf_from(client, "/posts/" + p1_id.to_string() + "/edit")
  let updated_raw =
    #|Updated roadmap themes:
    #|
    #|[poll type=multiple min=1 max=2 public=false close=2027-06-01T00:00]
    #|- Alpha
    #|- Beta
    #|- Gamma
    #|- Delta
    #|[/poll]
  expect_status(
    "edit post adds option",
    client.post_form("/posts/" + p1_id.to_string(), [
      ("_method", "patch"),
      ("raw", updated_raw),
      ("_csrf", edit_tok),
    ]),
    303,
  )
  let updated_options = fixture.state.repo().all(
    @gen.poll_option_model(),
    conditions=[@record.where_eq("poll_id", @record.Int64(poll_id))],
    order=Some("position"),
  )
  if updated_options.length() != 4 || updated_options[0].votes_count != 1L || updated_options[1].votes_count != 1L {
    fail("editing poll to add options must preserve existing option votes")
  }

  // Backdate closes_at past fixed_now -> process_due_timers closes poll automatically.
  ignore(
    fixture.state.repo().execute(
      "UPDATE polls SET closes_at = ? WHERE id = ?",
      [@record.Int64(fixed_now - 5000L), @record.Int64(poll_id)],
    ),
  )
  ignore(
    client.post_form("/polls/" + poll_id.to_string() + "/vote", [
      ("option_id", a_id.to_string()),
      ("_csrf", tok),
    ]).assert_status(403),
  )
  match fixture.state.repo().find(@gen.poll_model(), poll_id) {
    Some(p) => if p.status != "closed" { fail("expired poll must auto-close cleanly") }
    None => fail("poll missing")
  }
}

///|
async test "preview renders poll summary, markdown extensions and escapes XSS payloads" {
  let fixture = open_fixture(".test_tmp/polls_preview")
  let client = fixture.client
  ignore(login(client, "moon", demo_password))
  let tok = csrf_from(client, "/t/new")
  let md =
    #|[poll type=regular]
    #|- Ship today
    #|- Next week
    #|[/poll]
    #|
    #|[details="<script>alert(1)</script>"]
    #|Safe inner body
    #|[/details]
    #|
    #|Secret [spoiler]<svg onload=alert(2)>[/spoiler] end.
  let preview = client.post_form("/preview", [("raw", md), ("_csrf", tok)]).assert_status(200)
  let text = preview.text()
  if !text.contains("poll-preview-box") || !text.contains("md-details") || !text.contains("md-spoiler") {
    fail("preview response missing markdown extension markup")
  }
  if text.contains("<script>") || text.contains("<svg ") {
    fail("preview must escape XSS tags inside details and spoiler")
  }
}

///|
async test "@group mentions notify members while respecting hidden category ACLs" {
  let fixture = open_fixture(".test_tmp/polls_group_mentions")
  let client = fixture.client
  let repo = fixture.state.repo()
  let users = repo.all(@gen.user_model())
  let mut ruby_id = 0L
  let mut moon_id = 0L
  for u in users {
    if u.username == "ruby" {
      ruby_id = u.id
    } else if u.username == "moon" {
      moon_id = u.id
    }
  }
  // Create a group "builders" containing both ruby and moon.
  let grp_id = match repo.insert(@gen.group_model(), {
    id: 0L,
    name: "Builders",
    slug: "builders",
    color: "0088CC",
    bio: "",
    visibility: 0L,
    member_count: 2L,
    created_at: fixed_now,
  }) {
    Some(id) => id
    None => fail("insert builders group")
  }
  ignore(repo.insert(@gen.group_member_model(), { id: 0L, group_id: grp_id, user_id: ruby_id, created_at: fixed_now }))
  ignore(repo.insert(@gen.group_member_model(), { id: 0L, group_id: grp_id, user_id: moon_id, created_at: fixed_now }))

  // Restrict category 1 (Announcements) to an Insiders group containing ONLY admin and ruby (not moon).
  let insiders_id = match repo.insert(@gen.group_model(), {
    id: 0L,
    name: "Insiders",
    slug: "insiders",
    color: "6B7280",
    bio: "",
    visibility: 0L,
    member_count: 1L,
    created_at: fixed_now,
  }) {
    Some(id) => id
    None => fail("insert insiders group")
  }
  ignore(repo.insert(@gen.group_member_model(), { id: 0L, group_id: insiders_id, user_id: ruby_id, created_at: fixed_now }))
  ignore(repo.insert(@gen.category_group_model(), { id: 0L, category_id: 1L, group_id: insiders_id, permission: "see" }))

  ignore(login(client, "admin", demo_password))
  let ruby_before = notification_count(fixture, ruby_id)
  let moon_before = notification_count(fixture, moon_id)

  // Post in hidden category 1 mentioning @builders: ONLY ruby must receive notification, NOT outsider moon!
  let hidden_tok = csrf_from(client, "/t/new")
  expect_status(
    "admin post in hidden category",
    client.post_form("/t", [
      ("title", "Hidden announcement for insiders only"),
      ("category_id", "1"),
      ("raw", "Hello @builders, reviewing the hidden release notes."),
      ("_csrf", hidden_tok),
    ]),
    303,
  )
  if notification_count(fixture, ruby_id) != ruby_before + 1L {
    fail("authorized group member ruby must receive @builders group_mentioned notification")
  }
  if notification_count(fixture, moon_id) != moon_before {
    fail("unauthorized member moon must NOT receive group_mentioned notification from hidden category")
  }

  // Post in public category 2 mentioning @builders AND @moon directly: ruby gets group_mentioned, moon gets single mention!
  let pub_tok = csrf_from(client, "/t/new")
  expect_status(
    "admin post in public category",
    client.post_form("/t", [
      ("title", "Public sprint check-in for builders"),
      ("category_id", "2"),
      ("raw", "Syncing up @builders and @moon for today."),
      ("_csrf", pub_tok),
    ]),
    303,
  )
  if notification_count(fixture, ruby_id) != ruby_before + 2L {
    fail("ruby must receive group_mentioned in public category")
  }
  if notification_count(fixture, moon_id) != moon_before + 1L {
    fail("moon must receive exactly one notification when mentioned directly alongside group")
  }
}
