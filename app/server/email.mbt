//! Notification email: logged first, then delivered through SMTP when the
//! deployment configured it. Delivery failures never break the request.

///|
pub fn notification_email_subject(
  state : AppState,
  notification_type : String,
  actor_name : String,
  topic_title : String,
  locale~ : String = "en",
) -> String {
  let prefix = "[" + state.site_name() + "] "
  let dict = i18n_for(locale)
  let args = Map([("actor", actor_name), ("topic", topic_title)])
  let key = match notification_type {
    "replied" => "server.email.subject.replied"
    "mentioned" => "server.email.subject.mentioned"
    "group_mentioned" => "server.email.subject.group_mentioned"
    "watching_category" => "server.email.subject.watching_category"
    "watching_tag" => "server.email.subject.watching_tag"
    "liked" => "server.email.subject.liked"
    "flagged" => "server.email.subject.flagged"
    "quoted" => "server.email.subject.quoted"
    "linked" => "server.email.subject.linked"
    "edited" => "server.email.subject.edited"
    "bookmarked" => "server.email.subject.bookmarked"
    "approved" => "server.email.subject.approved"
    "badge_granted" => "server.email.subject.badge_granted"
    "private_message" => "server.email.subject.private_message"
    "solved" => "server.email.subject.solved"
    "reacted" => "server.email.subject.reacted"
    "bookmark_reminder" => "server.email.subject.bookmark_reminder"
    _ => "server.email.subject.default"
  }
  prefix + dict.t_args(key, args)
}

///|
fn notification_email_body(
  state : AppState,
  user : @gen.User,
  notification_type : String,
  actor_name : String,
  topic_title : String,
  href : String,
  locale~ : String = "en",
) -> String {
  let url = state.base_url() + href
  let dict = i18n_for(locale)
  let args = Map([("actor", actor_name), ("topic", topic_title)])
  let key = match notification_type {
    "replied" => "server.email.body.replied"
    "mentioned" => "server.email.body.mentioned"
    "group_mentioned" => "server.email.body.group_mentioned"
    "watching_category" => "server.email.body.watching_category"
    "watching_tag" => "server.email.body.watching_tag"
    "liked" => "server.email.body.liked"
    "flagged" => "server.email.body.flagged"
    "quoted" => "server.email.body.quoted"
    "linked" => "server.email.body.linked"
    "edited" => "server.email.body.edited"
    "bookmarked" => "server.email.body.bookmarked"
    "approved" => "server.email.body.approved"
    "badge_granted" => "server.email.body.badge_granted"
    "private_message" => "server.email.body.private_message"
    "solved" => "server.email.body.solved"
    "reacted" => "server.email.body.reacted"
    "bookmark_reminder" => "server.email.body.bookmark_reminder"
    _ => "server.email.body.default"
  }
  dict.t_args(@gen.I18nKey::ServerEmailGreeting.key(), Map([("name", user.name)])) +
  dict.t_args(key, args) + ".\n\n" + url + "\n\n" +
  dict.t_args(@gen.I18nKey::ServerEmailBodyFooter.key(), Map([("base", state.base_url())]))
}

///|
/// Records an email in `email_logs`, then attempts SMTP delivery when a
/// transport is configured. The returned row id is 0 when logging failed.
pub async fn send_email(
  state : AppState,
  user_id : Int64,
  recipient : String,
  email_type : String,
  subject : String,
  body : String,
) -> Int64 {
  let now = state.now_micros()
  let row : @gen.EmailLog = {
    id: 0L,
    user_id,
    recipient,
    email_type,
    subject,
    body,
    status: "logged",
    detail: "",
    created_at: now,
  }
  let inserted = state.repo().insert(@gen.email_log_model(), row) catch {
    _ => None
  }
  let id = match inserted {
    Some(value) => value
    None => 0L
  }
  match state.smtp() {
    Some(config) => {
      let transport = @mailer.SmtpTransport::new(config)
      let mailer = @mailer.Mailer::new(transport, state.clock())
      let (status, detail) = try {
        let from = @mailer.EmailAddress::new("no-reply@forum.local")
        let to = @mailer.EmailAddress::new(recipient)
        let message = @mailer.EmailMessage::new(from, [to], subject).text(body)
        let receipt = mailer.deliver(message)
        ("sent", receipt.message_id())
      } catch {
        err => ("failed", @mailer.MailError::message(err))
      }
      if id > 0L {
        ignore(
          state.repo().execute(
            "UPDATE email_logs SET status = ?, detail = ? WHERE id = ?",
            [
              @record.Text(status),
              @record.Text(detail),
              @record.Int64(id),
            ],
          ),
        )
      }
    }
    None => ()
  }
  id
}

///|
pub async fn notification_email(
  state : AppState,
  user : @gen.User,
  notification_type : String,
  actor_name : String,
  topic_title : String,
  href : String,
  locale~ : String = "en",
) -> Unit {
  if user.email_level <= 0L || user.email_level >= 3L || user.email.is_empty() {
    return
  }
  let subject = notification_email_subject(
    state,
    notification_type,
    actor_name,
    topic_title,
    locale=locale,
  )
  let body = notification_email_body(
    state,
    user,
    notification_type,
    actor_name,
    topic_title,
    href,
    locale=locale,
  )
  ignore(
    send_email(
      state,
      user.id,
      user.email,
      notification_type,
      subject,
      body,
    ),
  )
}

///|
pub fn notification_topic(user_id : Int64) -> String {
  "user:" + user_id.to_string()
}

