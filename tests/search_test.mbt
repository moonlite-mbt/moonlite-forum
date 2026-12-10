//! End-to-end tests for Milestone 3: Discourse-style search syntax operators,
//! date ranges, relevance/metric sorting, XSS-safe snippet highlighting,
//! autocomplete filtering, and strict visibility isolation across PMs, hidden
//! categories, and staff whispers.

///|
fn url_encode_qp(raw : String) -> String {
  let sb = StringBuilder()
  for ch in raw {
    match ch {
      ' ' => sb.write_string("%20")
      '#' => sb.write_string("%23")
      '"' => sb.write_string("%22")
      ':' => sb.write_string("%3A")
      '@' => sb.write_string("%40")
      '<' => sb.write_string("%3C")
      '>' => sb.write_string("%3E")
      '(' => sb.write_string("%28")
      ')' => sb.write_string("%29")
      '/' => sb.write_string("%2F")
      '&' => sb.write_string("%26")
      _ => sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn index_of_substring(haystack : String, needle : String) -> Int {
  if needle.is_empty() {
    return 0
  }
  let h_len = haystack.length()
  let n_len = needle.length()
  if n_len > h_len {
    return -1
  }
  let mut i = 0
  while i <= h_len - n_len {
    let slice = haystack[i:i + n_len].to_owned()
    if slice == needle {
      return i
    }
    i = i + 1
  }
  -1
}

///|
async test "advanced search operators, quoted phrases, highlight and XSS safety" {
  let fixture = open_fixture(".test_tmp/search_operators")
  let admin_client = fixture.client
  ignore(login(admin_client, "admin", demo_password))

  // Create two distinct public categories so slugs and IDs are known deterministically.
  let cat_tok = csrf_from(admin_client, "/admin/categories")
  expect_status(
    "create cat alpha",
    admin_client.post_form("/admin/categories", [
      ("name", "Search Alpha"),
      ("slug", "searchcat-alpha"),
      ("color", "2563eb"),
      ("description", "Alpha search category"),
      ("position", "10"),
      ("_csrf", cat_tok),
    ]),
    303,
  )
  expect_status(
    "create cat beta",
    admin_client.post_form("/admin/categories", [
      ("name", "Search Beta"),
      ("slug", "searchcat-beta"),
      ("color", "16a34a"),
      ("description", "Beta search category"),
      ("position", "11"),
      ("_csrf", cat_tok),
    ]),
    303,
  )
  let alpha_cat = match fixture.state.repo().all(
    @gen.category_model(),
    conditions=[@record.where_eq("slug", @record.Text("searchcat-alpha"))],
    limit=Some(1),
  ) {
    [c, ..] => c
    [] => fail("missing searchcat-alpha")
  }
  let beta_cat = match fixture.state.repo().all(
    @gen.category_model(),
    conditions=[@record.where_eq("slug", @record.Text("searchcat-beta"))],
    limit=Some(1),
  ) {
    [c, ..] => c
    [] => fail("missing searchcat-beta")
  }

  let moon_client = @test.TestClient::new(fixture.client.handler)
  ignore(login(moon_client, "moon", demo_password))
  let t1_tok = csrf_from(moon_client, "/t/new")
  let t1_resp = moon_client.post_form("/t", [
    ("title", "Signal Pipeline Guide"),
    ("category_id", alpha_cat.id.to_string()),
    ("tags", "searchtag"),
    ("raw", "Use quantum calibration daily to keep beacons aligned."),
    ("_csrf", t1_tok),
  ])
  expect_status("create topic 1", t1_resp, 303)
  let t1_path = match t1_resp.header("location") {
    Some(loc) => loc
    None => fail("missing topic 1 redirect")
  }
  let t1_id = topic_id_from_location(t1_path)

  // Reply by ruby and accept as solution on topic 1.
  let ruby_client = @test.TestClient::new(fixture.client.handler)
  ignore(login(ruby_client, "ruby", demo_password))
  let r_tok = csrf_from(ruby_client, t1_path)
  expect_status(
    "ruby reply topic 1",
    ruby_client.post_form(t1_path + "/posts", [
      ("raw", "Ruby recommends running rubybeacon verification after calibration."),
      ("_csrf", r_tok),
    ]),
    303,
  )
  let p2_id = post_id_of(fixture, t1_id, 2L)
  let accept_tok = csrf_from(moon_client, t1_path)
  expect_status(
    "accept solution topic 1",
    moon_client.post_form(
      t1_path + "/posts/" + p2_id.to_string() + "/accept",
      [("_csrf", accept_tok)],
    ),
    303,
  )

  // Topic 2 in beta category, calibration in title, reversed words for quote test, closed.
  let t2_tok = csrf_from(moon_client, "/t/new")
  let t2_resp = moon_client.post_form("/t", [
    ("title", "Quantum Calibration Vaultbox"),
    ("category_id", beta_cat.id.to_string()),
    ("raw", "Calibration quantum historical notes for legacy nodes."),
    ("_csrf", t2_tok),
  ])
  expect_status("create topic 2", t2_resp, 303)
  let t2_path = match t2_resp.header("location") {
    Some(loc) => loc
    None => fail("missing topic 2 redirect")
  }
  let t2_id = topic_id_from_location(t2_path)
  ignore(
    fixture.state.repo().execute(
      "UPDATE topics SET closed = 1 WHERE id = ?",
      [@record.Int64(t2_id)],
    ),
  )

  // Topic 3 with literal <script>alert(1)</script> text in body to test XSS-safe highlight.
  let t3_tok = csrf_from(moon_client, "/t/new")
  expect_status(
    "create topic 3 XSS probe",
    moon_client.post_form("/t", [
      ("title", "Sanitizer Check Topic"),
      ("category_id", alpha_cat.id.to_string()),
      ("raw", "Testing literal token <script>alert(99)</script> payload safety."),
      ("_csrf", t3_tok),
    ]),
    303,
  )

  // 1) in:title matches only Topic 2 ("Quantum Calibration Vaultbox"), not Topic 1 ("Signal Pipeline Guide").
  let in_title_html = moon_client.get(
    "/search?q=" + url_encode_qp("in:title calibration"),
  ).assert_status(200).text()
  if !in_title_html.contains("Vaultbox") ||
    in_title_html.contains("Signal Pipeline Guide") {
    fail("in:title operator failed to isolate title-only match")
  }
  if !in_title_html.contains("<mark class=\"search-highlight\">") {
    fail("expected search-highlight mark tag in results")
  }

  // 2) category:<slug> restricts strictly to that category.
  let cat_html = moon_client.get(
    "/search?q=" + url_encode_qp("category:searchcat-alpha calibration"),
  ).assert_status(200).text()
  if !cat_html.contains("Signal Pipeline Guide") ||
    cat_html.contains("Vaultbox") {
    fail("category:searchcat-alpha filter failed")
  }

  // 3) #<tag> restricts to tagged topic.
  let tag_html = moon_client.get(
    "/search?q=" + url_encode_qp("#searchtag"),
  ).assert_status(200).text()
  if !tag_html.contains("Signal Pipeline Guide") ||
    tag_html.contains("Vaultbox") {
    fail("#searchtag filter failed")
  }

  // 4) @<username> restricts to posts authored by that user.
  let author_html = moon_client.get(
    "/search?q=" + url_encode_qp("@ruby rubybeacon"),
  ).assert_status(200).text()
  if !author_html.contains("Signal Pipeline Guide") ||
    !author_html.contains("rubybeacon") {
    fail("@ruby filter failed")
  }
  let wrong_author_html = moon_client.get(
    "/search?q=" + url_encode_qp("@admin rubybeacon"),
  ).assert_status(200).text()
  if wrong_author_html.contains("Signal Pipeline Guide") {
    fail("@admin should not match ruby's reply")
  }

  // 5) status:solved, status:unsolved, status:closed, status:open.
  let solved_html = moon_client.get(
    "/search?q=" + url_encode_qp("status:solved calibration"),
  ).assert_status(200).text()
  if !solved_html.contains("Signal Pipeline Guide") ||
    solved_html.contains("Vaultbox") {
    fail("status:solved filter mismatch")
  }
  let closed_html = moon_client.get(
    "/search?q=" + url_encode_qp("status:closed calibration"),
  ).assert_status(200).text()
  if !closed_html.contains("Vaultbox") ||
    closed_html.contains("Signal Pipeline Guide") {
    fail("status:closed filter mismatch")
  }
  let open_html = moon_client.get(
    "/search?q=" + url_encode_qp("status:open calibration"),
  ).assert_status(200).text()
  if !open_html.contains("Signal Pipeline Guide") ||
    open_html.contains("Vaultbox") {
    fail("status:open filter mismatch")
  }

  // 6) Quoted exact phrase matches contiguous "quantum calibration daily" (Topic 1 only).
  let phrase_html = moon_client.get(
    "/search?q=" + url_encode_qp("\"quantum calibration daily\""),
  ).assert_status(200).text()
  if !phrase_html.contains("Signal Pipeline Guide") ||
    phrase_html.contains("Vaultbox") {
    fail("quoted phrase failed to match exact sequence")
  }

  // 7) Dropdown/query parameter combination without inline operators.
  let form_html = moon_client.get(
    "/search?q=calibration&category=searchcat-alpha&status=solved&author=moon",
  ).assert_status(200).text()
  if !form_html.contains("Signal Pipeline Guide") ||
    form_html.contains("Vaultbox") {
    fail("dropdown filter query parameters failed")
  }

  // 8) Highlight XSS safety: searching a <script> token must never emit raw <script>alert(.
  let xss_html = moon_client.get(
    "/search?q=" + url_encode_qp("payload"),
  ).assert_status(200).text()
  if !xss_html.contains("Sanitizer Check Topic") ||
    xss_html.contains("<script>alert(99)") {
    fail("raw script tag leaked into search highlight snippet")
  }
  let xss_query_html = moon_client.get(
    "/search?q=" + url_encode_qp("<script>alert(99)</script>"),
  ).assert_status(200).text()
  if xss_query_html.contains("<script>alert(99)</script>") {
    fail("script payload reflected unescaped in search page")
  }
}

///|
async test "search date filters and sorting modes (relevance, latest, likes, views)" {
  let fixture = open_fixture(".test_tmp/search_sort_dates")
  let client = fixture.client
  let repo = fixture.state.repo()
  let now = fixture.state.now_micros()

  let ts_jan = 1736467200000000L // 2025-01-10T00:00:00Z
  let ts_jun = 1749945600000000L // 2025-06-15T00:00:00Z
  let ts_nov = 1763596800000000L // 2025-11-20T00:00:00Z

  let seeds : Array[(String, String, Int64, Int64, Int64)] = [
    ("SortOne Generic Heading", "Notes about luminary performance.", ts_jan, 1L, 10L),
    ("SortTwo Generic Heading", "Detailed luminary metrics with likes.", ts_jun, 42L, 50L),
    ("SortThree Luminary Title", "Luminary summary with highest views.", ts_nov, 5L, 999L),
  ]
  for entry in seeds {
    let (title, raw, ts, likes, views) = entry
    let t = repo.insert(
      @gen.topic_model(),
      {
        id: 0L,
        title,
        slug: "sort-topic-" + ts.to_string(),
        category_id: 2L,
        user_id: 1L,
        posts_count: 1L,
        reply_count: 0L,
        like_count: likes,
        views,
        highest_post_number: 1L,
        last_posted_at: ts,
        created_at: ts,
        updated_at: ts,
        pinned: false,
        closed: false,
        archived: false,
        deleted: false,
        excerpt: raw,
        archetype: "regular",
        slow_mode_seconds: 0L,
        split_from_topic_id: 0L,
        accepted_post_id: 0L,
        pinned_globally: false,
      },
    ) catch {
      err => fail("seed topic failed: " + @record.DbError::message(err))
    }
    let tid = match t {
      Some(row_id) => row_id
      None => fail("insert topic returned none")
    }
    ignore(
      repo.insert(
        @gen.post_model(),
        {
          id: 0L,
          topic_id: tid,
          user_id: 1L,
          post_number: 1L,
          reply_to_post_number: 0L,
          post_type: 1L,
          raw,
          cooked: "<p>" + raw + "</p>",
          like_count: likes,
          reads: 1L,
          word_count: 5L,
          wiki: false,
          deleted: false,
          version: 1L,
          created_at: ts,
          updated_at: now,
        },
      ),
    )
  }

  // Date range: after:2025-06-01 before:2025-07-01 isolates SortTwo only.
  let date_html = client.get(
    "/search?q=" + url_encode_qp("luminary after:2025-06-01 before:2025-07-01"),
  ).assert_status(200).text()
  if !date_html.contains("SortTwo Generic Heading") ||
    date_html.contains("SortOne Generic Heading") ||
    date_html.contains("SortThree") {
    fail("after/before date range filter failed")
  }

  // Latest order: Nov (SortThree) -> Jun (SortTwo) -> Jan (SortOne).
  let latest_html = client.get(
    "/search?q=luminary&order=latest",
  ).assert_status(200).text()
  let idx_nov = index_of_substring(latest_html, "SortThree")
  let idx_jun = index_of_substring(latest_html, "SortTwo")
  let idx_jan = index_of_substring(latest_html, "SortOne")
  if idx_nov < 0 || idx_jun < 0 || idx_jan < 0 || !(idx_nov < idx_jun && idx_jun < idx_jan) {
    fail("order=latest ordering wrong")
  }

  // Likes order: SortTwo (42) -> SortThree (5) -> SortOne (1).
  let likes_html = client.get(
    "/search?q=luminary&order=likes",
  ).assert_status(200).text()
  let l_two = index_of_substring(likes_html, "SortTwo")
  let l_three = index_of_substring(likes_html, "SortThree")
  let l_one = index_of_substring(likes_html, "SortOne")
  if l_two < 0 || l_three < 0 || l_one < 0 || !(l_two < l_three && l_three < l_one) {
    fail("order=likes ordering wrong")
  }

  // Views order: SortThree (999) -> SortTwo (50) -> SortOne (10).
  let views_html = client.get(
    "/search?q=luminary&order=views",
  ).assert_status(200).text()
  let v_three = index_of_substring(views_html, "SortThree")
  let v_two = index_of_substring(views_html, "SortTwo")
  let v_one = index_of_substring(views_html, "SortOne")
  if v_three < 0 || v_two < 0 || v_one < 0 || !(v_three < v_two && v_two < v_one) {
    fail("order=views ordering wrong")
  }

  // Relevance order: SortThree (title + body match) ranks above SortOne (body-only match).
  let rel_html = client.get(
    "/search?q=luminary&order=relevance",
  ).assert_status(200).text()
  let r_three = index_of_substring(rel_html, "SortThree")
  let r_one = index_of_substring(rel_html, "SortOne")
  if r_three < 0 || r_one < 0 || !(r_three < r_one) {
    fail("order=relevance must rank title match before body-only match")
  }
}

///|
async test "search and autocomplete enforce strict ACL isolation for PMs, hidden categories and whispers" {
  let fixture = open_fixture(".test_tmp/search_acl")
  let admin_client = fixture.client
  ignore(login(admin_client, "admin", demo_password))

  // Outsider regular member (not in secretguild, not staff).
  let outsider_client = @test.TestClient::new(fixture.client.handler)
  let reg_csrf = csrf_from(outsider_client, "/signup")
  expect_status(
    "signup outsider",
    outsider_client.post_form("/users", [
      ("username", "searchoutsider"),
      ("name", "Search Outsider"),
      ("email", "searchoutsider@forum.local"),
      ("password", "super-secret-1"),
      ("_csrf", reg_csrf),
    ]),
    303,
  )
  ignore(
    fixture.state.repo().execute(
      "UPDATE users SET approved = 1, trust_level = 1 WHERE username = 'searchoutsider'",
      [],
    ),
  )

  // Group secretguild containing moon (id 3), NOT searchoutsider.
  let grp_tok = csrf_from(admin_client, "/admin/groups")
  expect_status(
    "create secretguild group",
    admin_client.post_form("/admin/groups", [
      ("name", "Secret Guild"),
      ("slug", "secretguild"),
      ("bio", "Members only"),
      ("_csrf", grp_tok),
    ]),
    303,
  )
  let secret_group = match fixture.state.repo().all(
    @gen.group_model(),
    conditions=[@record.where_eq("slug", @record.Text("secretguild"))],
    limit=Some(1),
  ) {
    [g, ..] => g
    [] => fail("missing secretguild")
  }
  let grp_mem_tok = csrf_from(admin_client, "/admin/groups/" + secret_group.id.to_string())
  expect_status(
    "add moon to secretguild",
    admin_client.post_form(
      "/admin/groups/" + secret_group.id.to_string() + "/members",
      [("username", "moon"), ("_csrf", grp_mem_tok)],
    ),
    303,
  )

  // Restricted category secret-vault bound to secretguild with `see` permission.
  let cat_tok = csrf_from(admin_client, "/admin/categories")
  expect_status(
    "create restricted secret-vault category",
    admin_client.post_form("/admin/categories", [
      ("name", "Secret Vault"),
      ("slug", "secret-vault"),
      ("color", "dc2626"),
      ("description", "Private vault"),
      ("position", "20"),
      ("_csrf", cat_tok),
    ]),
    303,
  )
  let vault_cat = match fixture.state.repo().all(
    @gen.category_model(),
    conditions=[@record.where_eq("slug", @record.Text("secret-vault"))],
    limit=Some(1),
  ) {
    [c, ..] => c
    [] => fail("missing secret-vault category")
  }
  ignore(
    fixture.state.repo().insert(
      @gen.category_group_model(),
      {
        id: 0L,
        category_id: vault_cat.id,
        group_id: secret_group.id,
        permission: "see",
      },
    ),
  )

  // Admin creates a topic inside secret-vault; moon (member of secretguild) can view & search it.
  let t_tok = csrf_from(admin_client, "/t/new")
  expect_status(
    "admin posts in secret-vault",
    admin_client.post_form("/t", [
      ("title", "TopSecret Vault Blueprint"),
      ("category_id", vault_cat.id.to_string()),
      ("raw", "Classified vaultsecretphrase coordinates inside hidden category."),
      ("_csrf", t_tok),
    ]),
    303,
  )
  let moon_client = @test.TestClient::new(fixture.client.handler)
  ignore(login(moon_client, "moon", demo_password))

  // Admin creates a staff whisper on public topic #1 (Welcome) and a PM to moon.
  let t1_tok = csrf_from(admin_client, welcome_path)
  expect_status(
    "admin whisper on topic 1",
    admin_client.post_form(welcome_path + "/posts", [
      ("raw", "Internal moderator staffnotevault note."),
      ("whisper", "1"),
      ("_csrf", t1_tok),
    ]),
    303,
  )
  let pm_tok = csrf_from(admin_client, "/my/messages/new")
  expect_status(
    "admin sends PM to moon",
    admin_client.post_form("/my/messages", [
      ("recipients", "moon"),
      ("title", "PM Secret Rendezvous"),
      ("raw", "Private pmsecretphrase details."),
      ("_csrf", pm_tok),
    ]),
    303,
  )

  let anon_client = @test.TestClient::new(fixture.client.handler)

  // Anonymous & outsider: CANNOT see hidden category, hidden category slug, PM, or whisper.
  for client in [anon_client, outsider_client] {
    let vault_res = client.get("/search?q=vaultsecretphrase").assert_status(200).text()
    if vault_res.contains("TopSecret Vault Blueprint") {
      fail("restricted category topic leaked in /search")
    }
    let cat_probe = client.get(
      "/search?q=" + url_encode_qp("category:secret-vault"),
    ).assert_status(200).text()
    if cat_probe.contains("TopSecret Vault Blueprint") ||
      cat_probe.contains("value=\"secret-vault\"") {
      fail("restricted category leaked in /search filter options or hits")
    }
    let ac = client.get("/search/autocomplete?q=secret").assert_status(200).text()
    if ac.contains("TopSecret Vault Blueprint") ||
      ac.contains("secret-vault") ||
      ac.contains("PM Secret Rendezvous") {
      fail("restricted category or PM leaked in /search/autocomplete")
    }
    let whisper_res = client.get("/search?q=staffnotevault").assert_status(200).text()
    if whisper_res.contains("search-snippet") || whisper_res.contains("Welcome to the MoonLite") {
      fail("staff whisper leaked to non-staff in /search")
    }
    let pm_res = client.get("/search?q=pmsecretphrase").assert_status(200).text()
    if pm_res.contains("search-snippet") || pm_res.contains("PM Secret Rendezvous") {
      fail("PM leaked to /search")
    }
  }

  // Moon (group member, non-staff): sees secret-vault in search & autocomplete,
  // but STILL does NOT see staff whisper or PM in global /search.
  let moon_vault = moon_client.get("/search?q=vaultsecretphrase").assert_status(200).text()
  if !moon_vault.contains("TopSecret Vault Blueprint") {
    fail("authorized group member should find secret-vault topic in /search")
  }
  let moon_ac = moon_client.get("/search/autocomplete?q=secret").assert_status(200).text()
  if !moon_ac.contains("TopSecret Vault Blueprint") ||
    !moon_ac.contains("category:secret-vault") {
    fail("authorized group member missing secret-vault in /search/autocomplete")
  }
  if moon_ac.contains("PM Secret Rendezvous") {
    fail("PM leaked into /search/autocomplete for participant")
  }
  let moon_whisper = moon_client.get("/search?q=staffnotevault").assert_status(200).text()
  if moon_whisper.contains("search-snippet") || moon_whisper.contains("Welcome to the MoonLite") {
    fail("staff whisper leaked to regular group member in /search")
  }
  let moon_pm = moon_client.get("/search?q=pmsecretphrase").assert_status(200).text()
  if moon_pm.contains("search-snippet") || moon_pm.contains("PM Secret Rendezvous") {
    fail("PM leaked into public /search for PM participant")
  }

  // Admin (staff): finds staff whisper, still does NOT see PM in public /search.
  let admin_whisper = admin_client.get("/search?q=staffnotevault").assert_status(200).text()
  if !admin_whisper.contains("search-snippet") || !admin_whisper.contains("Internal moderator") {
    fail("staff should be able to search whispers")
  }
  let admin_pm = admin_client.get("/search?q=pmsecretphrase").assert_status(200).text()
  if admin_pm.contains("search-snippet") || admin_pm.contains("PM Secret Rendezvous") {
    fail("PM leaked into public /search for admin")
  }
}
