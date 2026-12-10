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
) -> @view.VNode {
  let content : Array[@view.VNode] = [
    @view.h1([@view.text(frame.t_key(@gen.I18nKey::AuthSignupTitle))]),
    @view.p([
      @view.text(frame.t_key(@gen.I18nKey::UsersSignupDescription)),
    ], attrs=[@view.attr_class("page-description")]),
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
  ]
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
pub fn profile_page(
  frame : Frame,
  user : AuthorView,
  activity : ProfileActivity,
  groups : Array[GroupView],
  badges : Array[BadgeView],
  progress : TrustProgress,
  muted~ : Bool = false,
) -> @view.VNode {
  let header : Array[@view.VNode] = [
    avatar(user, size="lg"),
    @view.div([
      @view.h1([@view.text(user.name)]),
      @view.div([
        @view.text("@" + user.username),
        if user.admin {
          ui_badge(frame.t_key(@gen.I18nKey::UsersProfileAdmin), attrs=[@view.attr_class("topic-flag")])
        } else if user.moderator {
          ui_badge(frame.t_key(@gen.I18nKey::UsersProfileModerator), attrs=[@view.attr_class("topic-flag")])
        } else {
          @view.VNode::Empty
        },
        @view.span([@view.text(frame.t_key(@gen.I18nKey::UsersProfileJoined) + time_ago_long(frame.now(), user.created_at))]),
        @view.span([@view.text(frame.t_key(@gen.I18nKey::UsersProfileSeen) + time_ago_long(frame.now(), user.last_seen_at))]),
        @view.a(safe_url("/u?order=likes&period=all"), [
          ui_badge(trust_level_badge(progress.level), attrs=[
            @view.attr_class("trust-pill"),
            @view.attr("title", trust_level_name(progress.level, i18n=Some(frame.i18n))),
          ]),
        ]),
      ], attrs=[@view.attr_class("profile-handle")]),
    ], attrs=[@view.attr_class("profile-main")]),
  ]
  for node in profile_actions(frame, user, muted) {
    header.push(node)
  }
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
    @view.div([
      @view.div(header, attrs=[@view.attr_class("profile-hero-inner")]),
    ], attrs=[@view.attr_class("profile-hero")]),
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
pub(all) struct PreferenceValues {
  name : String
  bio : String
  location : String
  website : String
}

///|
pub fn preferences_page(
  frame : Frame,
  values : PreferenceValues,
  errors : Map[String, Array[String]],
) -> @view.VNode {
  let content : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text(frame.t_key(@gen.I18nKey::UsersProfilePreferences))]),
      ui_link_button(
        frame.t_key(@gen.I18nKey::UsersPreferencesNotificationSettings),
        "/preferences/notifications",
        attrs=[@view.attr_class("muted-link")],
      ),
    ], attrs=[@view.attr_class("page-header")]),
    @view.form_with_csrf(safe_url("/preferences"), frame.csrf_token, [
      ui_field(
        frame.t_key(@gen.I18nKey::UsersPreferencesFullName),
        [ui_input(name="name", value=values.name, errors~)],
        name="name",
        errors~,
        attrs=[@view.attr_class("field field-name")],
      ),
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
