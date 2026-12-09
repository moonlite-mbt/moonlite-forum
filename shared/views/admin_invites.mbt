//! Staff invite management: create codes and inspect usage.

///|
pub(all) struct InviteEntry {
  code : String
  email : String
  uses_left : Int64
  created_at : Int64
  creator : AuthorView?
}

///|
fn invite_row(frame : Frame, entry : InviteEntry) -> @view.VNode {
  let creator = match entry.creator {
    Some(author) => author.username
    None => "deleted"
  }
  @view.tr([
    @view.td([@view.code([@view.text(entry.code)])]),
    @view.td([@view.text(if entry.email.is_empty() { "any" } else { entry.email })]),
    @view.td([@view.text(entry.uses_left.to_string())]),
    @view.td([@view.text("@" + creator)]),
    @view.td([@view.text(time_ago(frame.now(), entry.created_at))]),
  ])
}

///|
pub fn admin_invites_page(
  frame : Frame,
  invites : Array[InviteEntry],
  errors : Map[String, Array[String]],
) -> @view.VNode {
  let rows : Array[@view.VNode] = []
  for entry in invites {
    rows.push(invite_row(frame, entry))
  }
  let table = if rows.is_empty() {
    @view.p([@view.text(frame.t("admin.invites.empty"))], attrs=[@view.attr_class("empty-state")])
  } else {
    @view.table([
      @view.thead([
        @view.tr([
          @view.th([@view.text(frame.t("admin.invites.col.code"))]),
          @view.th([@view.text(frame.t("admin.invites.col.email"))]),
          @view.th([@view.text(frame.t("admin.invites.uses_left"))]),
          @view.th([@view.text(frame.t("admin.invites.col.created_by"))]),
          @view.th([@view.text(frame.t("admin.invites.col.created"))]),
        ]),
      ]),
      @view.tbody(rows),
    ], attrs=[@view.attr_class("admin-table invites-table")])
  }
  let content : Array[@view.VNode] = [
    @view.p([
      @view.text(frame.t("admin.invites.description")),
    ], attrs=[@view.attr_class("page-description")]),
    @view.form_with_csrf(safe_url("/admin/invites"), frame.csrf_token, [
      @view.text_field(
        "email",
        label=Some(frame.t("admin.invites.email_label")),
        errors~,
        attrs=[@view.attr("type", "email")],
      ),
      @view.text_field(
        "uses",
        label=Some("Uses left"),
        value="1",
        errors~,
        attrs=[@view.attr("type", "number"), @view.attr("min", "1")],
      ),
      @view.button([
        @view.icon(name="sparkles", size=16L),
        @view.text(frame.t("admin.invites.create")),
      ], attrs=[
        @view.attr("type", "submit"),
        @view.attr_class("button button-primary inline-flex"),
      ]),
    ], attrs=[@view.attr_class("stacked invite-form")]),
    table,
  ]
  admin_page(frame, "invites", frame.t("admin.invites.title"), content)
}
