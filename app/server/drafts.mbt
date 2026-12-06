//! Composer drafts: the composer autosaves through `POST /drafts` and the
//! new topic page restores the stored draft.

///|
pub async fn draft_for(
  state : AppState,
  user_id : Int64,
  key : String,
) -> @model.Draft? raise @record.DbError {
  let rows = state.repo().all(
    @model.draft_model(),
    conditions=[
      @record.where_eq("user_id", @record.Int64(user_id)),
      @record.where_eq("draft_key", @record.Text(key)),
    ],
    limit=Some(1),
  )
  match rows {
    [draft, ..] => Some(draft)
    [] => None
  }
}

///|
/// Upserts a draft; an empty body deletes it. The response is JSON so the
/// composer can show a "Saved" hint without leaving the page.
pub fn save_draft_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let pairs = ctx.form_pairs()
    let key = form_text(pairs, "draft_key").trim().to_owned()
    if key.is_empty() || key.length() > 80 {
      raise @controller.InvalidParam(field="draft_key", message="is required")
    }
    let title = form_text(pairs, "title")
    let raw = form_text(pairs, "raw")
    let repo = state.repo()
    if raw.trim().is_empty() && title.trim().is_empty() {
      ignore(
        repo.execute(
          "DELETE FROM drafts WHERE user_id = ? AND draft_key = ?",
          [@record.Int64(user.id), @record.Text(key)],
        ),
      )
      return ctx.json_response(
        @http.Status::ok(),
        Json::object(Map([("saved", Json::boolean(false))])),
      )
    }
    ignore(
      repo.execute(
        "INSERT INTO drafts (user_id, draft_key, title, raw, updated_at) VALUES (?, ?, ?, ?, ?) ON CONFLICT (user_id, draft_key) DO UPDATE SET title = excluded.title, raw = excluded.raw, updated_at = excluded.updated_at",
        [
          @record.Int64(user.id),
          @record.Text(key),
          @record.Text(title),
          @record.Text(raw),
          @record.TimestampUtc(state.now_micros()),
        ],
      ),
    )
    ctx.json_response(
      @http.Status::ok(),
      Json::object(Map([("saved", Json::boolean(true))])),
    )
  }
}

///|
pub fn drafts_page(frame : @views.Frame, drafts : Array[@model.Draft]) -> @view.VNode {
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
          @view.a(@views.safe_url("/t/new"), [@view.text(label)], attrs=[
            @view.attr_class("draft-title"),
            @view.attr("data-draft-key", draft.draft_key),
          ]),
        ]),
        @view.td([@view.text(@views.time_ago(frame.now(), draft.updated_at))]),
        @view.td([
          @view.form_with_csrf(
            @views.safe_url("/drafts/" + draft.draft_key),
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
  @views.page(frame, "Drafts", body)
}

///|
pub fn drafts_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let drafts = state.repo().all(
      @model.draft_model(),
      conditions=[@record.where_eq("user_id", @record.Int64(user.id))],
      order=Some("updated_at"),
      direction=@record.Desc,
    )
    let frame = frame_for(state, ctx, Some(user))
    ctx.html_ok(drafts_page(frame, drafts))
  }
}

///|
pub fn delete_draft_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let key = ctx.param_required("key")
    ignore(
      state.repo().execute(
        "DELETE FROM drafts WHERE user_id = ? AND draft_key = ?",
        [@record.Int64(user.id), @record.Text(key)],
      ),
    )
    ctx.flash().notice("Draft deleted.")
    ctx.redirect_to("/drafts")
  }
}
