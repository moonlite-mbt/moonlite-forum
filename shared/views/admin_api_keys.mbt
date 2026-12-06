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
        @view.span([@view.text("revoked")], attrs=[@view.attr_class("topic-flag")])
      } else {
        @view.form_with_csrf(
          safe_url("/admin/api-keys/" + entry.id.to_string() + "/revoke"),
          frame.csrf_token,
          [
            @view.button([@view.text("Revoke")], attrs=[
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
    @view.p([@view.text("No API keys yet.")])
  } else {
    @view.table([
      @view.thead([
        @view.tr([
          @view.th([@view.text("Prefix")]),
          @view.th([@view.text("Name")]),
          @view.th([@view.text("Owner")]),
          @view.th([@view.text("Scopes")]),
          @view.th([@view.text("Last used")]),
          @view.th([@view.text("Status")]),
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
          @view.strong([@view.text("Copy this key now:")]),
          @view.code([@view.text(key)]),
          @view.p([
            @view.text("Only the hash is stored; the key is shown once."),
          ]),
        ], attrs=[@view.attr_class("new-api-key")]),
      )
    None => ()
  }
  let content : Array[@view.VNode] = [
    @view.h1([@view.text("API keys")]),
    @view.p([
      @view.text(
        "Bearer keys for /api/v1. The scope limits what a key may do (read or write).",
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
        label=Some("Owner username"),
        errors~,
        required=true,
      ),
      @view.text_field("name", label=Some("Key name"), errors~, required=true),
      @view.text_field(
        "scopes",
        label=Some("Scopes (read or write)"),
        value="read",
        errors~,
      ),
      @view.button([
        @view.icon(name="check", size=16L),
        @view.text("Create key"),
      ], attrs=[
        @view.attr("type", "submit"),
        @view.attr_class("button button-primary"),
      ]),
    ], attrs=[@view.attr_class("stacked api-key-form")]),
  )
  content.push(table)
  admin_page(frame, "api_keys", "API keys", content)
}
