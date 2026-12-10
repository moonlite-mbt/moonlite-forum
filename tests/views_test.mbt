//! The app/views package renders through the framework page shell.

///|
async test "views package pages render through the framework shell" {
  let fixture = open_fixture(".test_tmp/views_page")
  let client = fixture.client
  let page = client.get("/about").assert_status(200)
  let html = page.text()
  for needle in [
    "<!DOCTYPE html>",
    "<title>About</title>",
    "About MoonLite Forum",
    "nav-link nav-link-active",
    "<main class=\"page\">",
    "Welcome, guest.",
    "app/views",
    "/styles/moonlight-",
    "class=\"section-hero\"",
    "class=\"heading-section center mb-64\"",
    "class=\"features-item col-lg-4\"",
    "accordion-asked",
  ] {
    if !html.contains(needle) {
      fail("about page is missing " + needle)
    }
  }
  ignore(login(client, "moon", demo_password))
  let signed = client.get("/about").assert_status(200).text()
  if !signed.contains("Signed in as @moon.") {
    fail("the page context must carry the projected viewer")
  }
}
