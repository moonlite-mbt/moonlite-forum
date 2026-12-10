//! Whitebox unit tests for Discourse markdown extensions and XSS sanitization.

///|
test "render_post_html supports details, spoilers, tables, tasks and strips polls" {
  let raw =
    #|Intro paragraph with [spoiler]**secret** text[/spoiler].
    #|
    #|[details="Click to expand"]
    #|Hidden paragraph inside details.
    #|[/details]
    #|
    #|Feature | Status
    #|--- | :---:
    #|Polls | Ready
    #|Tables | `escaped`
    #|
    #|- [ ] Open task
    #|- [x] Done task
    #|
    #|[poll type=multiple min=1 max=2 public=true]
    #|- Option A
    #|- Option B
    #|- Option C
    #|[/poll]
  let cooked = render_post_html(raw)
  for needle in [
    "<span class=\"md-spoiler\" data-spoiler=\"true\"",
    "<strong>secret</strong>",
    "<details class=\"md-details\"><summary>Click to expand</summary>",
    "<div class=\"md-table-wrap\"><table class=\"md-table\">",
    "style=\"text-align:center\"",
    "<ul class=\"md-task-list\">",
    "checked=\"checked\"",
  ] {
    if !cooked.contains(needle) {
      fail("cooked HTML missing expected fragment: " + needle + "\nActual:\n" + cooked)
    }
  }
  if cooked.contains("Option A") || cooked.contains("[poll") {
    fail("poll block must be stripped from post cooked HTML")
  }
  let preview = render_preview_html(raw)
  if !preview.contains("poll-preview-box") || !preview.contains("Option A") {
    fail("preview HTML must display poll preview box")
  }
}

///|
test "render_post_html escapes XSS payloads across details, spoilers and tables" {
  let raw =
    #|[details="<script>alert(1)</script>"]
    #|<img src=x onerror=alert(2)>
    #|[/details]
    #|
    #|Inline [spoiler]<svg onload=alert(3)>[/spoiler] here.
    #|
    #|Col A | Col B
    #|--- | ---
    #|<script>alert(4)</script> | [bad](javascript:alert(5))
  let cooked = render_post_html(raw)
  for bad in ["<script>", "<img", "<svg", "href=\"javascript:", "src=\"javascript:"] {
    if cooked.contains(bad) {
      fail("XSS payload leaked unescaped: " + bad + "\nHTML:\n" + cooked)
    }
  }
  if !cooked.contains("&lt;script&gt;") || !cooked.contains("&lt;img") || !cooked.contains("&lt;svg") {
    fail("expected HTML-escaped entities in output")
  }
}

///|
test "parse_polls extracts single, multiple, close timestamp and ignores code fences" {
  let raw =
    #|```markdown
    #|[poll]
    #|- Ignored A
    #|- Ignored B
    #|[/poll]
    #|```
    #|
    #|[poll name=release_vote type=multiple min=2 max=5 public=true close=2027-01-15T12:30]
    #|- Linux
    #|- macOS
    #|- Windows
    #|[/poll]
  let polls = parse_polls(raw)
  if polls.length() != 1 {
    fail("expected exactly 1 poll, got " + polls.length().to_string())
  }
  let p = polls[0]
  if p.name != "release_vote" || p.poll_type != "multiple" || !p.public_voters {
    fail("unexpected poll metadata")
  }
  if p.min_choices != 2L || p.max_choices != 3L || p.options.length() != 3 {
    fail("max choices must clamp to option count 3")
  }
  if p.closes_at <= 0L {
    fail("expected closes_at > 0 for ISO date")
  }
}
