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
fn invite_row(frame : Frame, entry : InviteEntry) -> Array[@view.VNode] {
  let creator = match entry.creator {
    Some(author) => author.username
    None => "deleted"
  }
  [
    @view.code([@view.text(entry.code)]),
    @view.text(if entry.email.is_empty() { "any" } else { entry.email }),
    @view.text(entry.uses_left.to_string()),
    @view.text("@" + creator),
    @view.text(time_ago(frame.now(), entry.created_at)),
  ]
}

///|
pub fn admin_invites_page(
  frame : Frame,
  invites : Array[InviteEntry],
  errors : Map[String, Array[String]],
) -> @view.VNode {
  let rows : Array[Array[@view.VNode]] = []
  for entry in invites {
    rows.push(invite_row(frame, entry))
  }
  let headers = [
    frame.t_key(@gen.I18nKey::AdminInvitesColCode),
    frame.t_key(@gen.I18nKey::AdminInvitesColEmail),
    frame.t_key(@gen.I18nKey::AdminInvitesUsesLeft),
    frame.t_key(@gen.I18nKey::AdminInvitesColCreatedBy),
    frame.t_key(@gen.I18nKey::AdminInvitesColCreated),
  ]
  let table = if rows.is_empty() {
    @view.p([@view.text(frame.t_key(@gen.I18nKey::AdminInvitesEmpty))], attrs=[@view.attr_class("empty-state")])
  } else {
    ui_table(headers, rows, attrs=[@view.attr_class("admin-table invites-table")])
  }
  let content : Array[@view.VNode] = [
    @view.p([
      @view.text(frame.t_key(@gen.I18nKey::AdminInvitesDescription)),
    ], attrs=[@view.attr_class("page-description")]),
    @view.form_with_csrf(safe_url("/admin/invites"), frame.csrf_token, [
      ui_field(
        frame.t_key(@gen.I18nKey::AdminInvitesEmailLabel),
        [ui_input(name="email", input_type="email", attrs=[@view.attr("id", "email")], errors~)],
        name="email",
        errors~,
        attrs=[@view.attr_class("field field-email")],
      ),
      ui_field(
        "Uses left",
        [ui_input(name="uses", value="1", input_type="number", attrs=[@view.attr("id", "uses"), @view.attr("min", "1")], errors~)],
        name="uses",
        errors~,
        attrs=[@view.attr_class("field field-uses")],
      ),
      ui_icon_text_button(
        "sparkles",
        frame.t_key(@gen.I18nKey::AdminInvitesCreate),
        attrs=[
          @view.attr("type", "submit"),
          @view.attr_class("button button-primary inline-flex"),
        ],
      ),
    ], attrs=[@view.attr_class("stacked invite-form")]),
    table,
  ]
  admin_page(frame, "invites", frame.t_key(@gen.I18nKey::AdminInvitesTitle), content)
}
