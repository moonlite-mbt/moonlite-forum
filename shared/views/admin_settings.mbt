//! Admin site settings center (`/admin/settings`).

///|
pub fn admin_settings_page(
  frame : Frame,
  values : SiteSettingsValues,
  errors : Map[String, Array[String]],
) -> @view.VNode {
  let locale_options : Array[(String, String)] = [
    ("en", "English"),
    ("zh", "简体中文"),
  ]
  let trust_options : Array[(String, String)] = [
    ("0", trust_level_name(0L, i18n=Some(frame.i18n)) + " (0)"),
    ("1", trust_level_name(1L, i18n=Some(frame.i18n)) + " (1)"),
    ("2", trust_level_name(2L, i18n=Some(frame.i18n)) + " (2)"),
    ("3", trust_level_name(3L, i18n=Some(frame.i18n)) + " (3)"),
    ("4", trust_level_name(4L, i18n=Some(frame.i18n)) + " (4)"),
  ]
  let form = @view.form_with_csrf(
    safe_url("/admin/settings"),
    frame.csrf_token,
    [
      ui_field(
        frame.t_key(@gen.I18nKey::AdminSettingsSiteName),
        [
          ui_input(
            name="site_name",
            value=values.site_name,
            errors~,
            attrs=[@view.attr("id", "site_name"), @view.attr("required", "")],
          ),
        ],
        name="site_name",
        errors~,
        attrs=[@view.attr_class("field field-site-name")],
      ),
      ui_field(
        frame.t_key(@gen.I18nKey::AdminSettingsSiteDescription),
        [
          ui_textarea(
            name="site_description",
            value=values.site_description,
            errors~,
            attrs=[@view.attr("id", "site_description"), @view.attr("rows", "3")],
          ),
        ],
        name="site_description",
        errors~,
        attrs=[@view.attr_class("field field-site-description")],
      ),
      select_field(
        "default_locale",
        locale_options,
        label=Some(frame.t_key(@gen.I18nKey::AdminSettingsDefaultLocale)),
        selected=Some(values.default_locale),
        errors~,
      ),
      @view.checkbox_field(
        "login_required",
        frame.t_key(@gen.I18nKey::AdminSettingsLoginRequired),
        checked=values.login_required,
        errors~,
      ),
      @view.checkbox_field(
        "invite_only",
        frame.t_key(@gen.I18nKey::AdminSettingsInviteOnly),
        checked=values.invite_only,
        errors~,
      ),
      select_field(
        "min_trust_to_create_topic",
        trust_options,
        label=Some(frame.t_key(@gen.I18nKey::AdminSettingsMinTrustTopic)),
        selected=Some(values.min_trust_to_create_topic),
        errors~,
      ),
      select_field(
        "min_trust_to_edit_wiki",
        trust_options,
        label=Some(frame.t_key(@gen.I18nKey::AdminSettingsMinTrustWiki)),
        selected=Some(values.min_trust_to_edit_wiki),
        errors~,
      ),
      ui_field(
        frame.t_key(@gen.I18nKey::AdminSettingsMaxUploadKb),
        [
          ui_input(
            name="max_upload_kb",
            value=values.max_upload_kb,
            input_type="number",
            errors~,
            attrs=[
              @view.attr("id", "max_upload_kb"),
              @view.attr("min", "64"),
              @view.attr("max", "10240"),
            ],
          ),
        ],
        name="max_upload_kb",
        errors~,
        attrs=[@view.attr_class("field field-max-upload-kb")],
      ),
      ui_button(frame.t_key(@gen.I18nKey::AdminSettingsSave), attrs=[
        @view.attr("type", "submit"),
        @view.attr_class("button button-primary"),
      ]),
    ],
    attrs=[@view.attr_class("stacked")],
  )
  admin_page(frame, "settings", frame.t_key(@gen.I18nKey::AdminSettingsTitle), [
    @view.p([@view.text(frame.t_key(@gen.I18nKey::AdminSettingsDescription))], attrs=[
      @view.attr_class("page-description"),
    ]),
    ui_card([ui_card_content([form])], attrs=[@view.attr_class("admin-settings-card")]),
  ])
}
