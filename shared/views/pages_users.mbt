//! Authentication forms and profile pages.

///|
pub(all) struct SignupValues {
  username : String
  email : String
  name : String
  invite : String
}

///|
pub fn login_page(
  frame : Frame,
  identity : String,
  next : String,
  failed : Bool,
) -> @view.VNode {
  let form : Array[@view.VNode] = [
    @view.input(attrs=[
      @view.attr("type", "hidden"),
      @view.attr("name", "next"),
      @view.attr("value", next),
    ]),
    ui_field(
      frame.t_key(@gen.I18nKey::UsersLoginIdentity),
      [ui_input(name="identity", value=identity, attrs=[@view.attr("required", "")])],
      name="identity",
    ),
    ui_field(
      frame.t_key(@gen.I18nKey::UsersLoginPassword),
      [ui_input(name="password", input_type="password", attrs=[@view.attr("required", "")])],
      name="password",
    ),
    ui_button(frame.t_key(@gen.I18nKey::AuthLoginButton), attrs=[@view.attr("type", "submit")]),
  ]
  let content : Array[@view.VNode] = []
  if failed {
    content.push(
      ui_alert(
        [@view.text(frame.t_key(@gen.I18nKey::UsersLoginFailedMessage))],
        title=Some(frame.t_key(@gen.I18nKey::UsersLoginFailedTitle)),
        variant="danger",
      ),
    )
  }
  content.push(@view.form_with_csrf(safe_url("/login"), frame.csrf_token, form))
  let card = ui_card([
    ui_card_header(
      frame.t_key(@gen.I18nKey::AuthLoginTitle),
      description=Some(frame.t_key(@gen.I18nKey::UsersLoginDescription)),
    ),
    ui_card_content(content),
    ui_card_footer([
      @view.span([@view.text(frame.t_key(@gen.I18nKey::UsersLoginNoAccount))]),
      ui_link_button(frame.t_key(@gen.I18nKey::NavSignup), "/signup", variant="link"),
      @view.span([@view.text(" · ")]),
      ui_link_button(frame.t_key(@gen.I18nKey::UsersLoginForgotPassword), "/forgot-password", variant="link"),
    ]),
  ])
  page(frame, frame.t_key(@gen.I18nKey::AuthLoginTitle), [card])
}

///|
pub fn signup_page(
  frame : Frame,
  values : SignupValues,
  errors : Map[String, Array[String]],
  invite_only~ : Bool = false,
) -> @view.VNode {
  let content : Array[@view.VNode] = [
    @view.h1([@view.text(frame.t_key(@gen.I18nKey::AuthSignupTitle))]),
    @view.p([
      @view.text(frame.t_key(@gen.I18nKey::UsersSignupDescription)),
    ], attrs=[@view.attr_class("page-description")]),
  ]
  if invite_only {
    content.push(
      ui_alert(
        [@view.text(frame.t_key(@gen.I18nKey::UsersSignupInviteRequiredBanner))],
        variant="info",
      ),
    )
  }
  content.push(
    @view.form_with_csrf(safe_url("/users"), frame.csrf_token, [
      ui_field(
        frame.t_key(@gen.I18nKey::UsersSignupUsername),
        [ui_input(
          name="username",
          value=values.username,
          errors~,
          attrs=[@view.attr("required", "")],
        )],
        name="username",
        errors~,
        attrs=[@view.attr_class("field field-username")],
      ),
      ui_field(
        frame.t_key(@gen.I18nKey::UsersSignupFullNameOptional),
        [ui_input(name="name", value=values.name, errors~)],
        name="name",
        errors~,
        attrs=[@view.attr_class("field field-name")],
      ),
      ui_field(
        frame.t_key(@gen.I18nKey::UsersSignupEmail),
        [ui_input(
          name="email",
          value=values.email,
          input_type="email",
          errors~,
          attrs=[@view.attr("required", "")],
        )],
        name="email",
        errors~,
        attrs=[@view.attr_class("field field-email")],
      ),
      ui_field(
        frame.t_key(@gen.I18nKey::UsersSignupPasswordHint),
        [ui_input(name="password", input_type="password", errors~)],
        name="password",
        errors~,
        attrs=[@view.attr_class("field field-password")],
      ),
      ui_field(
        frame.t_key(@gen.I18nKey::UsersSignupInviteCode),
        [ui_input(name="invite", value=values.invite, errors~)],
        name="invite",
        errors~,
        attrs=[@view.attr_class("field field-invite")],
      ),
      ui_button(frame.t_key(@gen.I18nKey::AuthSignupButton), attrs=[
        @view.attr("type", "submit"),
        @view.attr_class("button button-primary"),
      ]),
    ], attrs=[@view.attr_class("stacked auth-form")]),
  )
  page(frame, frame.t_key(@gen.I18nKey::AuthSignupTitle), content)
}

///|
pub(all) struct ProfileActivity {
  topics : Array[TopicView]
  posts : Array[PostRowView]
  topic_titles : Map[Int64, String]
  topics_by_id : Map[Int64, TopicView]
}

///|
fn stat(label : String, value : Int64) -> @view.VNode {
  @view.div([
    @view.div([@view.text(value.to_string())], attrs=[
      @view.attr_class("stat-value"),
    ]),
    @view.div([@view.text(label)], attrs=[@view.attr_class("stat-label")]),
  ], attrs=[@view.attr_class("stat")])
}

///|
fn profile_actions(
  frame : Frame,
  user : AuthorView,
  muted : Bool,
) -> Array[@view.VNode] {
  match frame.viewer {
    None => []
    Some(viewer) =>
      if viewer.id == user.id {
        [
          ui_link_button(
            frame.t_key(@gen.I18nKey::UsersProfilePreferences),
            "/preferences",
            attrs=[@view.attr_class("button")],
          ),
        ]
      } else {
        let path = "/u/" + user.username + "/mute"
        [
          @view.form_with_csrf(safe_url(path), frame.csrf_token, [
            ui_icon_text_button(
              "bell",
              if muted { frame.t_key(@gen.I18nKey::UsersProfileUnmute) } else { frame.t_key(@gen.I18nKey::UsersProfileMute) },
              attrs=[
                @view.attr("type", "submit"),
                @view.attr_class("button muted-button"),
              ],
            ),
          ], http_method=if muted { "delete" } else { "post" }, attrs=[
            @view.attr_class("inline-form"),
          ]),
          @view.form_with_csrf(
            safe_url("/u/" + user.username + "/flag"),
            frame.csrf_token,
            [
              select_field(
                "reason",
                [("spam", frame.t_key(@gen.I18nKey::UsersProfileFlagSpam)), ("inappropriate", frame.t_key(@gen.I18nKey::UsersProfileFlagInappropriate))],
                label=Some(frame.t_key(@gen.I18nKey::UsersProfileFlagMember)),
              ),
              ui_button(frame.t_key(@gen.I18nKey::UsersProfileFlag), attrs=[
                @view.attr("type", "submit"),
                @view.attr_class("action-button"),
              ]),
            ],
            attrs=[@view.attr_class("inline-form profile-flag-form")],
          ),
        ]
      }
  }
}

///|
fn profile_tabs(frame : Frame, username : String, active : String) -> @view.VNode {
  ui_tabs(
    [
      (frame.t_key(@gen.I18nKey::UsersProfileTabActivity), "/u/" + username, active == "activity"),
      (frame.t_key(@gen.I18nKey::UsersProfileTabSummary), "/u/" + username + "/summary", active == "summary"),
    ],
    class="tabs profile-tabs",
    tab_class="tab",
    active_class="tab-active",
  )
}

///|
fn profile_hero_block(
  frame : Frame,
  user : AuthorView,
  progress : TrustProgress,
  muted : Bool,
) -> @view.VNode {
  let handle_nodes : Array[@view.VNode] = [
    @view.text("@" + user.username),
  ]
  if !user.title.is_empty() {
    handle_nodes.push(
      ui_badge(user.title, attrs=[@view.attr_class("user-title-badge")]),
    )
  }
  if user.admin {
    handle_nodes.push(
      ui_badge(frame.t_key(@gen.I18nKey::UsersProfileAdmin), attrs=[@view.attr_class("topic-flag")]),
    )
  } else if user.moderator {
    handle_nodes.push(
      ui_badge(frame.t_key(@gen.I18nKey::UsersProfileModerator), attrs=[@view.attr_class("topic-flag")]),
    )
  }
  handle_nodes.push(@view.span([@view.text(frame.t_key(@gen.I18nKey::UsersProfileJoined) + time_ago_long(frame.now(), user.created_at))]))
  handle_nodes.push(@view.span([@view.text(frame.t_key(@gen.I18nKey::UsersProfileSeen) + time_ago_long(frame.now(), user.last_seen_at))]))
  handle_nodes.push(
    @view.a(safe_url("/u?order=likes&period=all"), [
      ui_badge(trust_level_badge(progress.level), attrs=[
        @view.attr_class("trust-pill"),
        @view.attr("title", trust_level_name(progress.level, i18n=Some(frame.i18n))),
      ]),
    ]),
  )
  let header : Array[@view.VNode] = [
    avatar(user, size="lg"),
    @view.div([
      @view.h1([@view.text(user.name)]),
      @view.div(handle_nodes, attrs=[@view.attr_class("profile-handle")]),
    ], attrs=[@view.attr_class("profile-main")]),
  ]
  for node in profile_actions(frame, user, muted) {
    header.push(node)
  }
  @view.div([
    @view.div(header, attrs=[@view.attr_class("profile-hero-inner")]),
  ], attrs=[@view.attr_class("profile-hero")])
}

///|
pub fn profile_page(
  frame : Frame,
  user : AuthorView,
  activity : ProfileActivity,
  groups : Array[GroupView],
  badges : Array[BadgeView],
  progress : TrustProgress,
  muted~ : Bool = false,
) -> @view.VNode {
  let about : Array[@view.VNode] = []
  if !user.bio.is_empty() {
    about.push(@view.div([@view.raw(@markdown.to_html(user.bio))], attrs=[
      @view.attr_class("profile-bio"),
    ]))
  }
  if !user.location.is_empty() {
    about.push(@view.p([@view.text(frame.t_key(@gen.I18nKey::UsersProfileLocation) + user.location)], attrs=[
      @view.attr_class("meta"),
    ]))
  }
  if !user.website.is_empty() {
    about.push(
      @view.p([
        @view.a(safe_url(user.website), [@view.text(user.website)], attrs=[
          @view.attr("rel", "nofollow noopener"),
        ]),
      ], attrs=[@view.attr_class("meta")]),
    )
  }
  let stats : Array[@view.VNode] = [
    stat(frame.t_key(@gen.I18nKey::UsersProfileStatTopics), user.topic_count),
    stat(frame.t_key(@gen.I18nKey::UsersProfileStatPosts), user.post_count),
    stat(frame.t_key(@gen.I18nKey::UsersProfileStatLikesGiven), user.likes_given),
    stat(frame.t_key(@gen.I18nKey::UsersProfileStatLikesReceived), user.likes_received),
    stat(frame.t_key(@gen.I18nKey::UsersProfileStatSolutions), user.solutions_count),
  ]
  let topics : Array[@view.VNode] = [
    @view.h2([@view.text(frame.t_key(@gen.I18nKey::UsersProfileRecentTopics))]),
  ]
  if activity.topics.is_empty() {
    topics.push(@view.p([@view.text(frame.t_key(@gen.I18nKey::UsersProfileNoTopics))], attrs=[
      @view.attr_class("empty-state"),
    ]))
  }
  for topic in activity.topics {
    topics.push(
      @view.div([
        @view.a(safe_url(topic_path_view(topic)), [@view.text(topic.title)]),
        @view.span([@view.text(" · " + time_ago(frame.now(), topic.created_at))], attrs=[
          @view.attr_class("topic-age"),
        ]),
      ], attrs=[@view.attr_class("activity-row")]),
    )
  }
  let posts : Array[@view.VNode] = [
    @view.h2([@view.text(frame.t_key(@gen.I18nKey::UsersProfileRecentReplies))]),
  ]
  if activity.posts.is_empty() {
    posts.push(@view.p([@view.text(frame.t_key(@gen.I18nKey::UsersProfileNoReplies))], attrs=[
      @view.attr_class("empty-state"),
    ]))
  }
  for post in activity.posts {
    let title = activity.topic_titles.get(post.topic_id).unwrap_or(frame.t_key(@gen.I18nKey::UsersProfileDeletedTopic))
    let href = match activity.topics_by_id.get(post.topic_id) {
      Some(topic) =>
        topic_path_view(topic) + "#" + post_anchor(post.post_number)
      None => "/latest"
    }
    posts.push(
      @view.div([
        @view.a(safe_url(href), [@view.text(title)]),
        @view.span([@view.text(" · " + time_ago(frame.now(), post.created_at))], attrs=[
          @view.attr_class("topic-age"),
        ]),
      ], attrs=[@view.attr_class("activity-row")]),
    )
  }
  let member_bits : Array[@view.VNode] = []
  for group in groups {
    member_bits.push(
      ui_link_button(group.name, "/g/" + group.slug, attrs=[
        @view.attr_class("group-chip"),
      ]),
    )
  }
  let badge_bits : Array[@view.VNode] = []
  for badge in badges {
    badge_bits.push(badge_chip(badge))
  }
  let content : Array[@view.VNode] = [
    profile_hero_block(frame, user, progress, muted),
    profile_tabs(frame, user.username, "activity"),
    @view.div(stats, attrs=[@view.attr_class("stats profile-stats")]),
    @view.div([
      @view.h3([@view.text(frame.t_key(@gen.I18nKey::UsersProfileTrust))]),
      @view.div(trust_progress_nodes(progress, i18n=Some(frame.i18n)), attrs=[
        @view.attr_class("trust-panel"),
      ]),
    ], attrs=[@view.attr_class("profile-section")]),
  ]
  if !member_bits.is_empty() {
    content.push(
      @view.div([
        @view.h3([@view.text(frame.t_key(@gen.I18nKey::UsersProfileGroups))]),
        @view.div(member_bits, attrs=[@view.attr_class("directory-groups")]),
      ], attrs=[@view.attr_class("profile-section")]),
    )
  }
  if !badge_bits.is_empty() {
    content.push(
      @view.div([
        @view.h3([@view.text(frame.t_key(@gen.I18nKey::UsersProfileBadges))]),
        @view.div(badge_bits, attrs=[@view.attr_class("badge-faces")]),
      ], attrs=[@view.attr_class("profile-section")]),
    )
  }
  for node in about {
    content.push(node)
  }
  for node in topics {
    content.push(node)
  }
  for node in posts {
    content.push(node)
  }
  page(frame, user.username, content)
}

///|
pub fn profile_summary_page(
  frame : Frame,
  user : AuthorView,
  summary : UserSummaryData,
  progress : TrustProgress,
  muted~ : Bool = false,
) -> @view.VNode {
  let stats : Array[@view.VNode] = [
    stat(frame.t_key(@gen.I18nKey::UsersProfileStatTopics), user.topic_count),
    stat(frame.t_key(@gen.I18nKey::UsersProfileStatPosts), user.post_count),
    stat(frame.t_key(@gen.I18nKey::UsersProfileStatLikesGiven), user.likes_given),
    stat(frame.t_key(@gen.I18nKey::UsersProfileStatLikesReceived), user.likes_received),
    stat(frame.t_key(@gen.I18nKey::UsersProfileStatSolutions), user.solutions_count),
  ]
  let empty_msg = @view.p([@view.text(frame.t_key(@gen.I18nKey::UsersSummaryNone))], attrs=[
    @view.attr_class("empty-state"),
  ])
  let reply_rows : Array[@view.VNode] = []
  for item in summary.top_replies {
    reply_rows.push(
      @view.div([
        @view.a(safe_url(item.href), [@view.text(item.topic_title)]),
        @view.span([@view.text(" · " + item.like_count.to_string() + " ❤️ · " + time_ago(frame.now(), item.created_at))], attrs=[
          @view.attr_class("topic-age"),
        ]),
        @view.p([@view.text(item.excerpt)], attrs=[@view.attr_class("summary-excerpt")]),
      ], attrs=[@view.attr_class("activity-row")]),
    )
  }
  let topic_rows : Array[@view.VNode] = []
  for item in summary.top_topics {
    topic_rows.push(
      @view.div([
        @view.a(safe_url(topic_path_view(item.topic)), [@view.text(item.topic.title)]),
        @view.span([@view.text(" · " + item.like_count.to_string() + " ❤️ · " + item.views.to_string() + " " + frame.t_key(@gen.I18nKey::LayoutTopicViewsSuffix))], attrs=[
          @view.attr_class("topic-age"),
        ]),
      ], attrs=[@view.attr_class("activity-row")]),
    )
  }
  let user_rows : Array[@view.VNode] = []
  for item in summary.interacted_users {
    user_rows.push(
      @view.div([
        @view.a(safe_url(author_path(item.user)), [
          avatar(item.user, size="sm"),
          @view.text(" @" + item.user.username),
        ], attrs=[@view.attr_class("summary-user-link")]),
        @view.span([@view.text(item.count.to_string() + frame.t_key(@gen.I18nKey::UsersSummaryInteractions))], attrs=[
          @view.attr_class("topic-age"),
        ]),
      ], attrs=[@view.attr_class("activity-row summary-user-row")]),
    )
  }
  let cat_rows : Array[@view.VNode] = []
  for item in summary.top_categories {
    cat_rows.push(
      @view.div([
        @view.a(safe_url(category_path(item.category)), [category_pill(item.category)]),
        @view.span([@view.text(item.post_count.to_string() + frame.t_key(@gen.I18nKey::UsersSummaryPostsCount))], attrs=[
          @view.attr_class("topic-age"),
        ]),
      ], attrs=[@view.attr_class("activity-row summary-cat-row")]),
    )
  }
  let card = fn(title : String, rows : Array[@view.VNode]) {
    ui_card([
      ui_card_header(title),
      ui_card_content(if rows.is_empty() { [empty_msg] } else { rows }),
    ], attrs=[@view.attr_class("summary-card")])
  }
  let content : Array[@view.VNode] = [
    profile_hero_block(frame, user, progress, muted),
    profile_tabs(frame, user.username, "summary"),
    @view.div(stats, attrs=[@view.attr_class("stats profile-stats")]),
    @view.div([
      card(frame.t_key(@gen.I18nKey::UsersSummaryTopReplies), reply_rows),
      card(frame.t_key(@gen.I18nKey::UsersSummaryTopTopics), topic_rows),
      card(frame.t_key(@gen.I18nKey::UsersSummaryMostRepliedTo), user_rows),
      card(frame.t_key(@gen.I18nKey::UsersSummaryTopCategories), cat_rows),
    ], attrs=[@view.attr_class("summary-grid")]),
  ]
  page(frame, user.username + " · " + frame.t_key(@gen.I18nKey::UsersSummaryTitle), content)
}

///|
pub(all) struct PreferenceValues {
  name : String
  bio : String
  location : String
  website : String
  title : String
}

///|
pub fn preferences_page(
  frame : Frame,
  values : PreferenceValues,
  errors : Map[String, Array[String]],
  avatar_upload_id~ : Int64 = 0L,
  title_options~ : Array[(String, String)] = [],
) -> @view.VNode {
  let viewer_label = match frame.viewer {
    Some(v) => v.label
    None => ""
  }
  let avatar_preview = if avatar_upload_id > 0L {
    @view.VNode::element("img", [], attrs=[
      @view.attr_class("avatar avatar-lg avatar-img"),
      @view.attr("src", "/uploads/" + avatar_upload_id.to_string()),
      @view.attr("alt", values.name),
    ])
  } else {
    ui_avatar(avatar_letter_of(values.name, viewer_label), size="lg", attrs=[
      @view.attr_class("avatar avatar-lg"),
    ])
  }
  let avatar_controls : Array[@view.VNode] = [
    @view.VNode::element(
      "form",
      [
        @view.input(attrs=[
          @view.attr("type", "hidden"),
          @view.attr("name", "_csrf"),
          @view.attr("value", frame.csrf_token),
        ]),
        @view.input(attrs=[
          @view.attr("type", "file"),
          @view.attr("name", "file"),
          @view.attr("accept", "image/png,image/jpeg,image/gif,image/webp"),
          @view.attr("required", ""),
        ]),
        ui_button(frame.t_key(@gen.I18nKey::UsersPrefsAvatarUpload), attrs=[
          @view.attr("type", "submit"),
          @view.attr_class("button"),
        ]),
      ],
      attrs=[
        @view.attr("method", "post"),
        @view.attr("action", "/preferences/avatar"),
        @view.attr("enctype", "multipart/form-data"),
        @view.attr("data-avatar-upload-form", "1"),
        @view.attr_class("inline-form avatar-upload-form"),
      ],
    ),
  ]
  if avatar_upload_id > 0L {
    avatar_controls.push(
      @view.form_with_csrf(
        safe_url("/preferences/avatar"),
        frame.csrf_token,
        [
          ui_button(frame.t_key(@gen.I18nKey::UsersPrefsAvatarRemove), attrs=[
            @view.attr("type", "submit"),
            @view.attr_class("action-button danger"),
          ]),
        ],
        http_method="delete",
        attrs=[@view.attr_class("inline-form")],
      ),
    )
  }
  let title_field = if frame.staff() {
    ui_field(
      frame.t_key(@gen.I18nKey::UsersPrefsTitleLabel),
      [ui_input(name="title", value=values.title, errors~)],
      name="title",
      errors~,
      attrs=[@view.attr_class("field field-title")],
    )
  } else {
    select_field(
      "title",
      title_options,
      label=Some(frame.t_key(@gen.I18nKey::UsersPrefsTitleLabel)),
      selected=Some(values.title),
      errors~,
    )
  }
  let content : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text(frame.t_key(@gen.I18nKey::UsersProfilePreferences))]),
    ], attrs=[@view.attr_class("page-header")]),
    prefs_nav(frame, "profile"),
    ui_card([
      ui_card_header(frame.t_key(@gen.I18nKey::UsersPrefsAvatarTitle)),
      ui_card_content([
        @view.div([
          avatar_preview,
          @view.div(avatar_controls, attrs=[@view.attr_class("avatar-upload-controls")]),
        ], attrs=[@view.attr_class("avatar-upload-box")]),
      ]),
    ], attrs=[@view.attr_class("prefs-avatar-card")]),
    @view.form_with_csrf(safe_url("/preferences"), frame.csrf_token, [
      ui_field(
        frame.t_key(@gen.I18nKey::UsersPreferencesFullName),
        [ui_input(name="name", value=values.name, errors~)],
        name="name",
        errors~,
        attrs=[@view.attr_class("field field-name")],
      ),
      title_field,
      ui_field(
        frame.t_key(@gen.I18nKey::UsersPreferencesBio),
        [ui_textarea(name="bio", value=values.bio, errors~)],
        name="bio",
        errors~,
        attrs=[@view.attr_class("field field-bio")],
      ),
      ui_field(
        frame.t_key(@gen.I18nKey::UsersPreferencesLocation),
        [ui_input(name="location", value=values.location, errors~)],
        name="location",
        errors~,
        attrs=[@view.attr_class("field field-location")],
      ),
      ui_field(
        frame.t_key(@gen.I18nKey::UsersPreferencesWebsite),
        [ui_input(name="website", value=values.website, errors~)],
        name="website",
        errors~,
        attrs=[@view.attr_class("field field-website")],
      ),
      ui_button(frame.t_key(@gen.I18nKey::UsersPreferencesSave), attrs=[
        @view.attr("type", "submit"),
        @view.attr_class("button button-primary"),
      ]),
    ], http_method="patch", attrs=[@view.attr_class("stacked")]),
  ]
  page(frame, frame.t_key(@gen.I18nKey::UsersProfilePreferences), content)
}

///|
pub fn security_preferences_page(
  frame : Frame,
  totp_enabled : Bool,
  pending_secret : String,
  pending_uri : String,
  errors : Map[String, Array[String]],
) -> @view.VNode {
  let totp_body : Array[@view.VNode] = [
    @view.div([
      ui_badge(
        if totp_enabled {
          frame.t_key(@gen.I18nKey::UsersSecurityTotpEnabledBadge)
        } else {
          frame.t_key(@gen.I18nKey::UsersSecurityTotpDisabledBadge)
        },
        variant=if totp_enabled { "default" } else { "secondary" },
      ),
    ], attrs=[@view.attr_class("totp-status-row")]),
    @view.p([@view.text(frame.t_key(@gen.I18nKey::UsersSecurityTotpSetupDesc))], attrs=[
      @view.attr_class("meta"),
    ]),
  ]
  if totp_enabled {
    totp_body.push(
      @view.form_with_csrf(
        safe_url("/preferences/2fa/disable"),
        frame.csrf_token,
        [
          ui_field(
            frame.t_key(@gen.I18nKey::UsersSecurityPasswordConfirm),
            [ui_input(name="password", input_type="password", errors~, attrs=[@view.attr("required", "")])],
            name="password",
            errors~,
          ),
          ui_field(
            frame.t_key(@gen.I18nKey::UsersSecurityTotpCodeLabel),
            [ui_input(name="code", errors~, attrs=[
              @view.attr("required", ""),
              @view.attr("maxlength", "8"),
              @view.attr("inputmode", "numeric"),
              @view.attr("autocomplete", "one-time-code"),
            ])],
            name="code",
            errors~,
          ),
          ui_button(frame.t_key(@gen.I18nKey::UsersSecurityTotpDisable), variant="danger", attrs=[
            @view.attr("type", "submit"),
            @view.attr_class("button danger"),
          ]),
        ],
        attrs=[@view.attr_class("stacked")],
      ),
    )
  } else if pending_secret.is_empty() {
    totp_body.push(
      @view.form_with_csrf(
        safe_url("/preferences/2fa/setup"),
        frame.csrf_token,
        [
          ui_button(frame.t_key(@gen.I18nKey::UsersSecurityTotpStart), attrs=[
            @view.attr("type", "submit"),
            @view.attr_class("button button-primary"),
          ]),
        ],
      ),
    )
  } else {
    totp_body.push(
      @view.div([
        @view.p([@view.strong([@view.text(frame.t_key(@gen.I18nKey::UsersSecurityTotpSecretLabel))])]),
        @view.code([@view.text(pending_secret)], attrs=[@view.attr_class("totp-secret-code")]),
        @view.p([@view.strong([@view.text(frame.t_key(@gen.I18nKey::UsersSecurityTotpUriLabel))])]),
        @view.code([@view.text(pending_uri)], attrs=[@view.attr_class("totp-uri-box")]),
      ], attrs=[@view.attr_class("totp-setup-panel")]),
    )
    totp_body.push(
      @view.form_with_csrf(
        safe_url("/preferences/2fa/enable"),
        frame.csrf_token,
        [
          ui_field(
            frame.t_key(@gen.I18nKey::UsersSecurityTotpCodeLabel),
            [ui_input(name="code", errors~, attrs=[
              @view.attr("required", ""),
              @view.attr("maxlength", "8"),
              @view.attr("inputmode", "numeric"),
              @view.attr("autocomplete", "one-time-code"),
            ])],
            name="code",
            errors~,
          ),
          ui_button(frame.t_key(@gen.I18nKey::UsersSecurityTotpEnable), attrs=[
            @view.attr("type", "submit"),
            @view.attr_class("button button-primary"),
          ]),
        ],
        attrs=[@view.attr_class("stacked")],
      ),
    )
  }
  let sessions_card = ui_card([
    ui_card_header(frame.t_key(@gen.I18nKey::UsersSecuritySessionsHeading)),
    ui_card_content([
      @view.p([@view.text(frame.t_key(@gen.I18nKey::UsersSecurityLogoutAllDesc))], attrs=[
        @view.attr_class("meta"),
      ]),
      @view.form_with_csrf(
        safe_url("/preferences/logout-all"),
        frame.csrf_token,
        [
          ui_button(frame.t_key(@gen.I18nKey::UsersSecurityLogoutAll), variant="danger", attrs=[
            @view.attr("type", "submit"),
            @view.attr_class("button danger"),
          ]),
        ],
      ),
    ]),
  ])
  let content : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text(frame.t_key(@gen.I18nKey::UsersSecurityTitle))]),
    ], attrs=[@view.attr_class("page-header")]),
    prefs_nav(frame, "security"),
    ui_card([
      ui_card_header(frame.t_key(@gen.I18nKey::UsersSecurityTotpHeading)),
      ui_card_content(totp_body),
    ]),
    sessions_card,
  ]
  page(frame, frame.t_key(@gen.I18nKey::UsersSecurityTitle), content)
}

///|
pub fn login_2fa_page(frame : Frame, failed : Bool) -> @view.VNode {
  let body : Array[@view.VNode] = []
  if failed {
    body.push(
      ui_alert(
        [@view.text(frame.t_key(@gen.I18nKey::UsersLoginTwoFactorInvalid))],
        variant="danger",
      ),
    )
  }
  body.push(
    @view.form_with_csrf(
      safe_url("/login/2fa"),
      frame.csrf_token,
      [
        ui_field(
          frame.t_key(@gen.I18nKey::UsersSecurityTotpCodeLabel),
          [
            ui_input(
              name="code",
              attrs=[
                @view.attr("required", ""),
                @view.attr("maxlength", "8"),
                @view.attr("inputmode", "numeric"),
                @view.attr("autocomplete", "one-time-code"),
                @view.attr("autofocus", ""),
              ],
            ),
          ],
          name="code",
        ),
        ui_button(frame.t_key(@gen.I18nKey::UsersLoginTwoFactorVerify), attrs=[
          @view.attr("type", "submit"),
          @view.attr_class("button button-primary"),
        ]),
      ],
      attrs=[@view.attr_class("stacked")],
    ),
  )
  let card = ui_card([
    ui_card_header(
      frame.t_key(@gen.I18nKey::UsersLoginTwoFactorTitle),
      description=Some(frame.t_key(@gen.I18nKey::UsersLoginTwoFactorDesc)),
    ),
    ui_card_content(body),
  ])
  page(frame, frame.t_key(@gen.I18nKey::UsersLoginTwoFactorTitle), [card])
}

///|
pub fn forgot_password_page(
  frame : Frame,
  notice : String?,
  error : String,
) -> @view.VNode {
  let form : Array[@view.VNode] = [
    ui_field(
      frame.t_key(@gen.I18nKey::UsersSignupEmail),
      [
        ui_input(
          name="email",
          input_type="email",
          attrs=[@view.attr("required", "")],
        ),
      ],
      name="email",
    ),
    ui_button(frame.t_key(@gen.I18nKey::UsersForgotSendLink), attrs=[@view.attr("type", "submit")]),
  ]
  let content : Array[@view.VNode] = []
  match notice {
    Some(text) =>
      content.push(
        ui_alert(
          [@view.text(text)],
          title=Some(frame.t_key(@gen.I18nKey::UsersForgotCheckInbox)),
          variant="info",
        ),
      )
    None => ()
  }
  if !error.is_empty() {
    content.push(
      ui_alert([@view.text(error)], title=Some(frame.t_key(@gen.I18nKey::UsersForgotTryAgain)), variant="danger"),
    )
  }
  content.push(
    @view.form_with_csrf(safe_url("/forgot-password"), frame.csrf_token, form),
  )
  let card = ui_card([
    ui_card_header(
      frame.t_key(@gen.I18nKey::UsersForgotTitle),
      description=Some(frame.t_key(@gen.I18nKey::UsersForgotDescription)),
    ),
    ui_card_content(content),
    ui_card_footer([
      ui_link_button(frame.t_key(@gen.I18nKey::UsersForgotBackToSignIn), "/login", variant="link"),
    ]),
  ])
  page(frame, frame.t_key(@gen.I18nKey::UsersForgotTitle), [card])
}

///|
pub fn reset_password_page(
  frame : Frame,
  token : String,
  error : String,
) -> @view.VNode {
  let content : Array[@view.VNode] = []
  if !error.is_empty() {
    content.push(
      ui_alert([@view.text(error)], title=Some(frame.t_key(@gen.I18nKey::UsersResetCannotSave)), variant="danger"),
    )
  }
  content.push(
    @view.form_with_csrf(
      safe_url("/reset-password/" + token),
      frame.csrf_token,
      [
        ui_field(
          frame.t_key(@gen.I18nKey::UsersResetNewPassword),
          [
            ui_input(
              name="password",
              input_type="password",
              attrs=[
                @view.attr("required", ""),
                @view.attr("minlength", "8"),
              ],
            ),
          ],
          name="password",
        ),
        ui_button(frame.t_key(@gen.I18nKey::UsersResetSavePassword), attrs=[@view.attr("type", "submit")]),
      ],
    ),
  )
  let card = ui_card([
    ui_card_header(
      frame.t_key(@gen.I18nKey::UsersResetTitle),
      description=Some(frame.t_key(@gen.I18nKey::UsersResetDescription)),
    ),
    ui_card_content(content),
  ])
  page(frame, frame.t_key(@gen.I18nKey::UsersResetTitle), [card])
}
