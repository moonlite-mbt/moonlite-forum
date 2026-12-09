//! Notification email logging and the realtime broadcaster.

///|
async test "notification emails are logged for the recipient" {
  let fixture = open_fixture(".test_tmp/email_log")
  let client = fixture.client
  ignore(login(client, "ruby", demo_password))
  let token = csrf_from(client, welcome_path)
  ignore(client.post_form(welcome_path + "/posts", [
    ("raw", "Email me about this **reply**."),
    ("reply_to", "1"),
    ("_csrf", token),
  ]).assert_status(303))
  let admin = user_row(fixture, "admin")
  let logs = fixture.state.repo().all(
    @model.email_log_model(),
    conditions=[@record.where_eq("user_id", @record.Int64(admin.id))],
    order=Some("id"),
  ) catch {
    err => abort("email log: " + @record.DbError::message(err))
  }
  if logs.is_empty() {
    fail("a notification with an email setting must write an email log")
  }
  let latest = logs[logs.length() - 1]
  if !(latest.subject.contains("replied") || latest.subject.contains("quoted")) ||
    !latest.recipient.contains("@") {
    fail("the email log must store the subject and recipient")
  }
  // Without SMTP the message stays queued for the developer inbox.
  if latest.status != "logged" {
    fail("the development transport must not claim delivery")
  }
  ignore(login(client, "admin", demo_password))
  let page = client.get("/admin/emails").assert_status(200)
  if !page.text().contains("Email log") ||
    !(page.text().contains("replied in") || page.text().contains("quoted your post")) {
    fail("staff must see the email log")
  }
  let detail = client.get(
    "/admin/emails/" + latest.id.to_string(),
  ).assert_status(200)
  if !detail.text().contains("queued") &&
    !detail.text().contains("Logged") {
    fail("the detail page must explain the delivery state")
  }
}

///|
async test "quoted and linked notifications feed the daily digest" {
  let fixture = open_fixture(".test_tmp/email_digest")
  let client = fixture.client
  let admin = user_row(fixture, "admin")
  let moon = user_row(fixture, "moon")
  let shortcuts = fixture.state.repo().all(
    @model.topic_model(),
    conditions=[@record.where_eq("user_id", @record.Int64(moon.id))],
    order=Some("id"),
    limit=Some(1),
  ) catch {
    err => abort("topics: " + @record.DbError::message(err))
  }
  if shortcuts.is_empty() {
    fail("the seed must include a topic authored by moon")
  }
  ignore(
    fixture.state.repo().execute(
      "UPDATE users SET email_level = 3 WHERE id = ?",
      [@record.Int64(admin.id)],
    ),
  )
  ignore(login(client, "ruby", demo_password))
  ignore(
    client.post_form(welcome_path + "/posts", [
      (
        "raw",
        "See /t/show-us-your-best-keyboard-shortcuts/" + shortcuts[0].id.to_string() +
          " for the shortcut list.",
      ),
      ("reply_to", "1"),
      ("_csrf", csrf_from(client, welcome_path)),
    ]).assert_status(303),
  )
  let admin_notes = fixture.state.repo().all(
    @model.notification_model(),
    conditions=[
      @record.where_eq("user_id", @record.Int64(admin.id)),
      @record.where_eq("notification_type", @record.Text("quoted")),
    ],
  ) catch {
    err => abort("notifications: " + @record.DbError::message(err))
  }
  if admin_notes.is_empty() {
    fail("quoting a post must create a quoted notification")
  }
  let moon_notes = fixture.state.repo().all(
    @model.notification_model(),
    conditions=[
      @record.where_eq("user_id", @record.Int64(moon.id)),
      @record.where_eq("notification_type", @record.Text("linked")),
    ],
  ) catch {
    err => abort("notifications: " + @record.DbError::message(err))
  }
  if moon_notes.is_empty() {
    fail("linking a topic must notify its author")
  }
  ignore(login(client, "admin", demo_password))
  let inbox = client.get("/notifications").assert_status(200).text()
  if !inbox.contains("quoted your post") {
    fail("the inbox must render quoted notifications")
  }
  ignore(
    client.post_form("/admin/digests/daily", [
      ("_csrf", csrf_from(client, "/admin/emails")),
    ]).assert_status(303),
  )
  let digests = fixture.state.repo().all(
    @model.email_log_model(),
    conditions=[
      @record.where_eq("user_id", @record.Int64(admin.id)),
      @record.where_eq("email_type", @record.Text("digest_daily")),
    ],
  ) catch {
    err => abort("email logs: " + @record.DbError::message(err))
  }
  if digests.length() != 1 || !digests[0].subject.contains("Daily digest") {
    fail("the daily digest must be logged for digest subscribers")
  }
  if !digests[0].body.contains("quoted your post") {
    fail("the digest must summarize unread notifications")
  }
}

///|
async test "notification fan out reaches realtime subscribers" {
  let fixture = open_fixture(".test_tmp/email_stream")
  let admin = user_row(fixture, "admin")
  let ruby = user_row(fixture, "ruby")
  let topic = "user:" + admin.id.to_string()
  let subscription = @cable.Broadcaster::subscribe(
    fixture.state.broadcaster(),
    topic,
    8,
  ) catch {
    err => abort("subscribe: " + @cable.CableError::message(err))
  }
  let post_id = post_id_of(fixture, 2L, 1L)
  @server.notify(fixture.state, admin.id, "liked", 2L, post_id, ruby.id)
  let payload = subscription.next()
  match payload {
    Some(bytes) => {
      let text = @utf8.decode_lossy(bytes)
      for needle in ["\"type\":\"liked\"", "\"actor\":\"ruby\"", "\"unread\""] {
        if !text.contains(needle) {
          fail("the realtime payload is missing " + needle)
        }
      }
    }
    None => fail("the subscriber must receive the notification payload")
  }
  subscription.close()
  if fixture.state.broadcaster().subscriber_count(topic) != 0 {
    fail("closing the subscription must release the topic")
  }
  // Anonymous clients cannot open the stream.
  let router = @server.router(fixture.state) catch {
    err => abort("router: " + @core.error_message(err))
  }
  let anonymous = @test.TestClient::new(router.to_handler())
  ignore(anonymous.get("/notifications/stream").assert_status(401))
}
