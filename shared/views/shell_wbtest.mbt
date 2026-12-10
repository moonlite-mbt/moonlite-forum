///|
test "the shell renders navigation, flash and the page body" {
  let frame = Frame::new(i18n=en_i18n(), 
    site_name="MoonLite",
    csrf_token="token",
    viewer=None,
    notice=Some("Saved"),
    alert=None,
    stylesheet=None,
    now=0L,
    path="/latest",
    script=None,
  )
  let html = @view.render(page(frame, "Latest", [@view.h1([@view.text("Hi")])]))
  for needle in [
    "<!DOCTYPE html>",
    "<title>Latest</title>",
    "MoonLite",
    "nav-link nav-link-active",
    "flash-notice",
    "Saved",
    "<h1>Hi</h1>",
  ] {
    if !html.contains(needle) {
      fail("shell is missing " + needle)
    }
  }
  if html.contains("flash-alert") {
    fail("an absent alert must not render")
  }
}

///|
test "relative time and pluralisation stay pure" {
  let now = 1000000000L
  if time_ago(now, now) != "just now" {
    fail("the current timestamp is just now")
  }
  if time_ago(now, now - 5L * 60000000L) != "5m" {
    fail("five minutes must render as 5m")
  }
  if time_ago(now, now - 26L * 3600000000L) != "1d" {
    fail("26 hours must render as 1d")
  }
  if pluralize(1L, "reply", "replies") != "1 reply" {
    fail("singular counts do not pluralise")
  }
  if pluralize(3L, "reply", "replies") != "3 replies" {
    fail("plural counts use the plural form")
  }
}

///|
test "topic and category paths are derived from ids and slugs" {
  let topic : TopicView = {
    id: 7L,
    title: "Hello",
    slug: "hello",
    category_id: 2L,
    user_id: 1L,
    posts_count: 1L,
    reply_count: 0L,
    like_count: 0L,
    views: 0L,
    highest_post_number: 1L,
    last_posted_at: 0L,
    created_at: 0L,
    updated_at: 0L,
    pinned: false,
    closed: false,
    archived: false,
    deleted: false,
    excerpt: "",
    archetype: "regular",
    slow_mode_seconds: 0L,
    split_from_topic_id: 0L,
    accepted_post_id: 0L,
    pinned_globally: false,
  }
  if topic_path_view(topic) != "/t/hello/7" {
    fail("topic paths use the slug and id")
  }
  if topic_last_path_view(topic) != "/t/hello/7#post-1" {
    fail("last post links anchor the highest post number")
  }
}
