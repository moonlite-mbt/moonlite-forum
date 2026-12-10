//! Whitebox unit tests for Discourse search operator parsing and snippet highlighting.

///|
test "parse_search_query extracts all Discourse operators and quoted phrases" {
  let q = parse_search_query(
    "\"moonbit framework\" in:title category:General #Routing @Alice status:solved after:2025-01-01 before:2026-12-31 order:likes",
  )
  if !q.in_title ||
    q.category != "general" ||
    q.tag != "routing" ||
    q.author != "alice" ||
    q.status != "solved" ||
    q.after != "2025-01-01" ||
    q.before != "2026-12-31" ||
    q.order != "likes" {
    fail("search operator extraction mismatch")
  }
  if q.terms.length() != 1 || q.terms[0] != "moonbit framework" {
    fail("expected quoted phrase preserved as single search term")
  }
}

///|
test "highlight_segments splits matches case-insensitively and preserves plain segments" {
  let segs = highlight_segments("Hello MoonLite forum on moonlite!", ["moonlite"])
  let matched : Array[String] = []
  let rebuilt = StringBuilder()
  for seg in segs {
    let (txt, flag) = seg
    rebuilt.write_string(txt)
    if flag {
      matched.push(txt)
    }
  }
  if rebuilt.to_string() != "Hello MoonLite forum on moonlite!" {
    fail("segments must round-trip input string cleanly")
  }
  if matched.length() != 2 || matched[0] != "MoonLite" || matched[1] != "moonlite" {
    fail("expected exact matched casing segments")
  }
}
