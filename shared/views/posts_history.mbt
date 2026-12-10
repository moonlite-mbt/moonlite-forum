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
        @view.text(frame.t_key(@gen.I18nKey::TopicsBackTo) + topic.title),
      ]),
    ], attrs=[@view.attr_class("history-back")]),
    @view.h1([@view.text(frame.t_key(@gen.I18nKey::TopicsHistoryTitle))]),
    @view.p([
      @view.text(
        frame.t_key(@gen.I18nKey::TopicsHistoryPostPrefix) + post.post_number.to_string() +
        frame.t_key(@gen.I18nKey::TopicsHistoryCurrentVersion) + post.version.to_string(),
      ),
    ], attrs=[@view.attr_class("history-current")]),
  ]
  if revisions.is_empty() {
    body.push(@view.p([@view.text(frame.t_key(@gen.I18nKey::TopicsHistoryNoRevisions))]))
  }
  for entry in revisions {
    let who = match entry.author {
      Some(author) => author.username
      None => frame.t_key(@gen.I18nKey::TopicsHistoryDeleted)
    }
    body.push(
      @view.div([
        @view.div([
          @view.strong([@view.text(frame.t_key(@gen.I18nKey::TopicsHistoryVersionPrefix) + entry.version.to_string())]),
          @view.text(
            frame.t_key(@gen.I18nKey::TopicsHistoryByPrefix) + who + " · " +
            time_ago(frame.now(), entry.created_at, i18n=Some(frame.i18n)) + frame.t_key(@gen.I18nKey::TopicsHistoryAgoSuffix),
          ),
        ], attrs=[@view.attr_class("revision-meta")]),
        @view.pre([@view.text(entry.raw)], attrs=[
          @view.attr_class("revision-raw"),
        ]),
      ], attrs=[@view.attr_class("revision")]),
    )
  }
  page(frame, frame.t_key(@gen.I18nKey::TopicsHistoryTitle), body)
}
