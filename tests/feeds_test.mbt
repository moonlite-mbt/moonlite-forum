//! RSS, sitemap and robots.

///|
async test "feeds and crawler endpoints expose public topics only" {
  let fixture = open_fixture(".test_tmp/feeds")
  let client = fixture.client
  let rss = anonymous_get(fixture, "/latest.rss")
  expect_status("rss", rss, 200)
  match rss.header("content-type") {
    Some(value) =>
      if !value.contains("rss+xml") {
        fail("rss must be served as application/rss+xml")
      }
    None => fail("rss must declare a content type")
  }
  let body = rss.text()
  for needle in ["<rss", "Welcome to the MoonLite forum", "/t/"] {
    if !body.contains(needle) {
      fail("rss is missing " + needle)
    }
  }
  let sitemap = anonymous_get(fixture, "/sitemap.xml")
  expect_status("sitemap", sitemap, 200)
  for needle in ["<urlset", "/t/how-do-you-structure-a-moonlite-app/2", "/c/general"] {
    if !sitemap.text().contains(needle) {
      fail("sitemap is missing " + needle)
    }
  }
  let robots = anonymous_get(fixture, "/robots.txt")
  expect_status("robots", robots, 200)
  if !robots.text().contains("Sitemap:") {
    fail("robots must point at the sitemap")
  }
  // Private messages never leak into crawler surfaces.
  ignore(login(client, "ruby", demo_password))
  let token = csrf_from(client, "/my/messages/new")
  let created = client.post_form("/my/messages", [
    ("recipients", "moon"),
    ("title", "Secret feed"),
    ("raw", "Do not index me."),
    ("_csrf", token),
  ])
  ignore(created.assert_status(303))
  let hidden = anonymous_get(fixture, "/latest.rss")
  if hidden.text().contains("Secret feed") {
    fail("private messages must stay out of the rss feed")
  }
  let sitemap_after = anonymous_get(fixture, "/sitemap.xml")
  if sitemap_after.text().contains("secret-feed") {
    fail("private messages must stay out of the sitemap")
  }
}

///|
async fn anonymous_get(fixture : Fixture, path : String) -> @test.TestResponse {
  let router = @server.router(fixture.state) catch {
    err => abort("router: " + @core.error_message(err))
  }
  let client = @test.TestClient::new(router.to_handler())
  client.get(path)
}
