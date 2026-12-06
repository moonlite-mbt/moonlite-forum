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
