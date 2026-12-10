//! Request dictionaries backed by generated locale tables.

///
pub fn en_i18n() -> @view.I18n {
  @view.I18n::from_messages(@gen.en_messages(), locale="en")
}

///
pub fn zh_i18n() -> @view.I18n {
  @view.I18n::from_messages(@gen.zh_cn_messages(), locale="zh")
}
