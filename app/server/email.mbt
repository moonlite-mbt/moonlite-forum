//! Notification email: logged first, then delivered through SMTP when the
//! deployment configured it. Delivery failures never break the request.

///|
pub fn notification_email_subject(
  state : AppState,
  notification_type : String,
  actor_name : String,
  topic_title : String,
) -> String {
  let prefix = "[" + state.site_name() + "] "
  match notification_type {
    "replied" => prefix + actor_name + " replied in \"" + topic_title + "\""
    "mentioned" => prefix + actor_name + " mentioned you in \"" + topic_title + "\""
    "liked" => prefix + actor_name + " liked your post in \"" + topic_title + "\""
    "flagged" => prefix + "A post in \"" + topic_title + "\" was flagged"
    "quoted" => prefix + actor_name + " quoted your post in \"" + topic_title + "\""
    "linked" => prefix + actor_name + " linked to \"" + topic_title + "\""
    "edited" => prefix + actor_name + " edited a post in \"" + topic_title + "\""
    "bookmarked" => prefix + actor_name + " bookmarked \"" + topic_title + "\""
    "approved" => prefix + "Your post or account was approved"
    "badge_granted" => prefix + "You earned a badge"
    "private_message" => prefix + actor_name + " sent you a private message"
    _ => prefix + "New notification"
  }
}

///|
fn notification_email_body(
  state : AppState,
  user : @model.User,
  notification_type : String,
  actor_name : String,
  topic_title : String,
  href : String,
) -> String {
  let url = state.base_url() + href
  let action = match notification_type {
    "replied" => actor_name + " replied in \"" + topic_title + "\""
    "mentioned" => actor_name + " mentioned you in \"" + topic_title + "\""
    "liked" => actor_name + " liked your post in \"" + topic_title + "\""
    "flagged" => "A post in \"" + topic_title + "\" was flagged for review"
    "quoted" => actor_name + " quoted your post in \"" + topic_title + "\""
    "linked" => actor_name + " linked to \"" + topic_title + "\""
    "edited" => actor_name + " edited a post in \"" + topic_title + "\""
    "bookmarked" => actor_name + " bookmarked \"" + topic_title + "\""
    "approved" => "Your post or account was approved"
    "badge_granted" => "You earned a badge"
    "private_message" => actor_name + " sent you a private message: \"" + topic_title + "\""
    _ => "You have a new notification"
  }
  "Hi " + user.name + ",\n\n" + action + ".\n\n" + url + "\n\n" +
  "---\n" +
  "You are receiving this because of your email setting. Change it at " +
  state.base_url() + "/preferences/notifications\n"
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
  let row : @model.EmailLog = {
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
  let inserted = state.repo().insert(@model.email_log_model(), row) catch {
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
  user : @model.User,
  notification_type : String,
  actor_name : String,
  topic_title : String,
  href : String,
) -> Unit {
  if user.email_level <= 0L || user.email_level >= 3L || user.email.is_empty() {
    return
  }
  let subject = notification_email_subject(
    state,
    notification_type,
    actor_name,
    topic_title,
  )
  let body = notification_email_body(
    state,
    user,
    notification_type,
    actor_name,
    topic_title,
    href,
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

