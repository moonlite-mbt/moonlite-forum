//! Post edit history: every saved revision with its author and raw text.

///|
pub(all) struct RevisionEntry {
  version : Int64
  raw : String
  created_at : Int64
  author : AuthorView?
}

///|
pub fn history_page(
  frame : Frame,
  topic : TopicView,
  post : PostRowView,
  revisions : Array[RevisionEntry],
) -> @view.VNode {
  let body : Array[@view.VNode] = [
    @view.p([
      @view.a(safe_url(topic_path_view(topic)), [
        @view.text("Back to " + topic.title),
      ]),
    ], attrs=[@view.attr_class("history-back")]),
    @view.h1([@view.text("Edit history")]),
    @view.p([
      @view.text(
        "Post #" + post.post_number.to_string() + " · current version " +
        post.version.to_string(),
      ),
    ], attrs=[@view.attr_class("history-current")]),
  ]
  if revisions.is_empty() {
    body.push(@view.p([@view.text("No earlier revisions.")]))
  }
  for entry in revisions {
    let who = match entry.author {
      Some(author) => author.username
      None => "deleted"
    }
    body.push(
      @view.div([
        @view.div([
          @view.strong([@view.text("v" + entry.version.to_string())]),
          @view.text(
            " by @" + who + " · " + time_ago(frame.now(), entry.created_at) +
            " ago",
          ),
        ], attrs=[@view.attr_class("revision-meta")]),
        @view.pre([@view.text(entry.raw)], attrs=[
          @view.attr_class("revision-raw"),
        ]),
      ], attrs=[@view.attr_class("revision")]),
    )
  }
  page(frame, "Edit history", body)
}
