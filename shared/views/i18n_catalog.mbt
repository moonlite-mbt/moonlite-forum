//! Request scoped dictionaries assembled from every domain catalog.

///
fn merge_messages(target : Map[String, String], source : Map[String, String]) -> Unit {
  for key, value in source {
    target[key] = value
  }
}

///
/// Full English catalog. Also used by view snapshot tests, so a view rendered
/// without a server never falls back to raw translation keys.
pub fn en_i18n() -> @view.I18n {
  let all = layout_en_messages()
  merge_messages(all, topics_en_messages())
  merge_messages(all, users_en_messages())
  merge_messages(all, admin_en_messages())
  merge_messages(all, pages_en_messages())
  merge_messages(all, server_en_messages())
  @view.I18n::from_messages(all, locale="en")
}

///
/// Full Simplified Chinese catalog.
pub fn zh_i18n() -> @view.I18n {
  let all = layout_zh_messages()
  merge_messages(all, topics_zh_messages())
  merge_messages(all, users_zh_messages())
  merge_messages(all, admin_zh_messages())
  merge_messages(all, pages_zh_messages())
  merge_messages(all, server_zh_messages())
  @view.I18n::from_messages(all, locale="zh")
}
