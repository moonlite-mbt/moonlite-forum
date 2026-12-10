//! Split topics, participant lists and the staff private message inbox.

///
async test "a moderator can split later posts into a linked topic" {
  let fixture = open_fixture(".test_tmp/conversations_split")
  let client = fixture.client
  ignore(login(client, "ruby", demo_password))
  let token = csrf_from(client, architecture_path)
  let created = client.post_form(architecture_path + "/split", [
    ("title", "Architecture follow-up"),
    ("from_post_number", "2"),
    ("_csrf", token),
  ])
  expect_status("split topic", created, 303)
  let location = match created.header("location") {
    Some(value) => value
    None => abort("missing split redirect")
  }
  if !location.has_prefix("/t/architecture-follow-up/") {
    fail("unexpected split location: " + location)
  }
  let mut id_text = ""
  for part in location.split("/") {
    if !part.is_empty() {
      id_text = part.to_owned()
    }
  }
  let new_id = match @server.parse_int64(id_text) {
    Some(id) => id
    None => abort("split topic id")
  }
  let new_topic = topic_row(fixture, new_id)
  if new_topic.posts_count != 2L || new_topic.highest_post_number != 2L {
    fail("the new topic must contain the two moved posts")
  }
  if new_topic.split_from_topic_id != 2L {
    fail("the new topic must link back to its source")
  }
  let source = topic_row(fixture, 2L)
  if source.posts_count != 1L || source.highest_post_number != 1L {
    fail("the source topic must keep only the first post")
  }
  let moved = fixture.state.repo().all(
    @model.post_model(),
    conditions=[@record.where_eq("topic_id", @record.Int64(new_id))],
    order=Some("post_number"),
  )
  if moved.length() != 2 {
    fail("expected two moved posts")
  }
  for i = 0; i < moved.length(); i = i + 1 {
    if moved[i].post_number != (i + 1).to_int64() {
      fail("moved posts must be renumbered from one")
    }
  }
  let page = client.get(location).assert_status(200).text()
  if !page.contains("Split from") || !page.contains("How do you structure a MoonLite app?") {
    fail("the split topic must link back to the original")
  }
  let original = client.get(architecture_path).assert_status(200).text()
  if original.contains("tests/") {
    fail("the moved reply must no longer appear in the source topic")
  }
}

///
async test "splitting validates the range and requires staff access" {
  let fixture = open_fixture(".test_tmp/conversations_split_validation")
  let client = fixture.client
  ignore(login(client, "moon", demo_password))
  let member_token = csrf_from(client, architecture_path)
  ignore(
    client.post_form(architecture_path + "/split", [
      ("title", "Not allowed"),
      ("from_post_number", "2"),
      ("_csrf", member_token),
    ]).assert_status(403),
  )
  ignore(login(client, "ruby", demo_password))
  let staff_token = csrf_from(client, architecture_path)
  ignore(
    client.post_form(architecture_path + "/split", [
      ("title", "Bad range"),
      ("from_post_number", "9"),
      ("_csrf", staff_token),
    ]).assert_status(303),
  )
  let source = topic_row(fixture, 2L)
  if source.posts_count != 3L {
    fail("an invalid split must leave the topic untouched")
  }
  let topic_page = client.get(architecture_path).assert_status(200).text()
  if !topic_page.contains("split from post 2 to 3") {
    fail("the validation error must be flashed")
  }
}

///
async test "topic pages list the distinct participants" {
  let fixture = open_fixture(".test_tmp/conversations_participants")
  let client = fixture.client
  let page = client.get(architecture_path).assert_status(200).text()
  if !page.contains("Participants") {
    fail("the timeline must label participants")
  }
  for username in ["ruby", "admin", "moon"] {
    if !page.contains("data-user-card=\"" + username + "\"") {
      fail("participant " + username + " is missing from the topic")
    }
  }
  let occurrences = page.split("data-user-card=\"moon\"").count() - 1
  if occurrences > 2 {
    fail("each participant should appear once in the timeline")
  }
}

///
async test "staff can audit private conversations from one inbox" {
  let fixture = open_fixture(".test_tmp/conversations_inbox")
  let client = fixture.client
  ignore(login(client, "ruby", demo_password))
  let compose_token = csrf_from(client, "/my/messages/new")
  ignore(client.post_form("/my/messages", [
    ("recipients", "moon"),
    ("title", "Staff audit conversation"),
    ("raw", "A private body for the inbox."),
    ("_csrf", compose_token),
  ]).assert_status(303))
  ignore(login(client, "admin", demo_password))
  let inbox = client.get("/admin/messages").assert_status(200).text()
  for needle in ["Staff audit conversation", "moon", "ruby", "Participants"] {
    if !inbox.contains(needle) {
      fail("the staff inbox is missing " + needle)
    }
  }
  ignore(login(client, "moon", demo_password))
  ignore(client.get("/admin/messages").assert_status(403))
}
