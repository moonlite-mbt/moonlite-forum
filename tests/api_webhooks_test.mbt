//! Milestone 5 E2E tests: Full read/write REST API (/api/v1/*) with RFC 9457
//! Problem Details, API key scopes, category/PM isolation, and Outgoing Webhooks
//! with HMAC-SHA256 signing, failure logging, and delivery retry.

///|
fn m5_new_client(fixture : Fixture) -> @test.TestClient {
  let router = @server.router(fixture.state) catch {
    err => abort("router: " + @core.error_message(err))
  }
  @test.TestClient::new(router.to_handler())
}

///|
fn m5_expect(
  step : String,
  res : @test.TestResponse,
  expected : Int,
) -> @test.TestResponse raise Failure {
  let got = res.status().code()
  if got != expected {
    fail(
      step +
      ": expected HTTP " +
      expected.to_string() +
      ", got " +
      got.to_string() +
      " body=" +
      @core.truncate(res.text(), 320),
    )
  }
  res
}

///|
fn m5_assert_problem(
  step : String,
  res : @test.TestResponse,
  expected_status : Int,
  expected_code~ : String = "",
  expect_errors~ : Bool = false,
) -> Json raise Failure {
  ignore(m5_expect(step, res, expected_status))
  let ct = res.header("content-type").unwrap_or("").to_lower()
  if !ct.contains("application/problem+json") {
    fail(step + ": expected application/problem+json, got content-type=" + ct)
  }
  let parsed = @json.parse(res.text()) catch {
    _ => fail(step + ": invalid problem JSON body: " + res.text())
  }
  let obj = match parsed {
    Json::Object(m) => m
    _ => fail(step + ": problem JSON must be an object")
  }
  for required_key in ["type", "title", "status", "detail", "instance"] {
    if obj.get(required_key) is None {
      fail(step + ": RFC 9457 problem missing '" + required_key + "' in " + res.text())
    }
  }
  if !expected_code.is_empty() {
    match obj.get("error") {
      Some(Json::String(c)) =>
        if c != expected_code {
          fail(step + ": expected error code '" + expected_code + "', got '" + c + "'")
        }
      _ => fail(step + ": missing error code field")
    }
  }
  if expect_errors && obj.get("errors") is None {
    fail(step + ": expected 'errors' field on 422 problem response: " + res.text())
  }
  parsed
}

///|
async fn m5_create_api_key(
  admin_client : @test.TestClient,
  username : String,
  name : String,
  scopes : String,
) -> String {
  let token = csrf_from(admin_client, "/admin/api-keys")
  let res = m5_expect(
    "create api key " + name,
    admin_client.post_form("/admin/api-keys", [
      ("username", username),
      ("name", name),
      ("scopes", scopes),
      ("_csrf", token),
    ]),
    200,
  )
  let html = res.text()
  let start = match html.find("ml_") {
    Some(i) => i.to_int()
    None => fail("new api key not rendered for " + name)
  }
  let rest = html[start:]
  let end = match rest.find("<") {
    Some(i) => i.to_int()
    None => rest.length()
  }
  rest[:end].to_owned()
}

///|
async fn m5_read_body(reader : &@async_io.Reader) -> String {
  let data = reader.read_all() catch { _ => return "" }
  data.text() catch { _ => "" }
}

///|
async test "rest api full read-write crud, scopes, acls and rfc9457 errors" {
  let fixture = open_fixture(".test_tmp/m5_rest_api")
  let admin_web = fixture.client
  ignore(login(admin_web, "admin", demo_password))

  let moon_read_key = m5_create_api_key(admin_web, "moon", "moon-ro", "read")
  let moon_write_key = m5_create_api_key(admin_web, "moon", "moon-rw", "write")
  let admin_write_key = m5_create_api_key(admin_web, "admin", "admin-rw", "write")

  // Anonymous & bad bearer key checks (RFC 9457).
  let anon_api = m5_new_client(fixture)
  ignore(m5_assert_problem("anon /me", anon_api.get("/api/v1/me"), 401, expected_code="invalid_api_key"))
  ignore(
    m5_assert_problem(
      "anon create topic",
      anon_api.post_json("/api/v1/topics", Json::object(Map([]))),
      401,
      expected_code="unauthorized",
    ),
  )
  let bad_bearer = m5_new_client(fixture)
  bad_bearer.set_header("authorization", "Bearer ml_not_a_valid_key")
  ignore(
    m5_assert_problem(
      "bad bearer categories",
      bad_bearer.get("/api/v1/categories"),
      401,
      expected_code="invalid_api_key",
    ),
  )

  // Read-only key cannot perform write calls (403 RFC 9457 insufficient_scope).
  let ro_api = m5_new_client(fixture)
  ro_api.set_header("authorization", "Bearer " + moon_read_key)
  ignore(m5_expect("ro /me", ro_api.get("/api/v1/me"), 200))
  ignore(
    m5_assert_problem(
      "ro post topic denied",
      ro_api.post_json(
        "/api/v1/topics",
        Json::object(Map([
          ("title", Json::string("Blocked Read Scope Topic")),
          ("raw", Json::string("This write must fail because key scope is read.")),
          ("category_slug", Json::string("general")),
        ])),
      ),
      403,
      expected_code="insufficient_scope",
    ),
  )

  // Malformed JSON -> 400 RFC 9457; Validation error -> 422 RFC 9457 with errors; Missing -> 404.
  let rw_api = m5_new_client(fixture)
  rw_api.set_header("authorization", "Bearer " + moon_write_key)
  let bad_json_res = rw_api.request(
    @http.Method::Post,
    "/api/v1/topics",
    body=@http.Body::from_text("{not valid json"),
    headers=[("content-type", "application/json")],
  )
  ignore(m5_assert_problem("malformed json", bad_json_res, 400, expected_code="invalid_json"))
  ignore(
    m5_assert_problem(
      "short topic 422",
      rw_api.post_json(
        "/api/v1/topics",
        Json::object(Map([
          ("title", Json::string("hi")),
          ("raw", Json::string("short")),
          ("category_id", Json::number(2.0)),
        ])),
      ),
      422,
      expected_code="validation_failed",
      expect_errors=true,
    ),
  )
  ignore(
    m5_assert_problem(
      "missing topic 404",
      rw_api.get("/api/v1/topics/999999"),
      404,
      expected_code="not_found",
    ),
  )
  ignore(
    m5_assert_problem(
      "missing user 404",
      rw_api.get("/api/v1/users/no_such_user"),
      404,
      expected_code="not_found",
    ),
  )

  // Member write lifecycle: create topic -> read -> patch -> reply -> edit reply -> react -> like -> delete reply -> delete topic.
  let created_topic_res = m5_expect(
    "create topic api",
    rw_api.post_json(
      "/api/v1/topics",
      Json::object(Map([
        ("title", Json::string("API Created Discourse Topic")),
        ("raw", Json::string("Initial body created via REST API with markdown **support**.")),
        ("category_slug", Json::string("general")),
        ("tags", Json::array([Json::string("api-v1"), Json::string("rest")])),
      ])),
    ),
    201,
  )
  let created_topic_json = @json.parse(created_topic_res.text()) catch {
    _ => fail("invalid topic create JSON")
  }
  let topic_id = match created_topic_json {
    Json::Object(m) =>
      match m.get("topic") {
        Some(Json::Object(tm)) =>
          match tm.get("id") {
            Some(Json::Number(n, ..)) => n.to_int64()
            _ => fail("missing topic id")
          }
        _ => fail("missing topic object")
      }
    _ => fail("expected json object")
  }
  let op_post_id = match created_topic_json {
    Json::Object(m) =>
      match m.get("post") {
        Some(Json::Object(pm)) =>
          match pm.get("id") {
            Some(Json::Number(n, ..)) => n.to_int64()
            _ => fail("missing op post id")
          }
        _ => fail("missing post object")
      }
    _ => fail("expected json object")
  }

  let fetched_topic = m5_expect(
    "get created topic",
    rw_api.get("/api/v1/topics/" + topic_id.to_string()),
    200,
  )
  if !fetched_topic.text().contains("API Created Discourse Topic") ||
    !fetched_topic.text().contains("api-v1") {
    fail("created topic missing expected payload: " + fetched_topic.text())
  }

  // Regular author can rename title, but cannot toggle staff moderation flags (closed: true -> 403).
  ignore(
    m5_assert_problem(
      "non-staff cannot close via patch",
      rw_api.request(
        @http.Method::Patch,
        "/api/v1/topics/" + topic_id.to_string(),
        body=@http.Body::from_text(
          Json::object(Map([("closed", Json::boolean(true))])).stringify(),
        ),
        headers=[("content-type", "application/json")],
      ),
      403,
      expected_code="forbidden",
    ),
  )
  let patched_topic = m5_expect(
    "patch topic title",
    rw_api.request(
      @http.Method::Patch,
      "/api/v1/topics/" + topic_id.to_string(),
      body=@http.Body::from_text(
        Json::object(Map([("title", Json::string("API Renamed Discourse Topic"))])).stringify(),
      ),
      headers=[("content-type", "application/json")],
    ),
    200,
  )
  if !patched_topic.text().contains("API Renamed Discourse Topic") {
    fail("patched topic must return updated title")
  }

  // Create reply via API.
  let created_reply = m5_expect(
    "create reply api",
    rw_api.post_json(
      "/api/v1/topics/" + topic_id.to_string() + "/posts",
      Json::object(Map([
        ("raw", Json::string("API reply referencing post #1.")),
        ("reply_to_post_number", Json::number(1.0)),
      ])),
    ),
    201,
  )
  let reply_id = match (@json.parse(created_reply.text()) catch { _ => Json::null() }) {
    Json::Object(m) =>
      match m.get("post") {
        Some(Json::Object(pm)) =>
          match pm.get("id") {
            Some(Json::Number(n, ..)) => n.to_int64()
            _ => fail("missing reply id")
          }
        _ => fail("missing post object on reply")
      }
    _ => fail("invalid reply json")
  }

  // Patch reply & verify version bump.
  let patched_reply = m5_expect(
    "patch reply api",
    rw_api.request(
      @http.Method::Patch,
      "/api/v1/posts/" + reply_id.to_string(),
      body=@http.Body::from_text(
        Json::object(Map([("raw", Json::string("Updated API reply content."))])).stringify(),
      ),
      headers=[("content-type", "application/json")],
    ),
    200,
  )
  if !patched_reply.text().contains("\"version\":2") ||
    !patched_reply.text().contains("Updated API reply content.") {
    fail("patched post must reflect incremented version and body: " + patched_reply.text())
  }

  // React to post via API (valid + invalid).
  ignore(
    m5_assert_problem(
      "invalid reaction key",
      rw_api.post_json(
        "/api/v1/posts/" + reply_id.to_string() + "/react",
        Json::object(Map([("reaction", Json::string("bogus"))])),
      ),
      422,
      expected_code="validation_failed",
      expect_errors=true,
    ),
  )
  let reacted = m5_expect(
    "react rocket",
    rw_api.post_json(
      "/api/v1/posts/" + reply_id.to_string() + "/react",
      Json::object(Map([("reaction", Json::string("rocket"))])),
    ),
    200,
  )
  if !reacted.text().contains("\"rocket\"") {
    fail("reaction response missing rocket summary: " + reacted.text())
  }

  // Self-like rejected with 422; admin like toggles on & returns like_count=1.
  ignore(
    m5_assert_problem(
      "self like denied",
      rw_api.post_json("/api/v1/posts/" + op_post_id.to_string() + "/like", Json::object(Map([]))),
      422,
      expected_code="cannot_like_own_post",
    ),
  )
  let admin_api = m5_new_client(fixture)
  admin_api.set_header("authorization", "Bearer " + admin_write_key)
  let liked_res = m5_expect(
    "admin likes post",
    admin_api.post_json("/api/v1/posts/" + op_post_id.to_string() + "/like", Json::object(Map([]))),
    200,
  )
  if !liked_res.text().contains("\"liked\":true") || !liked_res.text().contains("\"like_count\":1") {
    fail("like toggle must increment like_count: " + liked_res.text())
  }

  // Cannot delete opening post independently via /posts/:id (422); can delete reply & topic.
  ignore(
    m5_assert_problem(
      "delete op via /posts denied",
      rw_api.delete("/api/v1/posts/" + op_post_id.to_string()),
      422,
      expected_code="cannot_delete_opening_post",
    ),
  )
  ignore(m5_expect("delete reply api", rw_api.delete("/api/v1/posts/" + reply_id.to_string()), 200))
  ignore(m5_expect("delete topic api", rw_api.delete("/api/v1/topics/" + topic_id.to_string()), 200))
  ignore(
    m5_assert_problem(
      "deleted topic 404",
      rw_api.get("/api/v1/topics/" + topic_id.to_string()),
      404,
      expected_code="not_found",
    ),
  )

  // Admin-only API endpoints & privacy isolation.
  ignore(
    m5_assert_problem(
      "member cannot create category",
      rw_api.post_json(
        "/api/v1/categories",
        Json::object(Map([("name", Json::string("BlockedCat")), ("color", Json::string("123456"))])),
      ),
      403,
      expected_code="forbidden",
    ),
  )
  let cat_created = m5_expect(
    "admin creates category api",
    admin_api.post_json(
      "/api/v1/categories",
      Json::object(Map([
        ("name", Json::string("API Dev")),
        ("slug", Json::string("api-dev")),
        ("color", Json::string("25aae2")),
        ("description", Json::string("Created over REST")),
        ("topic_template", Json::string("Endpoint: ")),
      ])),
    ),
    201,
  )
  if !cat_created.text().contains("\"slug\":\"api-dev\"") ||
    !cat_created.text().contains("\"topic_template\":\"Endpoint:\"") {
    fail("created category payload incomplete: " + cat_created.text())
  }

  // User listing & admin patch without exposing sensitive credentials.
  let users_res = m5_expect("list users api", admin_api.get("/api/v1/users?q=moon"), 200)
  let users_text = users_res.text()
  if !users_text.contains("\"username\":\"moon\"") ||
    users_text.contains("password_hash") ||
    users_text.contains("totp_secret") ||
    users_text.contains("moon@forum.local") {
    fail("users API must expose public fields only: " + users_text)
  }
  let moon_rows = fixture.state.repo().all(
    @gen.user_model(),
    conditions=[@record.where_eq("username", @record.Text("moon"))],
    limit=Some(1),
  ) catch { _ => [] }
  let moon_id = match moon_rows {
    [u, ..] => u.id
    [] => fail("moon user missing")
  }
  ignore(
    m5_assert_problem(
      "member cannot patch user",
      rw_api.request(
        @http.Method::Patch,
        "/api/v1/users/" + moon_id.to_string(),
        body=@http.Body::from_text(Json::object(Map([("trust_level", Json::number(4.0))])).stringify()),
        headers=[("content-type", "application/json")],
      ),
      403,
      expected_code="forbidden",
    ),
  )
  let patched_user = m5_expect(
    "admin patches moon trust level",
    admin_api.request(
      @http.Method::Patch,
      "/api/v1/users/" + moon_id.to_string(),
      body=@http.Body::from_text(
        Json::object(Map([
          ("trust_level", Json::number(3.0)),
          ("title", Json::string("API Pioneer")),
        ])).stringify(),
      ),
      headers=[("content-type", "application/json")],
    ),
    200,
  )
  if !patched_user.text().contains("\"trust_level\":3") ||
    !patched_user.text().contains("\"title\":\"API Pioneer\"") {
    fail("admin user patch must persist: " + patched_user.text())
  }

  // Hidden 'see' category & Private Messages must be isolated from /api/v1/*.
  let pm_id = match (
    fixture.state.repo().insert(
      @gen.topic_model(),
      {
        id: 0L,
        title: "Secret PM Never Via REST",
        slug: "secret-pm-never-via-rest",
        category_id: 5L,
        user_id: moon_id,
        posts_count: 1L,
        reply_count: 0L,
        like_count: 0L,
        views: 0L,
        highest_post_number: 1L,
        last_posted_at: fixed_now,
        created_at: fixed_now,
        updated_at: fixed_now,
        pinned: false,
        closed: false,
        archived: false,
        deleted: false,
        excerpt: "secret pm",
        archetype: "private_message",
        slow_mode_seconds: 0L,
        split_from_topic_id: 0L,
        accepted_post_id: 0L,
        pinned_globally: false,
      },
    ) catch { _ => None }
  ) {
    Some(id) => id
    None => fail("pm insert failed")
  }
  ignore(
    m5_assert_problem(
      "pm hidden on api/v1/topics/:id",
      admin_api.get("/api/v1/topics/" + pm_id.to_string()),
      404,
      expected_code="not_found",
    ),
  )

  let api_dev_rows = fixture.state.repo().all(
    @gen.category_model(),
    conditions=[@record.where_eq("slug", @record.Text("api-dev"))],
    limit=Some(1),
  ) catch { _ => [] }
  let api_dev_id = match api_dev_rows {
    [c, ..] => c.id
    [] => fail("api-dev missing")
  }
  let grp_id = match (
    fixture.state.repo().insert(
      @gen.group_model(),
      {
        id: 0L,
        name: "ApiHiddenGroup",
        slug: "apihiddengroup",
        color: "111827",
        bio: "Hidden",
        visibility: 0L,
        member_count: 0L,
        created_at: fixed_now,
      },
    ) catch { _ => None }
  ) {
    Some(id) => id
    None => fail("hidden group insert failed")
  }
  ignore(
    fixture.state.repo().insert(
      @gen.category_group_model(),
      { id: 0L, category_id: api_dev_id, group_id: grp_id, permission: "see" },
    ) catch { _ => None },
  )
  let cats_for_moon = m5_expect("cats omit hidden for outsider", rw_api.get("/api/v1/categories"), 200)
  if cats_for_moon.text().contains("api-dev") {
    fail("hidden 'see' category must not leak on GET /api/v1/categories")
  }
}

///|
async test "outgoing webhooks sign payloads with hmac-sha256, log failures and support retry" {
  let fixture = open_fixture(".test_tmp/m5_webhooks")
  let admin_client = fixture.client
  let member_client = m5_new_client(fixture)
  let mod_client = m5_new_client(fixture)
  ignore(login(admin_client, "admin", demo_password))
  ignore(login(member_client, "moon", demo_password))
  ignore(login(mod_client, "ruby", demo_password))

  // Non-admins get 403 on /admin/webhooks.
  ignore(m5_expect("member /admin/webhooks", member_client.get("/admin/webhooks"), 403))
  ignore(m5_expect("mod /admin/webhooks", mod_client.get("/admin/webhooks"), 403))

  let admin_write_key = m5_create_api_key(admin_client, "admin", "wh-api", "write")
  let api_client = m5_new_client(fixture)
  api_client.set_header("authorization", "Bearer " + admin_write_key)

  let received_events : Array[String] = []
  let received_sigs : Array[String] = []
  let received_bodies : Array[String] = []
  let fail_mode : Ref[Bool] = Ref(false)
  let hook_key = "wh_signing_token_alpha_42"

  @async.with_task_group(async fn(group) {
    let addr = @socket.Addr::parse("127.0.0.1:0")
    let srv = @async_http.Server::Server(addr, reuse_addr=true)
    let port = srv.addr.port()
    group.add_defer(fn() { srv.close() })
    group.spawn_bg(no_wait=true, allow_failure=true, async fn() {
      srv.run_forever(allow_failure=true, async fn(req, reader, conn) {
        let body = m5_read_body(reader)
        let ev = req.headers.get(@async_http.CaseInsensitiveString("x-moonlite-event")).unwrap_or("")
        let sig = req.headers.get(@async_http.CaseInsensitiveString("x-moonlite-signature-256")).unwrap_or("")
        received_events.push(ev)
        received_sigs.push(sig)
        received_bodies.push(body)
        if fail_mode.val {
          conn.send_response(500, "Internal Server Error")
          conn.write_string("endpoint down")
          conn.end_response()
        } else {
          conn.send_response(200, "OK")
          conn.write_string("accepted")
          conn.end_response()
        }
      })
    })

    // Admin creates webhook subscribing to topic_created, post_created, flag_created.
    let wh_csrf = csrf_from(admin_client, "/admin/webhooks")
    let target_url = "http://127.0.0.1:" + port.to_string() + "/hook"
    ignore(
      m5_expect(
        "create webhook",
        admin_client.post_form("/admin/webhooks", [
          ("name", "Local Receiver"),
          ("payload_url", target_url),
          ("secret", hook_key),
          ("events", "topic_created,post_created,flag_created"),
          ("active", "on"),
          ("_csrf", wh_csrf),
        ]),
        303,
      ),
    )

    let hooks = fixture.state.repo().all(
      @gen.webhook_model(),
      order=Some("id"),
      direction=@record.Desc,
      limit=Some(1),
    ) catch { _ => [] }
    let hook_id = match hooks {
      [h, ..] => h.id
      [] => fail("webhook row not created")
    }

    // Admin triggers Ping -> receiver receives 'ping' with valid HMAC-SHA256 signature.
    ignore(
      m5_expect(
        "ping webhook",
        admin_client.post_form(
          "/admin/webhooks/" + hook_id.to_string() + "/ping",
          [("_csrf", wh_csrf)],
        ),
        303,
      ),
    )
    if received_events.length() != 1 || received_events[0] != "ping" {
      fail("expected ping event at webhook receiver, got " + received_events.length().to_string())
    }
    let expected_ping_sig = @server.webhook_signature_header(hook_key, received_bodies[0])
    if received_sigs[0] != expected_ping_sig {
      fail("ping HMAC signature mismatch: got " + received_sigs[0] + " wanted " + expected_ping_sig)
    }

    // Creating a topic via REST triggers signed 'topic_created' webhook.
    let created_topic_res = m5_expect(
      "api topic for webhook",
      api_client.post_json(
        "/api/v1/topics",
        Json::object(Map([
          ("title", Json::string("Webhook Triggered Topic Title")),
          ("raw", Json::string("Creating a topic should notify subscribed webhooks.")),
          ("category_id", Json::number(2.0)),
        ])),
      ),
      201,
    )
    let topic_id = match (@json.parse(created_topic_res.text()) catch { _ => Json::null() }) {
      Json::Object(m) =>
        match m.get("topic") {
          Some(Json::Object(tm)) =>
            match tm.get("id") {
              Some(Json::Number(n, ..)) => n.to_int64()
              _ => fail("missing topic id")
            }
          _ => fail("missing topic object")
        }
      _ => fail("invalid topic response")
    }
    if received_events.length() != 2 || received_events[1] != "topic_created" {
      fail("expected topic_created webhook delivery")
    }
    let expected_topic_sig = @server.webhook_signature_header(hook_key, received_bodies[1])
    if received_sigs[1] != expected_topic_sig {
      fail("topic_created HMAC signature mismatch")
    }

    // Flip endpoint to return 500 -> reply creation still returns 201, delivery logged failed (attempt=1).
    fail_mode.val = true
    ignore(
      m5_expect(
        "api reply during webhook 500",
        api_client.post_json(
          "/api/v1/topics/" + topic_id.to_string() + "/posts",
          Json::object(Map([
            ("raw", Json::string("Reply posted while webhook endpoint returns 500.")),
          ])),
        ),
        201,
      ),
    )
    let deliveries_after_fail = fixture.state.repo().all(
      @gen.webhook_delivery_model(),
      conditions=[@record.where_eq("webhook_id", @record.Int64(hook_id))],
      order=Some("id"),
      direction=@record.Desc,
      limit=Some(1),
    ) catch { _ => [] }
    let failed_delivery = match deliveries_after_fail {
      [d, ..] => d
      [] => fail("missing failed webhook delivery row")
    }
    if failed_delivery.event_name != "post_created" ||
      failed_delivery.status_code != 500L ||
      failed_delivery.success ||
      failed_delivery.attempt_count != 1L {
      fail("unexpected failed delivery metadata: status=" + failed_delivery.status_code.to_string())
    }

    // Restore receiver to 200 and retry failed delivery -> attempt_count=2, success=true, status_code=200.
    fail_mode.val = false
    let retry_csrf = csrf_from(admin_client, "/admin/webhooks")
    ignore(
      m5_expect(
        "retry webhook delivery",
        admin_client.post_form(
          "/admin/webhooks/deliveries/" + failed_delivery.id.to_string() + "/retry",
          [("_csrf", retry_csrf)],
        ),
        303,
      ),
    )
    let retried = match (
      fixture.state.repo().find(@gen.webhook_delivery_model(), failed_delivery.id) catch {
        _ => None
      }
    ) {
      Some(d) => d
      None => fail("retried delivery row missing")
    }
    if !retried.success || retried.status_code != 200L || retried.attempt_count != 2L {
      fail("retry must update delivery to success=true, status=200, attempt_count=2")
    }
    let last_idx = received_events.length() - 1
    if received_events[last_idx] != "post_created" ||
      received_sigs[last_idx] != @server.webhook_signature_header(hook_key, received_bodies[last_idx]) {
      fail("retried post_created delivery must carry valid HMAC signature")
    }
  })
}
