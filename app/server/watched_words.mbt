//! Watched words and queued first posts.

///
pub(all) struct WordResult {
  text : String
  flag : Bool
}

///
fn replace_ci(text : String, needle : String, replacement : String) -> String {
  let out = StringBuilder()
  let mut rest = text
  let mut lower = text.to_lower()
  while true {
    match lower.find(needle) {
      Some(index) => {
        let at = index.to_int()
        out.write_string(rest[:at].to_owned())
        out.write_string(replacement)
        let start = at + needle.length()
        if start > rest.length() {
          break
        }
        rest = rest[start:].to_owned()
        lower = lower[start:].to_owned()
      }
      None => {
        out.write_string(rest)
        break
      }
    }
  }
  out.to_string()
}

///
/// Applies enabled watched words. `block` rejects the content, `censor` and
/// `replace` rewrite it before cooking, and `flag` queues the post for review.
pub async fn apply_words(
  state : AppState,
  text : String,
) -> WordResult raise @controller.ControllerError {
  let words = state.repo().all(
    @model.watched_word_model(),
    conditions=[@record.where_eq("enabled", @record.Bool(true))],
    order=Some("id"),
  ) catch { _ => [] }
  let mut current = text
  let mut flagged = false
  for word in words {
    let needle = word.word.trim().to_lower().to_owned()
    if needle.is_empty() || !current.to_lower().contains(needle) {
      continue
    }
    match word.action {
      "block" =>
        raise @controller.UnprocessableEntity(errors=@views.errors_map([
          ("raw", "contains a blocked word"),
        ]))
      "censor" => current = replace_ci(current, needle, "*".repeat(needle.length()))
      "replace" => current = replace_ci(current, needle, word.replacement)
      "flag" => flagged = true
      _ => ()
    }
  }
  { text: current, flag: flagged }
}

///
/// Creates a reviewable for a post that needs staff attention, optionally
/// hiding it until a moderator agrees.
pub async fn queue_post_review(
  state : AppState,
  topic_id : Int64,
  post_number : Int64,
  actor : @model.User,
  reason : String,
  score : Int64,
) -> Unit {
  let repo = state.repo()
  let found = repo.all(
    @model.post_model(),
    conditions=[
      @record.where_eq("topic_id", @record.Int64(topic_id)),
      @record.where_eq("post_number", @record.Int64(post_number)),
    ],
    limit=Some(1),
  ) catch { _ => [] }
  for post in found {
    let row : @model.Reviewable = {
      id: 0L,
      target_type: "post",
      target_id: post.id,
      flag_id: 0L,
      reason,
      score,
      status: "pending",
      claimed_by: 0L,
      handled_by: 0L,
      handled_at: 0L,
      created_at: state.now_micros(),
    }
    ignore(repo.insert(@model.reviewable_model(), row) catch { _ => None })
    if reason == "queued_post" {
      ignore(
        repo.execute("UPDATE posts SET deleted = TRUE WHERE id = ?", [
          @record.Int64(post.id),
        ]),
      )
      state.forum().recount() catch { _ => () }
    }
    let staff = repo.all(@model.user_model()) catch { _ => [] }
    for account in staff {
      if account.admin || account.moderator {
        notify(state, account.id, "flagged", topic_id, post.id, actor.id) catch {
          _ => ()
        }
      }
    }
  }
}

///|
pub fn watched_words_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let words = state.repo().all(
      @model.watched_word_model(),
      order=Some("word"),
    )
    let frame = frame_for(state, ctx, Some(staff))
    ctx.html_ok(@views.admin_watched_words_page(frame, view_watched_words(words)))
  }
}

///|
pub fn create_watched_word_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let pairs = ctx.form_pairs()
    let word = form_text(pairs, "word").trim().to_owned()
    let action = form_text(pairs, "action")
    let replacement = form_text(pairs, "replacement").trim().to_owned()
    if word.is_empty() || !["block", "censor", "flag", "replace"].contains(action) {
      raise @controller.InvalidParam(field="word", message=t_req_key(ctx.request(), @gen.I18nKey::ServerErrorWatchedWordInvalid))
    }
    let row : @model.WatchedWord = {
      id: 0L,
      word,
      action,
      replacement,
      enabled: true,
      created_at: state.now_micros(),
    }
    let created = try {
      state.repo().insert(@model.watched_word_model(), row)
    } catch {
      @record.UniqueViolation(_) =>
        raise @controller.UnprocessableEntity(errors=@views.errors_map([
          ("word", "is already watched"),
        ]))
      err => raise @controller.Conflict(@record.DbError::message(err))
    }
    ignore(created)
    log_staff(state, staff, "create_watched_word", "watched_word", 0L, action)
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashWatchedWordAdded))
    ctx.redirect_to("/admin/watched-words")
  }
}

///|
pub fn delete_watched_word_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let id = match parse_int64(ctx.param_required("id")) {
      Some(value) => value
      None => raise @controller.InvalidParam(field="id", message=t_req_key(ctx.request(), @gen.I18nKey::ServerErrorNotAnId))
    }
    let found = state.repo().find(@model.watched_word_model(), id) catch {
      err => raise @controller.Conflict(@record.DbError::message(err))
    }
    let word = match found {
      Some(value) => value
      None => raise @controller.NotFound(resource="watched word")
    }
    ignore(
      state.repo().delete(@model.watched_word_model(), word) catch {
        _ => @record.ExecResult::new(0)
      },
    )
    log_staff(state, staff, "delete_watched_word", "watched_word", word.id, word.word)
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashWatchedWordRemoved))
    ctx.redirect_to("/admin/watched-words")
  }
}
