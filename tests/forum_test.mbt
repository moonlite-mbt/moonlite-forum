//! End to end tests drive the real router, middleware stack, sessions, CSRF
//! and database through `TestClient`.

///|
struct Fixture {
  client : @test.TestClient
  state : @server.AppState
}

///|
let fixture_secret : String = "forum-test-secret-key-32-bytes-minimum"

///|
let fixed_now : Int64 = 1764547200000000L

///|
let demo_password : String = "moonlite-demo"

///|
let architecture_path : String = "/t/how-do-you-structure-a-moonlite-app/2"

///|
let welcome_path : String = "/t/welcome-to-the-moonlite-forum/1"

///|
fn extract_after(html : String, marker : String) -> String? {
  match html.find(marker) {
    Some(index) => {
      let rest = html[index.to_int() + marker.length():]
      match rest.find("\"") {
        Some(end) => Some(rest[:end.to_int()].to_owned())
        None => None
      }
    }
    None => None
  }
}

///|
fn csrf_of(html : String) -> String {
  match extract_after(html, "name=\"_csrf\" value=\"") {
    Some(token) => token
    None => abort("page does not contain a csrf field")
  }
}

///|
async fn open_fixture(dir : String) -> Fixture {
  @fs.rmdir(dir, recursive=true, allow_missing=true) catch { _ => () }
  @fs.mkdir(dir, recursive=true, allow_exist=true) catch {
    err => abort("mkdir: " + @core.error_message(err))
  }
  let forum = @db.Forum::open(
    url="sqlite:" + dir + "/forum.db",
    migrations_dir=Some("db/migrations/sqlite"),
    pool_config=@pool.PoolConfig::new(min_idle=1, max_size=2),
  ) catch {
    err => abort("open forum: " + @record.DbError::message(err))
  }
  let clock : &@core.Clock = @core.FixedClock::new(fixed_now)
  let rng : &@core.Rng = @core.SeededRng::from_label("forum-test")
  let keyring = @security.Keyring::from_secret(
    @security.string_to_bytes(fixture_secret),
    rng,
  ) catch {
    err => abort("keyring: " + @security.SecurityError::message(err))
  }
  let logger : &@telemetry.Logger = @telemetry.NullLogger::new()
  let state = @server.AppState::new(
    forum~,
    keyring~,
    clock,
    rng,
    logger,
    assets_root="app/assets",
    secure_cookies=false,
    password_cost=4,
    uploads_dir=dir + "/uploads",
  )
  let password_hash = state.hasher().hash(demo_password) catch {
    err => abort("hash: " + @auth.AuthError::message(err))
  }
  ignore(
    forum.seed(password_hash~, now_micros=fixed_now) catch {
      err => abort("seed: " + @record.DbError::message(err))
    },
  )
  let router = @server.router(state) catch {
    err => abort("router: " + @core.error_message(err))
  }
  { client: @test.TestClient::new(router.to_handler()), state }
}

///|
async fn login(client : @test.TestClient, identity : String, password : String) -> @test.TestResponse {
  let page = client.get("/login")
  let token = csrf_of(page.text())
  client.post_form("/login", [
    ("identity", identity),
    ("password", password),
    ("_csrf", token),
    ("next", "/latest"),
  ])
}

///|
async fn csrf_from(client : @test.TestClient, path : String) -> String {
  let page = client.get(path)
  csrf_of(page.text())
}

///|
async fn post_id_of(
  fixture : Fixture,
  topic_id : Int64,
  number : Int64,
) -> Int64 {
  let rows = fixture.state.repo().all(
    @gen.post_model(),
    conditions=[
      @record.where_eq("topic_id", @record.Int64(topic_id)),
      @record.where_eq("post_number", @record.Int64(number)),
    ],
    limit=Some(1),
  ) catch {
    err => abort("post lookup: " + @record.DbError::message(err))
  }
  match rows {
    [post, ..] => post.id
    [] => abort("post not found")
  }
}

///|
async fn topic_row(fixture : Fixture, id : Int64) -> @gen.Topic {
  let found = fixture.state.repo().find(@gen.topic_model(), id) catch {
    err => abort("topic: " + @record.DbError::message(err))
  }
  match found {
    Some(topic) => topic
    None => abort("topic not found")
  }
}

///|
async fn notification_count(fixture : Fixture, user_id : Int64) -> Int64 {
  let rows = fixture.state.repo().raw_query(
    @model.count_row_model(),
    "SELECT COUNT(*) FROM notifications WHERE user_id = ?",
    [@record.Int64(user_id)],
  ) catch {
    err => abort("notifications: " + @record.DbError::message(err))
  }
  match rows {
    [row, ..] => row.value
    [] => 0L
  }
}

///|
async test "anonymous visitors see seeded categories and rendered topics" {
  let fixture = open_fixture(".test_tmp/forum_e2e_home")
  let client = fixture.client
  let home = client.get("/latest").assert_status(200)
  let html = home.text()
  for needle in ["Welcome to the MoonLite forum", "Announcements", "General", "Categories"] {
    if !html.contains(needle) {
      fail("home page is missing " + needle)
    }
  }
  if html.contains("Create a topic") {
    fail("anonymous visitors must not get the composer shortcut")
  }
  if html.contains("Log out") {
    fail("anonymous visitors must not get the account menu")
  }
  let topic = client.get(architecture_path).assert_status(200)
  let topic_html = topic.text()
  for needle in ["<strong>policies</strong>", "post-1", "started by", "Log in"] {
    if !topic_html.contains(needle) {
      fail("topic page is missing " + needle)
    }
  }
  if topic_html.contains("Like ·") {
    fail("anonymous visitors cannot like posts")
  }
  ignore(client.get("/t/missing-title/999").assert_status(404))
  ignore(client.get("/c/unknown").assert_status(404))
}

///|
async test "signup, login and logout flow through sessions and csrf" {
  let fixture = open_fixture(".test_tmp/forum_e2e_auth")
  let client = fixture.client
  let signup_page = client.get("/signup").assert_status(200)
  let token = csrf_of(signup_page.text())
  let created = client.post_form("/users", [
    ("username", "newuser"),
    ("name", "New User"),
    ("email", "new@forum.local"),
    ("password", "super-secret-1"),
    ("_csrf", token),
  ])
  ignore(created.assert_status(303).assert_header("location", "/latest"))
  let home = client.get("/latest").assert_status(200)
  if !home.text().contains("/u/newuser") {
    fail("signup must sign the visitor in")
  }
  let short = client.post_form("/users", [
    ("username", "ab"),
    ("email", "nope"),
    ("password", "1"),
    ("_csrf", token),
  ])
  ignore(short.assert_status(422).assert_text_contains("at least 8 characters"))
  // Wrong password keeps the visitor anonymous.
  let unknown = login(client, "newuser", "wrong-password")
  ignore(unknown.assert_status(401))
  let ok = login(client, "new@forum.local", "super-secret-1")
  ignore(ok.assert_status(303).assert_header("location", "/latest"))
  let logout = client.post_form("/logout", [("_method", "delete"), ("_csrf", token)])
  ignore(logout.assert_status(303))
  ignore(client.get("/latest").assert_status(200))
}

///|
async test "creating a topic validates the form and renders the body" {
  let fixture = open_fixture(".test_tmp/forum_e2e_create_topic")
  let client = fixture.client
  ignore(login(client, "admin", demo_password))
  let token = csrf_from(client, "/t/new")
  let invalid = client.post_form("/t", [
    ("title", "short"),
    ("raw", "tiny"),
    ("category_id", "2"),
    ("_csrf", token),
  ])
  ignore(invalid.assert_status(422).assert_text_contains("at least 8 characters"))
  let valid = client.post_form("/t", [
    ("title", "Offline support for the forum"),
    ("raw", "We should discuss **offline drafts** and a `service worker`."),
    ("category_id", "2"),
    ("tags", "pwa design"),
    ("_csrf", token),
  ])
  ignore(valid.assert_status(303))
  let location = match valid.header("location") {
    Some(value) => value
    None => abort("missing location")
  }
  if !location.has_prefix("/t/offline-support-for-the-forum/") {
    fail("unexpected topic location: " + location)
  }
  let page = client.get(location).assert_status(200).text()
  for needle in ["Offline support for the forum", "<strong>offline drafts</strong>", "pwa"] {
    if !page.contains(needle) {
      fail("created topic is missing " + needle)
    }
  }
  let topics = fixture.state.repo().all(
    @gen.topic_model(),
    conditions=[@record.where_eq("title", @record.Text("Offline support for the forum"))],
  ) catch {
    err => abort("topic: " + @record.DbError::message(err))
  }
  if topics.length() != 1 {
    fail("the topic must be persisted once")
  }
  let categories = fixture.state.repo().all(
    @gen.category_model(),
    conditions=[@record.where_eq("slug", @record.Text("general"))],
  ) catch {
    err => abort("category: " + @record.DbError::message(err))
  }
  if categories[0].topic_count != 3L {
    fail("the category counter must count the new topic")
  }
}

///|
async test "replies bump counters, notify the author and clear unread state" {
  let fixture = open_fixture(".test_tmp/forum_e2e_reply")
  let client = fixture.client
  ignore(login(client, "ruby", demo_password))
  let token = csrf_from(client, welcome_path)
  let reply = client.post_form(welcome_path + "/posts", [
    ("raw", "A reply from the **test suite**."),
    ("reply_to", "1"),
    ("_csrf", token),
  ])
  ignore(reply.assert_status(303).assert_header(
    "location",
    welcome_path + "#post-4",
  ))
  let topic = topic_row(fixture, 1L)
  if topic.posts_count != 4L || topic.highest_post_number != 4L {
    fail("reply counters must advance")
  }
  let admin = fixture.state.repo().all(
    @gen.user_model(),
    conditions=[@record.where_eq("username", @record.Text("admin"))],
  ) catch {
    err => abort("admin: " + @record.DbError::message(err))
  }
  if notification_count(fixture, admin[0].id) < 3L {
    fail("the topic author must be notified")
  }
  // The quoted notice is rendered on the new post.
  let page = client.get(welcome_path).assert_status(200).text()
  if !page.contains("replying to post #1") {
    fail("quote metadata must render")
  }
  // Visiting the topic marks every post on the page read for the viewer.
  let ruby = fixture.state.repo().all(
    @gen.user_model(),
    conditions=[@record.where_eq("username", @record.Text("ruby"))],
  ) catch {
    err => abort("ruby: " + @record.DbError::message(err))
  }
  let read = fixture.state.repo().all(
    @gen.topic_user_model(),
    conditions=[
      @record.where_eq("topic_id", @record.Int64(1L)),
      @record.where_eq("user_id", @record.Int64(ruby[0].id)),
    ],
  ) catch {
    err => abort("topic users: " + @record.DbError::message(err))
  }
  if read.length() != 1 || read[0].last_read_post_number != 4L {
    fail("reading the topic must persist the read marker")
  }
}

///|
async test "likes toggle, notify and update counters" {
  let fixture = open_fixture(".test_tmp/forum_e2e_like")
  let client = fixture.client
  ignore(login(client, "ruby", demo_password))
  let post_id = post_id_of(fixture, 2L, 1L)
  let token = csrf_from(client, architecture_path)
  let liked = client.post_form(
    architecture_path + "/posts/" + post_id.to_string() + "/like",
    [("_csrf", token)],
  )
  ignore(liked.assert_status(303))
  let found_post = fixture.state.repo().find(@gen.post_model(), post_id) catch {
    err => abort("post: " + @record.DbError::message(err))
  }
  let post = match found_post {
    Some(value) => value
    None => abort("post missing")
  }
  if post.like_count != 1L {
    fail("like counter must increment")
  }
  let found_author = fixture.state.repo().find(@gen.user_model(), post.user_id) catch {
    err => abort("author: " + @record.DbError::message(err))
  }
  let author = match found_author {
    Some(value) => value
    None => abort("author missing")
  }
  if notification_count(fixture, author.id) < 1L {
    fail("the post author must be notified about the like")
  }
  let unliked = client.post_form(
    architecture_path + "/posts/" + post_id.to_string() + "/like",
    [("_csrf", token)],
  )
  ignore(unliked.assert_status(303))
  let found_again = fixture.state.repo().find(@gen.post_model(), post_id) catch {
    err => abort("post: " + @record.DbError::message(err))
  }
  let reread = match found_again {
    Some(value) => value
    None => abort("post missing")
  }
  if reread.like_count != 0L {
    fail("unlike must decrement the counter")
  }
}

///|
async test "csrf blocks state changing requests without a token" {
  let fixture = open_fixture(".test_tmp/forum_e2e_csrf")
  let client = fixture.client
  ignore(login(client, "moon", demo_password))
  let response = client.post_form(architecture_path + "/posts", [
    ("raw", "no token here"),
  ])
  ignore(response.assert_status(403))
}

///|
async test "moderators pin and close topics and closed topics reject replies" {
  let fixture = open_fixture(".test_tmp/forum_e2e_moderate")
  let client = fixture.client
  ignore(login(client, "ruby", demo_password))
  let token = csrf_from(client, architecture_path)
  let pinned = client.post_form(architecture_path + "/moderate", [
    ("action", "pin"),
    ("_csrf", token),
  ])
  ignore(pinned.assert_status(303))
  if !(topic_row(fixture, 2L).pinned) {
    fail("pin must persist")
  }
  ignore(
    client.post_form(architecture_path + "/moderate", [
      ("action", "close"),
      ("_csrf", token),
    ]),
  )
  if !(topic_row(fixture, 2L).closed) {
    fail("close must persist")
  }
  let rejected = client.post_form(architecture_path + "/posts", [
    ("raw", "too late"),
    ("_csrf", token),
  ])
  ignore(rejected.assert_status(403))
  // Non staff cannot pin.
  let outsider = open_fixture(".test_tmp/forum_e2e_moderate_outsider")
  ignore(login(outsider.client, "moon", demo_password))
  let outsider_token = csrf_from(outsider.client, architecture_path)
  let forbidden = outsider.client.post_form(architecture_path + "/moderate", [
    ("action", "pin"),
    ("_csrf", outsider_token),
  ])
  ignore(forbidden.assert_status(403))
}

///|
async test "flags reach the review queue and agreeing hides the post" {
  let fixture = open_fixture(".test_tmp/forum_e2e_flags")
  let client = fixture.client
  ignore(login(client, "moon", demo_password))
  let target = post_id_of(fixture, 1L, 2L)
  let token = csrf_from(client, welcome_path)
  ignore(client.post_form("/posts/" + target.to_string() + "/flag", [
    ("reason", "spam"),
    ("_csrf", token),
  ]).assert_status(303))
  let flags = fixture.state.repo().all(@gen.flag_model()) catch {
    err => abort("flags: " + @record.DbError::message(err))
  }
  if flags.length() != 1 || flags[0].status != "pending" {
    fail("flag must be queued for review")
  }
  ignore(login(client, "admin", demo_password))
  let queue = client.get("/admin/flags").assert_status(200).text()
  if !queue.contains("reported by moon") {
    fail("the review queue must show the reporter")
  }
  let review_token = csrf_of(queue)
  let review = client.post_form("/admin/flags/" + flags[0].id.to_string(), [
    ("decision", "agree"),
    ("_csrf", review_token),
  ])
  ignore(review.assert_status(303))
  let page = client.get(welcome_path).assert_status(200).text()
  if page.contains("Happy to be here") {
    fail("an agreed flag must hide the post")
  }
}

///|
async test "bookmarks, watches, search, tags and profiles respond" {
  let fixture = open_fixture(".test_tmp/forum_e2e_discovery")
  let client = fixture.client
  ignore(login(client, "moon", demo_password))
  let token = csrf_from(client, architecture_path)
  ignore(
    client.post_form(architecture_path + "/bookmark", [("_csrf", token)]).assert_status(303),
  )
  ignore(
    client.post_form(architecture_path + "/watch", [("_csrf", token)]).assert_status(303),
  )
  let topic_page = client.get(architecture_path).assert_status(200).text()
  if !topic_page.contains(">Bookmarked<") || !topic_page.contains(">Watching<") {
    fail("bookmark and watch must render as active")
  }
  let bookmarked = fixture.state.repo().all(
    @gen.topic_user_model(),
    conditions=[@record.where_eq("topic_id", @record.Int64(2L))],
  ) catch {
    err => abort("topic users: " + @record.DbError::message(err))
  }
  if bookmarked.length() != 1 || !bookmarked[0].bookmarked ||
    bookmarked[0].notification_level < 2L {
    fail("bookmark and watch must persist")
  }
  ignore(client.get("/search?q=MoonBit").assert_status(200).assert_text_contains("topic-row"))
  ignore(client.get("/tags").assert_status(200).assert_text_contains("tag-card"))
  ignore(client.get("/tag/moonbit").assert_status(200).assert_text_contains("topic-row"))
  let profile = client.get("/u/ruby").assert_status(200).text()
  for needle in ["@ruby", "Recent topics", "Recent replies"] {
    if !profile.contains(needle) {
      fail("profile is missing " + needle)
    }
  }
  ignore(client.get("/notifications").assert_status(200))
  ignore(client.get("/u/missing").assert_status(404))
}

///|
fn expect_status(
  label : String,
  response : @test.TestResponse,
  code : Int32,
) -> Unit {
  let actual = response.status_code()
  if actual != code {
    abort(label + ": expected " + code.to_string() + ", got " + actual.to_string())
  }
}

///|
async test "administrators manage categories and roles" {
  let fixture = open_fixture(".test_tmp/forum_e2e_admin")
  let client = fixture.client
  ignore(login(client, "admin", demo_password))
  let token = csrf_from(client, "/admin/categories")
  let created = client.post_form("/admin/categories", [
    ("name", "Meta"),
    ("slug", "meta"),
    ("color", "336699"),
    ("description", "Forum meta discussion"),
    ("position", "9"),
    ("_csrf", token),
  ])
  expect_status("create category", created, 303)
  let categories = fixture.state.repo().all(@gen.category_model()) catch {
    err => abort("categories: " + @record.DbError::message(err))
  }
  let mut meta : Int64 = 0L
  for category in categories {
    if category.slug == "meta" {
      meta = category.id
    }
  }
  if meta == 0L {
    fail("category must be created")
  }
  let edit_page = client.get("/admin/categories/" + meta.to_string() + "/edit")
  expect_status("edit form", edit_page, 200)
  let edit_token = csrf_of(edit_page.text())
  let updated = client.post_form("/admin/categories/" + meta.to_string(), [
    ("_method", "patch"),
    ("name", "Meta talk"),
    ("slug", "meta"),
    ("color", "445566"),
    ("description", "Renamed"),
    ("position", "9"),
    ("_csrf", edit_token),
  ])
  expect_status("update category", updated, 303)
  let found_category = fixture.state.repo().find(@gen.category_model(), meta) catch {
    err => abort("category: " + @record.DbError::message(err))
  }
  let renamed = match found_category {
    Some(value) => value
    None => abort("category missing")
  }
  if renamed.name != "Meta talk" {
    fail("category edit must persist")
  }
  let deleted = client.post_form("/admin/categories/" + meta.to_string(), [
    ("_method", "delete"),
    ("_csrf", edit_token),
  ])
  expect_status("delete category", deleted, 303)
  let remaining = fixture.state.repo().all(@gen.category_model()) catch {
    err => abort("categories: " + @record.DbError::message(err))
  }
  if remaining.length() != 5 {
    fail("category delete must remove the row")
  }
  let users = fixture.state.repo().all(
    @gen.user_model(),
    conditions=[@record.where_eq("username", @record.Text("moon"))],
  ) catch {
    err => abort("users: " + @record.DbError::message(err))
  }
  let promote_token = csrf_from(client, "/admin/users")
  let promoted_response = client.post_form(
    "/admin/users/" + users[0].id.to_string() + "/role",
    [
      ("role", "promote_moderator"),
      ("_csrf", promote_token),
    ],
  )
  expect_status("promote role", promoted_response, 303)
  let found_user = fixture.state.repo().find(@gen.user_model(), users[0].id) catch {
    err => abort("user: " + @record.DbError::message(err))
  }
  let promoted = match found_user {
    Some(value) => value
    None => abort("user missing")
  }
  if !promoted.moderator {
    fail("role change must persist")
  }
  let dashboard = client.get("/admin")
  expect_status("dashboard", dashboard, 200)
  if !dashboard.text().contains("pending flags") {
    fail("dashboard must show the review counter")
  }
  let user_list = client.get("/admin/users")
  expect_status("user list", user_list, 200)
  if !user_list.text().contains(">moon<") {
    fail("the user list must include moon")
  }
}

///|
async test "nested categories render below their parent and carry breadcrumbs" {
  let fixture = open_fixture(".test_tmp/forum_e2e_nested_categories")
  let client = fixture.client
  ignore(login(client, "admin", demo_password))
  let token = csrf_from(client, "/admin/categories")
  let created_parent = client.post_form("/admin/categories", [
    ("name", "Projects"),
    ("slug", "projects"),
    ("color", "336699"),
    ("description", "Project spaces"),
    ("position", "9"),
    ("parent_id", "0"),
    ("_csrf", token),
  ])
  ignore(created_parent.assert_status(303))
  let categories = fixture.state.repo().all(@gen.category_model()) catch {
    err => abort("categories: " + @record.DbError::message(err))
  }
  let mut parent_id = 0L
  for category in categories {
    if category.slug == "projects" {
      parent_id = category.id
    }
  }
  if parent_id == 0L {
    fail("parent category must be created")
  }
  let child_token = csrf_from(client, "/admin/categories")
  let created_child = client.post_form("/admin/categories", [
    ("name", "Moonbit Kit"),
    ("slug", "moonbit-kit"),
    ("color", "445566"),
    ("description", "Kit work"),
    ("position", "1"),
    ("parent_id", parent_id.to_string()),
    ("_csrf", child_token),
  ])
  ignore(created_child.assert_status(303))
  let children = fixture.state.repo().all(
    @gen.category_model(),
    conditions=[@record.where_eq("slug", @record.Text("moonbit-kit"))],
  ) catch {
    err => abort("child: " + @record.DbError::message(err))
  }
  if children.length() != 1 || children[0].parent_id != parent_id {
    fail("subcategory must store its parent")
  }
  let child_id = children[0].id
  let directory = client.get("/categories").assert_status(200).text()
  if !directory.contains("/c/moonbit-kit") || !directory.contains("↳") {
    fail("the directory must group subcategories under their parent")
  }
  let admin = client.get("/admin/categories").assert_status(200).text()
  if !admin.contains("child-row") {
    fail("admin must indent subcategories")
  }
  let topic_token = csrf_from(client, "/t/new")
  let topic = client.post_form("/t", [
    ("title", "Nested category discussion"),
    ("raw", "A topic inside the subcategory."),
    ("category_id", child_id.to_string()),
    ("_csrf", topic_token),
  ])
  ignore(topic.assert_status(303))
  let location = match topic.header("location") {
    Some(value) => value
    None => abort("missing location")
  }
  let page = client.get(location).assert_status(200).text()
  if !page.contains("Projects") || !page.contains("/c/projects") {
    fail("topic page must link the parent category")
  }
}

///|
async test "json api serves categories, topics, posts and users" {
  let fixture = open_fixture(".test_tmp/forum_e2e_api")
  let client = fixture.client
  let categories = client.get("/api/v1/categories").assert_status(200)
  for needle in ["\"categories\"", "Announcements", "general"] {
    if !categories.text().contains(needle) {
      fail("categories api is missing " + needle)
    }
  }
  let topics = client.get("/api/v1/topics?sort=top").assert_status(200)
  for needle in ["\"topics\"", "Welcome to the MoonLite forum", "\"has_more\""] {
    if !topics.text().contains(needle) {
      fail("topics api is missing " + needle)
    }
  }
  let topic = client.get("/api/v1/topics/2").assert_status(200)
  for needle in ["\"posts\"", "\"author\":\"ruby\"", "\"tags\"", "<strong>policies</strong>"] {
    if !topic.text().contains(needle) {
      fail("topic api is missing " + needle)
    }
  }
  let user = client.get("/api/v1/users/ruby").assert_status(200)
  if !user.text().contains("\"username\":\"ruby\"") ||
    !user.text().contains("\"moderator\":true") {
    fail("user api must expose the profile flags")
  }
  ignore(client.get("/api/v1/topics/999").assert_status(404))
  ignore(client.get("/api/v1/users/missing").assert_status(404))
}

///|
async test "editing a post records a revision and renders its history" {
  let fixture = open_fixture(".test_tmp/forum_e2e_revisions")
  let client = fixture.client
  ignore(login(client, "admin", demo_password))
  let token = csrf_from(client, "/posts/1/edit")
  ignore(
    client.post_form("/posts/1", [
      ("_method", "patch"),
      ("raw", "Welcome to the MoonLite forum, now with **history**."),
      ("_csrf", token),
    ]).assert_status(303),
  )
  let history = client.get("/posts/1/revisions").assert_status(200).text()
  for needle in ["Edit history", "v1", "@admin", "Welcome to the MoonLite forum"] {
    if !history.contains(needle) {
      fail("history page is missing " + needle)
    }
  }
  let page = client.get(welcome_path).assert_status(200).text()
  if !page.contains("/posts/1/revisions") {
    fail("edited posts must link their history")
  }
}

///|
async test "slow mode blocks non staff replies until the window passes" {
  let fixture = open_fixture(".test_tmp/forum_e2e_slow_mode")
  let client = fixture.client
  ignore(login(client, "moon", demo_password))
  let token = csrf_from(client, welcome_path)
  let baseline = client.post_form(welcome_path + "/posts", [
    ("raw", "Baseline reply."),
    ("_csrf", token),
  ])
  if baseline.status_code() != 303 {
    fail("baseline reply returned " + baseline.status_code().to_string())
  }
  ignore(
    fixture.state.repo().execute(
      "UPDATE topics SET slow_mode_seconds = 60 WHERE id = 1",
      [],
    ),
  )
  let users = fixture.state.repo().all(
    @gen.user_model(),
    conditions=[@record.where_eq("username", @record.Text("moon"))],
  ) catch {
    _ => []
  }
  let moon = match users {
    [user, ..] => user
    [] => fail("moon is missing")
  }
  if moon.admin || moon.moderator {
    fail("moon is staff in the seed")
  }
  let inspected = fixture.state.repo().find(@gen.topic_model(), 1L) catch {
    _ => None
  }
  match inspected {
    Some(t) =>
      if t.slow_mode_seconds != 60L || t.last_posted_at + 60000000L <= fixture.state.now_micros() {
        fail(
          "window missing slow=" +
          t.slow_mode_seconds.to_string() +
          " last=" +
          t.last_posted_at.to_string(),
        )
      }
    None => fail("topic missing")
  }
  let moon_token = csrf_from(client, welcome_path)
  let blocked = client.post_form(welcome_path + "/posts", [
    ("raw", "Too soon."),
    ("_csrf", moon_token),
  ])
  let code = blocked.status_code()
  if code != 409 {
    fail("slow mode returned " + code.to_string() + " instead of 409")
  }
}

async test "moderators can restore a deleted topic" {
  let fixture = open_fixture(".test_tmp/forum_e2e_restore")
  let client = fixture.client
  ignore(login(client, "admin", demo_password))
  let token = csrf_from(client, welcome_path)
  ignore(
    client.post_form(welcome_path + "/moderate", [
      ("action", "delete"),
      ("_csrf", token),
    ]).assert_status(303),
  )
  ignore(client.get(welcome_path).assert_status(404))
  let restore_token = csrf_from(client, "/latest")
  ignore(
    client.post_form(welcome_path + "/moderate", [
      ("action", "restore"),
      ("_csrf", restore_token),
    ]).assert_status(303),
  )
  ignore(client.get(welcome_path).assert_status(200))
}

///|
async test "muting a user stops their reply notifications" {
  let fixture = open_fixture(".test_tmp/forum_e2e_mute")
  let client = fixture.client
  let admins = fixture.state.repo().all(
    @gen.user_model(),
    conditions=[@record.where_eq("username", @record.Text("admin"))],
  ) catch {
    _ => abort("admin query failed")
  }
  let admin_id = match admins {
    [row, ..] => row.id
    [] => abort("admin missing")
  }
  ignore(login(client, "admin", demo_password))
  let token = csrf_from(client, "/u/moon")
  ignore(
    client.post_form("/u/moon/mute", [("_csrf", token)]).assert_status(303),
  )
  let before = notification_count(fixture, admin_id)
  ignore(login(client, "moon", demo_password))
  let moon_token = csrf_from(client, welcome_path)
  ignore(
    client.post_form(welcome_path + "/posts", [
      ("raw", "A muted reply."),
      ("_csrf", moon_token),
    ]).assert_status(303),
  )
  if notification_count(fixture, admin_id) != before {
    fail("a muted user must not create notifications")
  }
  ignore(login(client, "admin", demo_password))
  let unmute_token = csrf_from(client, "/u/moon")
  ignore(
    client.post_form("/u/moon/mute", [
      ("_method", "delete"),
      ("_csrf", unmute_token),
    ]).assert_status(303),
  )
  ignore(login(client, "moon", demo_password))
  let second_token = csrf_from(client, welcome_path)
  ignore(
    client.post_form(welcome_path + "/posts", [
      ("raw", "An unmuted reply."),
      ("_csrf", second_token),
    ]).assert_status(303),
  )
  if notification_count(fixture, admin_id) <= before {
    fail("unmuting must restore notifications")
  }
}

///|
async test "invites are created by staff and consumed by signup" {
  let fixture = open_fixture(".test_tmp/forum_e2e_invites")
  let client = fixture.client
  ignore(login(client, "admin", demo_password))
  let token = csrf_from(client, "/admin/invites")
  ignore(
    client.post_form("/admin/invites", [
      ("email", ""),
      ("uses", "1"),
      ("_csrf", token),
    ]).assert_status(303),
  )
  let invites = fixture.state.repo().all(@gen.invite_model(), limit=Some(1)) catch {
    _ => []
  }
  let code = match invites {
    [invite, ..] => invite.code
    [] => fail("invite was not created")
  }
  let signup_token = csrf_from(client, "/signup")
  ignore(
    client.post_form("/users", [
      ("username", "invited"),
      ("email", "invited@forum.local"),
      ("name", "Invited User"),
      ("password", "invited-password"),
      ("invite", code),
      ("_csrf", signup_token),
    ]).assert_status(303),
  )
  let after = fixture.state.repo().all(@gen.invite_model(), limit=Some(1)) catch {
    _ => []
  }
  match after {
    [invite, ..] =>
      if invite.uses_left != 0L {
        fail("signup must consume the invite")
      }
    [] => fail("invite disappeared")
  }
  let second_token = csrf_from(client, "/signup")
  ignore(
    client.post_form("/users", [
      ("username", "second"),
      ("email", "second@forum.local"),
      ("password", "second-password"),
      ("invite", code),
      ("_csrf", second_token),
    ]).assert_status(422),
  )
}

///|
async test "api keys authenticate bearer requests and can be revoked" {
  let fixture = open_fixture(".test_tmp/forum_e2e_api_keys")
  let client = fixture.client
  ignore(login(client, "admin", demo_password))
  let token = csrf_from(client, "/admin/api-keys")
  let created = client.post_form("/admin/api-keys", [
    ("username", "admin"),
    ("name", "tests"),
    ("scopes", "read"),
    ("_csrf", token),
  ])
  let html = created.text()
  let start = match html.find("ml_") {
    Some(index) => index.to_int()
    None => fail("new api key was not shown once")
  }
  let rest = html[start:]
  let key_end = match rest.find("<") {
    Some(index) => index.to_int()
    None => rest.length()
  }
  let key = rest[:key_end].to_owned()
  ignore(client.set_header("authorization", "Bearer " + key))
  let me = client.get("/api/v1/me").assert_status(200)
  if !me.text().contains("admin") {
    fail("/api/v1/me must return the key owner")
  }
  let keys = fixture.state.repo().all(@gen.api_key_model(), limit=Some(1)) catch {
    _ => []
  }
  let key_id = match keys {
    [row, ..] => row.id
    [] => fail("api key row missing")
  }
  let revoke_token = csrf_from(client, "/admin/api-keys")
  ignore(
    client.post_form(
      "/admin/api-keys/" + key_id.to_string() + "/revoke",
      [("_csrf", revoke_token)],
    ).assert_status(303),
  )
  ignore(client.set_header("authorization", "Bearer " + key))
  ignore(client.get("/api/v1/me").assert_status(401))
}

///|
async test "categories bound to a group are hidden from outsiders" {
  let fixture = open_fixture(".test_tmp/forum_e2e_category_groups")
  let client = fixture.client
  let repo = fixture.state.repo()
  let group_row : @gen.Group = {
    id: 0L,
    name: "Insiders",
    slug: "insiders",
    color: "0088CC",
    bio: "",
    visibility: 0L,
    member_count: 1L,
    created_at: fixed_now,
  }
  let group_id = match repo.insert(@gen.group_model(), group_row) {
    Some(id) => id
    None => fail("group insert failed")
  }
  let moons = repo.all(
    @gen.user_model(),
    conditions=[@record.where_eq("username", @record.Text("moon"))],
  ) catch {
    _ => []
  }
  let moon_id = match moons {
    [user, ..] => user.id
    [] => fail("moon missing")
  }
  let membership : @gen.GroupMember = {
    id: 0L,
    group_id,
    user_id: moon_id,
    created_at: fixed_now,
  }
  ignore(repo.insert(@gen.group_member_model(), membership))
  let binding : @gen.CategoryGroup = {
    id: 0L,
    category_id: 1L,
    group_id,
    permission: "see",
  }
  ignore(repo.insert(@gen.category_group_model(), binding))
  let anonymous = client.get("/latest").assert_status(200).text()
  if anonymous.contains("Announcements") {
    fail("outsiders must not see a bound category")
  }
  ignore(client.get(welcome_path).assert_status(404))
  ignore(login(client, "moon", demo_password))
  let insider = client.get("/latest").assert_status(200).text()
  if !insider.contains("Announcements") {
    fail("group members must see their category")
  }
  ignore(client.get(welcome_path).assert_status(200))
}

///|
async test "the interface follows Accept-Language, ?lang and the locale cookie header" {
  let fixture = open_fixture(".test_tmp/forum_e2e_i18n")
  let client = fixture.client
  let english = client.get("/latest").assert_status(200).text()
  if !english.contains("Latest") {
    fail("english is the default locale")
  }
  ignore(client.set_header("accept-language", "zh-CN,zh;q=0.9"))
  let chinese = client.get("/latest").assert_status(200).text()
  if !chinese.contains("最新") {
    fail("Accept-Language zh must translate the navigation")
  }
  let switched = client.get("/locale/zh")
  ignore(switched.assert_status(303))
  match switched.header("set-cookie") {
    Some(value) =>
      if !value.contains("ml-locale=zh") {
        fail("the locale switch must set the cookie")
      }
    None => fail("the locale switch must send set-cookie")
  }
  let via_query = client.get("/latest?lang=zh").assert_status(200).text()
  if !via_query.contains("最新") {
    fail("?lang=zh must win over Accept-Language")
  }
  let back = client.get("/latest?lang=en").assert_status(200).text()
  if !back.contains("Latest") {
    fail("?lang=en must restore english")
  }
}

///
async test "localized pages expose a language switcher and translated forms" {
  let fixture = open_fixture(".test_tmp/forum_e2e_i18n_forms")
  let client = fixture.client
  let zh = client.get("/login?lang=zh").assert_status(200).text()
  if !zh.contains("用户名或邮箱") {
    fail("the login form must be translated")
  }
  if !zh.contains("lang=\"zh-CN\"") {
    fail("the document language must follow the locale")
  }
  if !zh.contains("/locale/en") {
    fail("Chinese pages must offer a switch back to English")
  }
  let en = client.get("/login?lang=en").assert_status(200).text()
  if !en.contains("Username or email") {
    fail("the English login form must stay unchanged")
  }
  if !en.contains("/locale/zh") {
    fail("English pages must offer a switch to Chinese")
  }
}

///|
async test "the markdown editor ships a toolbar, tabs and a preview endpoint" {
  let fixture = open_fixture(".test_tmp/forum_e2e_editor")
  let client = fixture.client
  ignore(login(client, "moon", demo_password))
  let page = client.get("/t/new").assert_status(200).text()
  for needle in [
    "data-editor",
    "data-md=\"bold\"",
    "data-editor-tab=\"preview\"",
    "name=\"raw\"",
    "data-upload=\"/uploads\"",
    "Markdown",
  ] {
    if !page.contains(needle) {
      fail("editor is missing " + needle)
    }
  }
  let token = csrf_from(client, "/t/new")
  let preview = client.post_form("/preview", [
    ("raw", "**bold** and _italic_"),
    ("_csrf", token),
  ])
  ignore(preview.assert_status(200))
  if !preview.text().contains("<strong>bold</strong>") {
    fail("the preview endpoint must render markdown")
  }
}

///|
async test "the category directory groups topics into cards" {
  let fixture = open_fixture(".test_tmp/forum_e2e_categories")
  let client = fixture.client
  let page = client.get("/categories").assert_status(200).text()
  for needle in [
    "Categories",
    "Announcements",
    "General",
    "Welcome to the MoonLite forum",
    "class=\"category-grid\"",
    "category-box",
  ] {
    if !page.contains(needle) {
      fail("category directory is missing " + needle)
    }
  }
}

///|
async test "topic pages render the discourse header and post stream" {
  let fixture = open_fixture(".test_tmp/forum_e2e_topic_header")
  let client = fixture.client
  let page = client.get(welcome_path).assert_status(200).text()
  for needle in ["topic-header", "topic-title", "id=\"topic-posts\"", "post-header"] {
    if !page.contains(needle) {
      fail("topic page is missing " + needle)
    }
  }
  let category = client.get("/c/announcements").assert_status(200).text()
  for needle in ["category-banner", "category-banner-title", "category-banner-color"] {
    if !category.contains(needle) {
      fail("category page is missing " + needle)
    }
  }
}

///|
async test "topic pages carry a timeline and the top bar groups more links" {
  let fixture = open_fixture(".test_tmp/forum_e2e_timeline")
  let client = fixture.client
  let topic = client.get(welcome_path).assert_status(200).text()
  for needle in ["topic-layout", "topic-timeline", "timeline-count", "Back to top"] {
    if !topic.contains(needle) {
      fail("timeline is missing " + needle)
    }
  }
  ignore(login(client, "moon", demo_password))
  let home = client.get("/latest").assert_status(200).text()
  for needle in ["ui-dropdown", "More", "Members", "Groups"] {
    if !home.contains(needle) {
      fail("top bar is missing " + needle)
    }
  }
}

///|
fn page_bundle_url(html : String) -> String? {
  match html.find("markdown-editor-") {
    Some(index) => {
      let rest = html[index.to_int():]
      let end = match rest.find(".js") {
        Some(value) => value.to_int() + 3
        None => rest.length()
      }
      Some("/assets/" + rest[:end].to_owned())
    }
    None => None
  }
}

///|
async test "topic editors keep raw markdown in write mode and use the server preview" {
  let fixture = open_fixture(".test_tmp/forum_e2e_markdown_editor")
  let client = fixture.client
  ignore(login(client, "moon", demo_password))
  let page = client.get("/t/new").assert_status(200).text()
  for needle in [
    "data-markdown-editor",
    "data-editor-input",
    "role=\"tab\"",
    "id=\"ml-panel-preview\"",
    "markdown-editor",
  ] {
    if !page.contains(needle) {
      fail("editor page is missing " + needle)
    }
  }
  for stale in ["data-tiptap", "tiptap-host", "tiptap-editor"] {
    if page.contains(stale) {
      fail("editor page still contains " + stale)
    }
  }
  let bundle_url = match page_bundle_url(page) {
    Some(value) => value
    None => fail("page does not include the editor bundle")
  }
  let bundle = client.get(bundle_url)
  ignore(bundle.assert_status(200))
  if bundle.text().length() < 100 {
    fail("the editor bundle must be served")
  }
}

///|
async test "the import map serves vendor modules with a csp nonce" {
  let fixture = open_fixture(".test_tmp/forum_e2e_importmap")
  let client = fixture.client
  let html = client.get("/latest").assert_status(200).text()
  for needle in ["type=\"importmap\"", "\"alpine\":\"/assets/vendor/alpine-", "nonce="] {
    if !html.contains(needle) {
      fail("page is missing " + needle)
    }
  }
  let map_index = match html.find("type=\"importmap\"") {
    Some(index) => index.to_int()
    None => fail("import map script is missing")
  }
  let preload_index = match html.find("rel=\"modulepreload\"") {
    Some(index) => index.to_int()
    None => fail("modulepreload link is missing")
  }
  let script_index = match html.find("<script src=\"/assets/app-") {
    Some(index) => index.to_int()
    None => fail("app module script is missing")
  }
  if map_index > preload_index || map_index > script_index {
    fail("import map must precede module preloads and scripts")
  }
  let vendor_url = match html.find("/assets/vendor/alpine-") {
    Some(index) => {
      let rest = html[index.to_int():]
      let end = match rest.find(".js") {
        Some(value) => value.to_int() + 3
        None => rest.length()
      }
      rest[:end].to_owned()
    }
    None => fail("import map is missing the alpine entry")
  }
  let vendor = client.get(vendor_url)
  ignore(vendor.assert_status(200))
  if vendor.text().length() < 1000 {
    fail("the vendor module must be served")
  }
}

///|
async test "appearance controls live in the floating toolbar" {
  let fixture = open_fixture(".test_tmp/forum_e2e_floating_controls")
  let html = fixture.client.get("/latest").assert_status(200).text()
  for needle in [
    "class=\"floating-tools\"",
    "id=\"theme-toggle\"",
    "data-label-light=\"Light\"",
    "data-label-dark=\"Dark\"",
  ] {
    if !html.contains(needle) {
      fail("floating controls are missing " + needle)
    }
  }
  if html.contains("nav-link theme-toggle") || html.contains("nav-link locale-switch") {
    fail("appearance controls must not crowd the navbar")
  }
}

///|
async test "stylesheets load through the app/assets/styles convention" {
  let fixture = open_fixture(".test_tmp/forum_e2e_styles")
  let client = fixture.client
  let html = client.get("/latest").assert_status(200).text()
  for needle in ["/styles/base-", "rel=\"stylesheet\""] {
    if !html.contains(needle) {
      fail("page is missing " + needle)
    }
  }
  if html.contains("/app.css") {
    fail("the legacy app.css link must be gone")
  }
  let url = match html.find("/assets/styles/base-") {
    Some(index) => {
      let rest = html[index.to_int():]
      let end = match rest.find(".css") {
        Some(value) => value.to_int() + 4
        None => rest.length()
      }
      rest[:end].to_owned()
    }
    None => fail("base.css must be fingerprinted")
  }
  ignore(client.get(url).assert_status(200))
}

///|
async test "segments load only their own stylesheet" {
  let fixture = open_fixture(".test_tmp/forum_e2e_segments")
  let client = fixture.client
  let home = client.get("/latest").assert_status(200).text()
  for needle in ["/styles/base-", "/styles/components-", "/styles/layout-", "/styles/pages-"] {
    if !home.contains(needle) {
      fail("home is missing " + needle)
    }
  }
  for needle in ["/styles/t-", "/styles/admin-", "/styles/u-", "/styles/categories-"] {
    if home.contains(needle) {
      fail("home must not load " + needle)
    }
  }
  let topic = client.get(welcome_path).assert_status(200).text()
  if !topic.contains("/styles/t-") {
    fail("topic pages load t.css")
  }
  if topic.contains("/styles/admin-") {
    fail("topic pages must not load admin.css")
  }
  let profile = client.get("/u/moon").assert_status(200).text()
  if !profile.contains("/styles/u-") {
    fail("profiles load u.css")
  }
  let directory = client.get("/categories").assert_status(200).text()
  if !directory.contains("/styles/categories-") {
    fail("the directory loads categories.css")
  }
  let category = client.get("/c/announcements").assert_status(200).text()
  if !category.contains("/styles/categories-") {
    fail("category pages load categories.css")
  }
}

///|
async test "global listing pages use the navbar actions only" {
  let fixture = open_fixture(".test_tmp/forum_e2e_listing_actions")
  let client = fixture.client
  ignore(login(client, "moon", demo_password))
  for path in ["/latest", "/top", "/unread", "/new", "/my/bookmarks", "/my/likes"] {
    let html = client.get(path).assert_status(200).text()
    if html.contains("class=\"list-actions\"") {
      fail(path + " duplicates the new topic button")
    }
    if html.contains("class=\"tabs\"") {
      fail(path + " duplicates the global sort tabs")
    }
    let first = match html.find("/t/new") {
      Some(index) => index.to_int()
      None => fail(path + " is missing the navbar new topic link")
    }
    if html[first + 6:].contains("/t/new") {
      fail(path + " has two new topic links")
    }
  }
  let category = client.get("/c/announcements").assert_status(200).text()
  if !category.contains("class=\"tabs\"") {
    fail("category pages keep their scoped sort tabs")
  }
}

///|
async test "generated.css from shared/views/styles.mbt is linked" {
  let fixture = open_fixture(".test_tmp/forum_e2e_generated")
  let client = fixture.client
  let html = client.get("/latest").assert_status(200).text()
  if !html.contains("/styles/generated-") {
    fail("generated.css must join the stylesheet convention")
  }
  let url = match html.find("/assets/styles/generated-") {
    Some(index) => {
      let rest = html[index.to_int():]
      let end = match rest.find(".css") {
        Some(value) => value.to_int() + 4
        None => rest.length()
      }
      rest[:end].to_owned()
    }
    None => fail("generated.css must be fingerprinted")
  }
  let css = client.get(url).assert_status(200).text()
  if !css.contains(".topic-timeline") {
    fail("generated.css must carry the co-located styles")
  }
}

///|
async test "personal lists surface new topics, bookmarks and likes" {
  let fixture = open_fixture(".test_tmp/forum_e2e_my_lists")
  let client = fixture.client
  ignore(login(client, "ruby", demo_password))
  let fresh = client.get("/new").assert_status(200).text()
  if !fresh.contains("Welcome to the MoonLite forum") {
    fail("the new list starts with the unread topics")
  }
  ignore(client.get(welcome_path).assert_status(200))
  let after = client.get("/new").assert_status(200).text()
  if after.contains("Welcome to the MoonLite forum") {
    fail("a read topic leaves the new list")
  }
  let unread = client.get("/unread").assert_status(200).text()
  if unread.contains("Welcome to the MoonLite forum") {
    fail("a completed topic is not unread")
  }
  let token = csrf_from(client, welcome_path)
  ignore(
    client.post_form(welcome_path + "/bookmark", [("_csrf", token)]).assert_status(303),
  )
  let post_id = post_id_of(fixture, 1L, 1L)
  let ruby_rows = fixture.state.repo().all(
    @gen.user_model(),
    conditions=[@record.where_eq("username", @record.Text("ruby"))],
  ) catch {
    _ => []
  }
  let ruby = match ruby_rows {
    [value, ..] => value
    _ => abort("ruby is missing")
  }
  let already_liked = fixture.state.repo().all(
    @gen.post_action_model(),
    conditions=[
      @record.where_eq("post_id", @record.Int64(post_id)),
      @record.where_eq("user_id", @record.Int64(ruby.id)),
      @record.where_eq("action_type", @record.Text("like")),
    ],
  ) catch {
    _ => []
  }
  if already_liked.is_empty() {
    ignore(
      client.post_form(
        welcome_path + "/posts/" + post_id.to_string() + "/like",
        [("_csrf", token)],
      ).assert_status(303),
    )
  }
  let likes = client.get("/my/likes").assert_status(200).text()
  if !likes.contains("Welcome to the MoonLite forum") {
    fail("liked topics appear in the likes list")
  }
}

///|
async test "replies link the post they quote" {
  let fixture = open_fixture(".test_tmp/forum_e2e_quotes")
  let client = fixture.client
  ignore(login(client, "ruby", demo_password))
  let token = csrf_from(client, welcome_path)
  ignore(
    client.post_form(welcome_path + "/posts", [
      ("raw", "answering the welcome"),
      ("reply_to", "1"),
      ("_csrf", token),
    ]).assert_status(303),
  )
  let page = client.get(welcome_path).assert_status(200).text()
  for needle in ["post-quoted-by", "Quoted by", "replying to post #1"] {
    if !page.contains(needle) {
      fail("quote links are missing " + needle)
    }
  }
  if !page.contains("#post-1") && !page.contains("#post-2") {
    fail("quoted links need post anchors")
  }
}

///|
async test "staff move posts and merge topics" {
  let fixture = open_fixture(".test_tmp/forum_e2e_move_merge")
  let client = fixture.client
  ignore(login(client, "admin", demo_password))
  let token = csrf_from(client, welcome_path)
  ignore(client.post_form("/t", [
    ("title", "Destination topic"),
    ("raw", "destination body"),
    ("category_id", "1"),
    ("_csrf", token),
  ]))
  let found = fixture.state.repo().all(
    @gen.topic_model(),
    conditions=[@record.where_eq("title", @record.Text("Destination topic"))],
  ) catch {
    _ => []
  }
  let destination = match found {
    [value, ..] => value
    _ => abort("destination topic missing")
  }
  ignore(client.post_form(welcome_path + "/posts", [
    ("raw", "this reply will move"),
    ("_csrf", token),
  ]))
  let replies = fixture.state.repo().all(
    @gen.post_model(),
    conditions=[@record.where_eq("topic_id", @record.Int64(1L))],
    order_expr=Some("post_number DESC"),
    limit=Some(1),
  ) catch {
    _ => []
  }
  let moving = match replies {
    [value, ..] => value
    _ => abort("reply missing")
  }
  ignore(client.post_form("/posts/" + moving.id.to_string() + "/move", [
    ("target_topic_id", destination.id.to_string()),
    ("_csrf", token),
  ]))
  let moved = fixture.state.repo().find(@gen.post_model(), moving.id) catch {
    _ => None
  }
  match moved {
    Some(post) =>
      if post.topic_id != destination.id {
        fail("the post must move to the destination topic")
      }
    None => fail("the moved post vanished")
  }
  ignore(
    client.post_form(welcome_path + "/merge", [
      ("into_topic_id", destination.id.to_string()),
      ("_csrf", token),
    ]).assert_status(303),
  )
  let source = fixture.state.repo().find(@gen.topic_model(), 1L) catch {
    _ => None
  }
  match source {
    Some(topic) =>
      if !topic.deleted {
        fail("a merged topic is soft deleted")
      }
    None => fail("the merged topic vanished")
  }
}

///|
async test "invite codes prefill the signup form" {
  let fixture = open_fixture(".test_tmp/forum_e2e_invite_accept")
  let client = fixture.client
  ignore(login(client, "admin", demo_password))
  let token = csrf_from(client, "/admin/invites")
  ignore(
    client.post_form("/admin/invites", [
      ("email", "friend@example.com"),
      ("uses", "1"),
      ("_csrf", token),
    ]).assert_status(303),
  )
  let found = fixture.state.repo().all(
    @gen.invite_model(),
    conditions=[@record.where_eq("email", @record.Text("friend@example.com"))],
  ) catch {
    _ => []
  }
  let invite = match found {
    [value, ..] => value
    _ => abort("invite missing")
  }
  let page = client.get("/invites/" + invite.code).assert_status(200).text()
  for needle in ["Invite code", invite.code, "friend@example.com"] {
    if !page.contains(needle) {
      fail("invite page is missing " + needle)
    }
  }
  ignore(client.get("/invites/does-not-exist").assert_status(404))
}

///|
async test "the editor uploads pasted and dropped images" {
  let fixture = open_fixture(".test_tmp/forum_e2e_editor_uploads")
  let client = fixture.client
  let url = match fixture.state.assets().url("markdown-editor.js") {
    Some(value) => value
    None => abort("markdown-editor.js must be fingerprinted")
  }
  let js = client.get(url).assert_status(200).text()
  for needle in [
    "paste",
    "drop",
    "data-upload",
    "/drafts",
    "/preview",
    "Upload failed",
    "Image attached",
  ] {
    if !js.contains(needle) {
      fail("markdown-editor.js is missing " + needle)
    }
  }
}

///|
async test "password reset issues a single use token" {
  let fixture = open_fixture(".test_tmp/forum_e2e_password_reset")
  let client = fixture.client
  let token = csrf_from(client, "/forgot-password")
  let sent = client.post_form("/forgot-password", [
    ("email", "moon@forum.local"),
    ("_csrf", token),
  ])
  ignore(sent.assert_status(200))
  if !sent.text().contains("Check your inbox") {
    fail("the request page confirms the mail")
  }
  let rows = fixture.state.repo().all(
    @gen.email_token_model(),
    conditions=[@record.where_eq("kind", @record.Text("reset"))],
  ) catch {
    _ => []
  }
  let reset = match rows {
    [value, ..] => value
    _ => abort("reset token missing")
  }
  let form = client.get("/reset-password/" + reset.token).assert_status(200).text()
  if !form.contains("Choose a new password") {
    fail("the reset page renders")
  }
  ignore(
    client.post_form("/reset-password/" + reset.token, [
      ("password", "new-secret-123"),
      ("_csrf", token),
    ]).assert_status(303),
  )
  ignore(client.get("/reset-password/" + reset.token).assert_status(404))
  let users = fixture.state.repo().all(
    @gen.user_model(),
    conditions=[@record.where_eq("username", @record.Text("moon"))],
  ) catch {
    _ => []
  }
  let moon = match users {
    [value, ..] => value
    _ => abort("moon missing")
  }
  if !fixture.state.hasher().verify_or_dummy(
    "new-secret-123",
    Some(moon.password_hash),
  ) {
    fail("the new password must be saved")
  }
}

///|
async test "reply grants allow answers but not new topics" {
  let fixture = open_fixture(".test_tmp/forum_e2e_reply_permission")
  let client = fixture.client
  let repo = fixture.state.repo()
  let group_row : @gen.Group = {
    id: 0L,
    name: "Writers",
    slug: "writers",
    color: "0088CC",
    bio: "",
    visibility: 0L,
    member_count: 1L,
    created_at: fixed_now,
  }
  let group_id = match repo.insert(@gen.group_model(), group_row) {
    Some(id) => id
    None => fail("group insert failed")
  }
  let rubies = repo.all(
    @gen.user_model(),
    conditions=[@record.where_eq("username", @record.Text("ruby"))],
  ) catch {
    _ => []
  }
  let ruby_id = match rubies {
    [user, ..] => user.id
    [] => fail("ruby missing")
  }
  ignore(
    repo.insert(@gen.group_member_model(), {
      id: 0L,
      group_id,
      user_id: ruby_id,
      created_at: fixed_now,
    }),
  )
  ignore(
    repo.insert(@gen.category_group_model(), {
      id: 0L,
      category_id: 1L,
      group_id,
      permission: "reply",
    }),
  )
  let public_page = client.get("/c/announcements").assert_status(200).text()
  if !public_page.contains("Announcements") {
    fail("reply grants keep the category readable")
  }
  ignore(login(client, "moon", demo_password))
  let token = csrf_from(client, welcome_path)
  ignore(
    client.post_form(welcome_path + "/posts", [
      ("raw", "outsider reply"),
      ("_csrf", token),
    ]).assert_status(403),
  )
  ignore(
    client.post_form("/t", [
      ("title", "outsider topic"),
      ("raw", "body"),
      ("category_id", "1"),
      ("_csrf", token),
    ]).assert_status(403),
  )
  ignore(login(client, "ruby", demo_password))
  let ruby_token = csrf_from(client, welcome_path)
  ignore(
    client.post_form(welcome_path + "/posts", [
      ("raw", "member reply"),
      ("_csrf", ruby_token),
    ]).assert_status(303),
  )
  ignore(
    client.post_form("/t", [
      ("title", "member topic"),
      ("raw", "body"),
      ("category_id", "1"),
      ("_csrf", ruby_token),
    ]),
  )
  let created = fixture.state.repo().all(
    @gen.topic_model(),
    conditions=[@record.where_eq("title", @record.Text("member topic"))],
  ) catch {
    _ => []
  }
  if !created.is_empty() {
    fail("a reply grant must not create topics")
  }
}

///|
async test "category moderators moderate their own category" {
  let fixture = open_fixture(".test_tmp/forum_e2e_category_moderator")
  let client = fixture.client
  let repo = fixture.state.repo()
  let rubies = repo.all(
    @gen.user_model(),
    conditions=[@record.where_eq("username", @record.Text("ruby"))],
  ) catch {
    _ => []
  }
  let ruby_id = match rubies {
    [user, ..] => user.id
    [] => fail("ruby missing")
  }
  ignore(
    repo.insert(@gen.category_moderator_model(), {
      id: 0L,
      category_id: 1L,
      user_id: ruby_id,
    }),
  )
  let before = repo.find(@gen.topic_model(), 1L) catch {
    _ => None
  }
  let was_pinned = match before {
    Some(topic) => topic.pinned
    None => fail("welcome topic missing")
  }
  ignore(login(client, "ruby", demo_password))
  let token = csrf_from(client, welcome_path)
  ignore(
    client.post_form(welcome_path + "/moderate", [
      ("action", "pin"),
      ("_csrf", token),
    ]).assert_status(303),
  )
  let after = repo.find(@gen.topic_model(), 1L) catch {
    _ => None
  }
  match after {
    Some(topic) =>
      if topic.pinned == was_pinned {
        fail("category moderators must toggle pins in their category")
      }
    None => fail("welcome topic missing")
  }
}

///
async test "theme is applied before render and fonts do not swap" {
  let fixture = open_fixture(".test_tmp/forum_e2e_render_stability")
  let client = fixture.client
  let html = client.get("/latest").assert_status(200).text()
  let theme_index = match html.find("document.documentElement.dataset.theme=t") {
    Some(index) => index.to_int()
    None => fail("the inline theme bootstrap is missing")
  }
  let css_index = match html.find("rel=\"stylesheet\"") {
    Some(index) => index.to_int()
    None => fail("stylesheets are missing")
  }
  let script_index = match html.find("<script src=\"/assets/app-") {
    Some(index) => index.to_int()
    None => fail("app module script is missing")
  }
  if theme_index > css_index || theme_index > script_index {
    fail("theme must be set before stylesheets and module scripts load")
  }
  let font_url = match html.find("/assets/styles/fonts-") {
    Some(index) => {
      let rest = html[index.to_int():]
      let end = match rest.find(".css") {
        Some(value) => value.to_int() + 4
        None => rest.length()
      }
      rest[:end].to_owned()
    }
    None => fail("fonts.css must be fingerprinted")
  }
  let css = client.get(font_url).assert_status(200).text()
  if !css.contains("font-display: optional") || css.contains("font-display: swap") {
    fail("webfonts must not swap after first paint")
  }
}

///
async test "topic flag select uses the dark header control style" {
  let fixture = open_fixture(".test_tmp/forum_e2e_topic_flag_style")
  let client = fixture.client
  ignore(login(client, "admin", demo_password))
  let html = client.get("/t/dark-mode-contrast-on-the-topic-list/4").assert_status(200).text()
  for needle in ["ui-select", "flag-reason", "topic-header-select"] {
    if !html.contains(needle) {
      fail("the topic flag select is missing " + needle)
    }
  }
  let layout_url = match html.find("/assets/styles/layout-") {
    Some(index) => {
      let rest = html[index.to_int():]
      let end = match rest.find(".css") {
        Some(value) => value.to_int() + 4
        None => rest.length()
      }
      rest[:end].to_owned()
    }
    None => fail("layout.css must be fingerprinted")
  }
  let css = client.get(layout_url).assert_status(200).text()
  if !css.contains(".topic-header .topic-flag-form select") {
    fail("the topic flag select must be styled for the dark header")
  }
}
