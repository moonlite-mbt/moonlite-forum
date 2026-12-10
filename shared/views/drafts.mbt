//! drafts views.

///|
pub fn drafts_page(frame : Frame, drafts : Array[DraftView]) -> @view.VNode {
  let rows : Array[@view.VNode] = []
  for draft in drafts {
    let label = if draft.title.trim().is_empty() {
      draft.draft_key
    } else {
      draft.title
    }
    rows.push(
      @view.tr([
        @view.td([
          @view.a(safe_url("/t/new"), [@view.text(label)], attrs=[
            @view.attr_class("draft-title"),
            @view.attr("data-draft-key", draft.draft_key),
          ]),
        ]),
        @view.td([@view.text(time_ago(frame.now(), draft.updated_at, i18n=Some(frame.i18n)))]),
        @view.td([
          @view.form_with_csrf(
            safe_url("/drafts/" + draft.draft_key),
            frame.csrf_token,
            [
              @view.button([@view.text(frame.t_key(@gen.I18nKey::PagesDraftsDelete))], attrs=[
                @view.attr("type", "submit"),
                @view.attr_class("button button-small"),
              ]),
            ],
            http_method="delete",
          ),
        ]),
      ]),
    )
  }
  let listing = if rows.is_empty() {
    @view.p([@view.text(frame.t_key(@gen.I18nKey::PagesDraftsEmpty))], attrs=[@view.attr_class("empty-state")])
  } else {
    @view.table([
      @view.thead([
        @view.tr([
          @view.th([@view.text(frame.t_key(@gen.I18nKey::PagesDraftsDraft))]),
          @view.th([@view.text(frame.t_key(@gen.I18nKey::PagesDraftsUpdated))]),
          @view.th([@view.text("")]),
        ]),
      ]),
      @view.tbody(rows),
    ], attrs=[@view.attr_class("table")])
  }
  let body : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text(frame.t_key(@gen.I18nKey::PagesDraftsTitle))]),
      @view.p([
        @view.text(frame.t_key(@gen.I18nKey::PagesDraftsIntro)),
      ], attrs=[@view.attr_class("page-description")]),
    ], attrs=[@view.attr_class("page-header")]),
    @view.div([listing], attrs=[@view.attr_class("panel")]),
  ]
  page(frame, frame.t_key(@gen.I18nKey::PagesDraftsTitle), body)
}
