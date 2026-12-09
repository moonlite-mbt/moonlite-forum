//! Staff API key management: create, inspect and revoke bearer keys.

///|
pub(all) struct ApiKeyEntry {
  id : Int64
  prefix : String
  name : String
  scopes : String
  created_at : Int64
  last_used_at : Int64
  revoked : Bool
  owner : AuthorView?
}

///|
fn api_key_row(frame : Frame, entry : ApiKeyEntry) -> @view.VNode {
  let owner = match entry.owner {
    Some(author) => "@" + author.username
    None => "deleted"
  }
  let last_used = if entry.last_used_at == 0L {
    "never"
  } else {
    time_ago(frame.now(), entry.last_used_at) + " ago"
  }
  @view.tr([
    @view.td([@view.code([@view.text(entry.prefix + "…")])]),
    @view.td([@view.text(entry.name)]),
    @view.td([@view.text(owner)]),
    @view.td([@view.text(entry.scopes)]),
    @view.td([@view.text(last_used)]),
    @view.td([
      if entry.revoked {
        @view.span([@view.text(frame.t("admin.api_keys.revoked"))], attrs=[@view.attr_class("topic-flag")])
      } else {
        @view.form_with_csrf(
          safe_url("/admin/api-keys/" + entry.id.to_string() + "/revoke"),
          frame.csrf_token,
          [
            @view.button([@view.text(frame.t("admin.api_keys.revoke"))], attrs=[
              @view.attr("type", "submit"),
              @view.attr_class("link-button"),
            ]),
          ],
          attrs=[@view.attr_class("inline-form")],
        )
      },
    ]),
  ])
}

///|
pub fn admin_api_keys_page(
  frame : Frame,
  keys : Array[ApiKeyEntry],
  new_key : String?,
  errors : Map[String, Array[String]],
) -> @view.VNode {
  let rows : Array[@view.VNode] = []
  for entry in keys {
    rows.push(api_key_row(frame, entry))
  }
  let table = if rows.is_empty() {
    @view.p([@view.text(frame.t("admin.api_keys.empty"))], attrs=[@view.attr_class("empty-state")])
  } else {
    @view.table([
      @view.thead([
        @view.tr([
          @view.th([@view.text(frame.t("admin.api_keys.col.prefix"))]),
          @view.th([@view.text(frame.t("admin.api_keys.col.name"))]),
          @view.th([@view.text(frame.t("admin.api_keys.col.owner"))]),
          @view.th([@view.text(frame.t("admin.api_keys.col.scopes"))]),
          @view.th([@view.text(frame.t("admin.api_keys.col.last_used"))]),
          @view.th([@view.text(frame.t("admin.api_keys.col.status"))]),
        ]),
      ]),
      @view.tbody(rows),
    ], attrs=[@view.attr_class("admin-table api-keys-table")])
  }
  let created : Array[@view.VNode] = []
  match new_key {
    Some(key) =>
      created.push(
        @view.div([
          @view.strong([@view.text(frame.t("admin.api_keys.copy_key"))]),
          @view.code([@view.text(key)]),
          @view.p([
            @view.text(frame.t("admin.api_keys.key_notice")),
          ]),
        ], attrs=[@view.attr_class("new-api-key")]),
      )
    None => ()
  }
  let content : Array[@view.VNode] = [
    @view.p([
      @view.text(
        frame.t("admin.api_keys.description"),
      ),
    ], attrs=[@view.attr_class("page-description")]),
  ]
  for node in created {
    content.push(node)
  }
  content.push(
    @view.form_with_csrf(safe_url("/admin/api-keys"), frame.csrf_token, [
      @view.text_field(
        "username",
        label=Some(frame.t("admin.api_keys.owner_username")),
        errors~,
        required=true,
      ),
      @view.text_field("name", label=Some(frame.t("admin.api_keys.key_name")), errors~, required=true),
      @view.text_field(
        "scopes",
        label=Some(frame.t("admin.api_keys.scopes_label")),
        value="read",
        errors~,
      ),
      @view.button([
        @view.icon(name="check", size=16L),
        @view.text(frame.t("admin.api_keys.create")),
      ], attrs=[
        @view.attr("type", "submit"),
        @view.attr_class("button button-primary"),
      ]),
    ], attrs=[@view.attr_class("stacked api-key-form")]),
  )
  content.push(table)
  admin_page(frame, "api_keys", frame.t("admin.api_keys.title"), content)
}
