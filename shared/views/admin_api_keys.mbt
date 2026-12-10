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
fn api_key_row(frame : Frame, entry : ApiKeyEntry) -> Array[@view.VNode] {
  let owner = match entry.owner {
    Some(author) => "@" + author.username
    None => "deleted"
  }
  let last_used = if entry.last_used_at == 0L {
    "never"
  } else {
    time_ago(frame.now(), entry.last_used_at) + " ago"
  }
  [
    @view.code([@view.text(entry.prefix + "…")]),
    @view.text(entry.name),
    @view.text(owner),
    @view.text(entry.scopes),
    @view.text(last_used),
    if entry.revoked {
      ui_badge(frame.t_key(@gen.I18nKey::AdminApiKeysRevoked), attrs=[@view.attr_class("topic-flag")])
    } else {
      @view.form_with_csrf(
        safe_url("/admin/api-keys/" + entry.id.to_string() + "/revoke"),
        frame.csrf_token,
        [
          ui_button(frame.t_key(@gen.I18nKey::AdminApiKeysRevoke), attrs=[
            @view.attr("type", "submit"),
            @view.attr_class("link-button"),
          ]),
        ],
        attrs=[@view.attr_class("inline-form")],
      )
    },
  ]
}

///|
pub fn admin_api_keys_page(
  frame : Frame,
  keys : Array[ApiKeyEntry],
  new_key : String?,
  errors : Map[String, Array[String]],
) -> @view.VNode {
  let rows : Array[Array[@view.VNode]] = []
  for entry in keys {
    rows.push(api_key_row(frame, entry))
  }
  let headers = [
    frame.t_key(@gen.I18nKey::AdminApiKeysColPrefix),
    frame.t_key(@gen.I18nKey::AdminApiKeysColName),
    frame.t_key(@gen.I18nKey::AdminApiKeysColOwner),
    frame.t_key(@gen.I18nKey::AdminApiKeysColScopes),
    frame.t_key(@gen.I18nKey::AdminApiKeysColLastUsed),
    frame.t_key(@gen.I18nKey::AdminApiKeysColStatus),
  ]
  let table = if rows.is_empty() {
    @view.p([@view.text(frame.t_key(@gen.I18nKey::AdminApiKeysEmpty))], attrs=[@view.attr_class("empty-state")])
  } else {
    ui_table(headers, rows, attrs=[@view.attr_class("admin-table api-keys-table")])
  }
  let created : Array[@view.VNode] = []
  match new_key {
    Some(key) =>
      created.push(
        @view.div([
          @view.strong([@view.text(frame.t_key(@gen.I18nKey::AdminApiKeysCopyKey))]),
          @view.code([@view.text(key)]),
          @view.p([
            @view.text(frame.t_key(@gen.I18nKey::AdminApiKeysKeyNotice)),
          ]),
        ], attrs=[@view.attr_class("new-api-key")]),
      )
    None => ()
  }
  let content : Array[@view.VNode] = [
    @view.p([
      @view.text(
        frame.t_key(@gen.I18nKey::AdminApiKeysDescription),
      ),
    ], attrs=[@view.attr_class("page-description")]),
  ]
  for node in created {
    content.push(node)
  }
  content.push(
    @view.form_with_csrf(safe_url("/admin/api-keys"), frame.csrf_token, [
      ui_field(
        frame.t_key(@gen.I18nKey::AdminApiKeysOwnerUsername),
        [ui_input(name="username", attrs=[@view.attr("id", "username"), @view.attr_bool("required", true)], errors~)],
        name="username",
        errors~,
        attrs=[@view.attr_class("field field-username")],
      ),
      ui_field(
        frame.t_key(@gen.I18nKey::AdminApiKeysKeyName),
        [ui_input(name="name", attrs=[@view.attr("id", "name"), @view.attr_bool("required", true)], errors~)],
        name="name",
        errors~,
        attrs=[@view.attr_class("field field-name")],
      ),
      ui_field(
        frame.t_key(@gen.I18nKey::AdminApiKeysScopesLabel),
        [ui_input(name="scopes", value="read", attrs=[@view.attr("id", "scopes")], errors~)],
        name="scopes",
        errors~,
        attrs=[@view.attr_class("field field-scopes")],
      ),
      ui_icon_text_button(
        "check",
        frame.t_key(@gen.I18nKey::AdminApiKeysCreate),
        attrs=[
          @view.attr("type", "submit"),
          @view.attr_class("button button-primary"),
        ],
      ),
    ], attrs=[@view.attr_class("stacked api-key-form")]),
  )
  content.push(table)
  admin_page(frame, "api_keys", frame.t_key(@gen.I18nKey::AdminApiKeysTitle), content)
}
