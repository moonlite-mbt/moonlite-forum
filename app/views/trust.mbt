//! Trust level display helpers.

///|
pub fn trust_level_name(level : Int64) -> String {
  match level {
    0 => "New user"
    1 => "Basic user"
    2 => "Member"
    3 => "Regular"
    4 => "Leader"
    _ => "Member"
  }
}

///|
pub fn trust_level_badge(level : Int64) -> String {
  "TL" + level.to_string()
}

///|
pub(all) struct TrustProgress {
  level : Int64
  posts : Int64
  likes : Int64
  days : Int64
  next_level : Int64
  posts_needed : Int64
  likes_needed : Int64
  days_needed : Int64
}

///|
pub fn trust_progress_nodes(progress : TrustProgress) -> Array[@view.VNode] {
  let nodes : Array[@view.VNode] = [
    @view.div([
      @view.span([
        @view.text(trust_level_badge(progress.level) + " · " + trust_level_name(progress.level)),
      ], attrs=[@view.attr_class("trust-level")]),
      @view.span([
        @view.text(
          progress.posts.to_string() + " posts · " +
          progress.likes.to_string() + " likes · " +
          progress.days.to_string() + " days",
        ),
      ], attrs=[@view.attr_class("trust-stats")]),
    ], attrs=[@view.attr_class("trust-head")]),
  ]
  if progress.level < 3L {
    let needs : Array[String] = []
    if progress.posts_needed > 0L {
      needs.push(progress.posts_needed.to_string() + " more posts")
    }
    if progress.likes_needed > 0L {
      needs.push(progress.likes_needed.to_string() + " more likes received")
    }
    if progress.days_needed > 0L {
      needs.push(progress.days_needed.to_string() + " more days")
    }
    let mut suffix = ""
    if !needs.is_empty() {
      let mut text = ""
      let mut first = true
      for need in needs {
        if !first {
          text = text + ", "
        }
        text = text + need
        first = false
      }
      suffix = " (needs " + text + ")"
    }
    nodes.push(
      @view.p([
        @view.text(
          "Next: " + trust_level_name(progress.next_level) + suffix,
        ),
      ], attrs=[@view.attr_class("trust-next")]),
    )
  }
  nodes
}
