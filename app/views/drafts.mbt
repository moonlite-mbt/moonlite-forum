//! drafts views.

///|
pub fn drafts_page(frame : Frame, drafts : Array[@model.Draft]) -> @view.VNode {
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
        @view.td([@view.text(time_ago(frame.now(), draft.updated_at))]),
        @view.td([
          @view.form_with_csrf(
            safe_url("/drafts/" + draft.draft_key),
            frame.csrf_token,
            [
              @view.button([@view.text("Delete")], attrs=[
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
  let body : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text("Drafts")]),
      @view.p([
        @view.text("Composer drafts are saved automatically and listed here."),
      ], attrs=[@view.attr_class("page-description")]),
    ], attrs=[@view.attr_class("page-header")]),
    @view.div([
      @view.table([
        @view.thead([
          @view.tr([
            @view.th([@view.text("Draft")]),
            @view.th([@view.text("Updated")]),
            @view.th([@view.text("")]),
          ]),
        ]),
        @view.tbody(rows),
      ], attrs=[@view.attr_class("table")]),
    ], attrs=[@view.attr_class("panel")]),
  ]
  page(frame, "Drafts", body)
}
