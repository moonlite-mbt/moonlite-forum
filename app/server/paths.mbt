//! Path builders for redirects, feeds and JSON links. Views use the projected
//! variants in app/views/format.mbt.

///|
pub fn topic_path(topic : @gen.Topic) -> String {
  "/t/" + @views.slug_or(topic.slug, "topic") + "/" + topic.id.to_string()
}

///|
pub fn topic_last_path(topic : @gen.Topic) -> String {
  topic_path(topic) + "#post-" + topic.highest_post_number.to_string()
}
