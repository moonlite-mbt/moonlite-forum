//! Private messages: creation, participant access control and replies.

///|
async test "private messages are visible to participants only" {
  let fixture = open_fixture(".test_tmp/messages_flow")
  let client = fixture.client
  ignore(login(client, "ruby", demo_password))
  let page = client.get("/my/messages").assert_status(200)
  if !page.text().contains("Messages") {
    fail("the messages index must render")
  }
  let compose = client.get("/my/messages/new").assert_status(200)
  if !compose.text().contains("Recipients") {
    fail("the compose form must render")
  }
  let token = csrf_of(compose.text())
  let created = client.post_form("/my/messages", [
    ("recipients", "moon"),
    ("title", "Secret plan"),
    ("raw", "Only **you** can read this."),
    ("_csrf", token),
  ])
  expect_status("create message", created, 303)
  let location = match created.header("location") {
    Some(value) => value
    None => abort("missing location")
  }
  if !location.has_prefix("/t/secret-plan/") {
    fail("unexpected message location: " + location)
  }
  ignore(client.get(location).assert_status(200).assert_text_contains("Private message"))
  // Recipient sees it in the inbox with an unread marker and can open it.
  ignore(login(client, "moon", demo_password))
  let inbox = client.get("/my/messages").assert_status(200).text()
  if !inbox.contains("Secret plan") || !inbox.contains("new") {
    fail("the recipient must see the unread message")
  }
  ignore(
    client.get(location).assert_status(200).assert_text_contains("<strong>you</strong>"),
  )
  let reply_token = csrf_from(client, location)
  ignore(client.post_form(location + "/posts", [
    ("raw", "Got it, replying privately."),
    ("_csrf", reply_token),
  ]).assert_status(303))
  // A brand new account is not a participant and the topic must stay hidden.
  let outsider = client.get("/signup").assert_status(200)
  let outsider_token = csrf_of(outsider.text())
  ignore(client.post_form("/users", [
    ("username", "outsider"),
    ("email", "outsider@forum.local"),
    ("password", "outsider-pass-1"),
    ("_csrf", outsider_token),
  ]).assert_status(303))
  ignore(client.get(location).assert_status(404))
  // Anonymous visitors also get a 404, not a redirect that leaks existence.
  let router = @server.router(fixture.state) catch {
    err => abort("router: " + @core.error_message(err))
  }
  let anonymous = @test.TestClient::new(router.to_handler())
  ignore(anonymous.get(location).assert_status(404))
  // Public surfaces never list the private message.
  let latest = anonymous.get("/latest").assert_status(200).text()
  if latest.contains("Secret plan") {
    fail("private messages must stay out of the public listings")
  }
  // Administrators can audit the conversation.
  ignore(login(client, "admin", demo_password))
  ignore(client.get(location).assert_status(200).assert_text_contains("Got it"))
}

///|
async test "private messages validate recipients and hide from search" {
  let fixture = open_fixture(".test_tmp/messages_validation")
  let client = fixture.client
  ignore(login(client, "moon", demo_password))
  let token = csrf_from(client, "/my/messages/new")
  let missing = client.post_form("/my/messages", [
    ("recipients", ""),
    ("title", "Nobody"),
    ("raw", "Hello"),
    ("_csrf", token),
  ])
  ignore(missing.assert_status(422).assert_text_contains("at least one recipient"))
  let unknown = client.post_form("/my/messages", [
    ("recipients", "ghost"),
    ("title", "Ghost"),
    ("raw", "Hello"),
    ("_csrf", token),
  ])
  ignore(unknown.assert_status(422).assert_text_contains("no user named @ghost"))
  ignore(client.post_form("/my/messages", [
    ("recipients", "ruby"),
    ("title", "Hidden keyword"),
    ("raw", "A private body with the word xylophone."),
    ("_csrf", token),
  ]).assert_status(303))
  let search = client.get("/search?q=xylophone").assert_status(200).text()
  if search.contains("Hidden keyword") {
    fail("private messages must not appear in search results")
  }
  let titles = client.get("/search?q=Hidden").assert_status(200).text()
  if titles.contains("Hidden keyword") {
    fail("private message titles must not appear in search results")
  }
}
