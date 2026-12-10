//! Display projections of the domain rows. Views accept these instead of ORM
//! models so they can be compiled and tested without the database layer.

///|
pub(all) struct CategoryView {
  id : Int64
  name : String
  slug : String
  color : String
  description : String
  position : Int64
  topic_count : Int64
  post_count : Int64
  parent_id : Int64
  topic_template : String
}

///|
/// Public projection of an account. The password hash never leaves the server.
pub(all) struct AuthorView {
  id : Int64
  username : String
  email : String
  name : String
  bio : String
  location : String
  website : String
  admin : Bool
  moderator : Bool
  trust_level : Int64
  topic_count : Int64
  post_count : Int64
  likes_given : Int64
  likes_received : Int64
  email_level : Int64
  notification_prefs : String
  created_at : Int64
  last_seen_at : Int64
  silenced_until : Int64
  suspended_until : Int64
  solutions_count : Int64
  avatar_upload_id : Int64
  title : String
}

///|
pub(all) struct GroupView {
  id : Int64
  name : String
  slug : String
  color : String
  bio : String
  visibility : Int64
  member_count : Int64
  created_at : Int64
}

///|
pub(all) struct BadgeView {
  id : Int64
  name : String
  slug : String
  description : String
  icon : String
  color : String
  badge_type : Int64
  created_at : Int64
}

///|
pub(all) struct DraftView {
  id : Int64
  user_id : Int64
  draft_key : String
  title : String
  raw : String
  created_at : Int64
  updated_at : Int64
}

///|
pub(all) struct EmailLogView {
  id : Int64
  user_id : Int64
  recipient : String
  email_type : String
  subject : String
  body : String
  status : String
  detail : String
  created_at : Int64
}

///|
pub(all) struct FlagView {
  id : Int64
  post_id : Int64
  user_id : Int64
  reason : String
  message : String
  status : String
  handled_by : Int64
  handled_at : Int64
  created_at : Int64
}

///|
pub(all) struct WatchedWordView {
  id : Int64
  word : String
  action : String
  replacement : String
  enabled : Bool
  created_at : Int64
}

///
pub(all) struct ReviewableView {
  id : Int64
  target_type : String
  target_id : Int64
  flag_id : Int64
  reason : String
  score : Int64
  status : String
  claimed_by : Int64
  handled_by : Int64
  handled_at : Int64
  created_at : Int64
}

///
pub(all) struct NotificationView {
  id : Int64
  user_id : Int64
  notification_type : String
  topic_id : Int64
  post_id : Int64
  actor_id : Int64
  read : Bool
  created_at : Int64
}

///|
pub(all) struct TagView {
  id : Int64
  name : String
  topic_count : Int64
}

///|
pub(all) struct StaffLogView {
  id : Int64
  actor_id : Int64
  action : String
  target_type : String
  target_id : Int64
  details : String
  created_at : Int64
}

///|
pub(all) struct TopicView {
  id : Int64
  title : String
  slug : String
  category_id : Int64
  user_id : Int64
  posts_count : Int64
  reply_count : Int64
  like_count : Int64
  views : Int64
  highest_post_number : Int64
  last_posted_at : Int64
  created_at : Int64
  updated_at : Int64
  pinned : Bool
  closed : Bool
  archived : Bool
  deleted : Bool
  excerpt : String
  archetype : String
  slow_mode_seconds : Int64
  split_from_topic_id : Int64
  accepted_post_id : Int64
  pinned_globally : Bool
}

///|
pub(all) struct PostRowView {
  id : Int64
  topic_id : Int64
  user_id : Int64
  post_number : Int64
  raw : String
  cooked : String
  reply_to_post_number : Int64
  like_count : Int64
  reads : Int64
  word_count : Int64
  version : Int64
  deleted : Bool
  created_at : Int64
  updated_at : Int64
  wiki : Bool
  whisper : Bool
}

///|
pub(all) struct ReactionSummary {
  key : String
  emoji : String
  count : Int64
  reacted_by_me : Bool
  users : Array[String]
}

///|
pub(all) struct AcceptedSolutionView {
  post_id : Int64
  post_number : Int64
  author : AuthorView
  excerpt : String
  created_at : Int64
}

///|
pub(all) struct PollOptionView {
  id : Int64
  label : String
  votes_count : Int64
  percentage : Int64
  voted_by_me : Bool
}

///|
pub(all) struct PollView {
  id : Int64
  name : String
  poll_type : String
  min_choices : Int64
  max_choices : Int64
  public_voters : Bool
  status : String
  closes_at : Int64
  total_voters : Int64
  user_voted : Bool
  can_manage : Bool
  options : Array[PollOptionView]
  voters : Array[String]
}

///|
pub(all) struct SearchFilterValues {
  q : String
  category : String
  status : String
  author : String
  tag : String
  in_title : Bool
  after : String
  before : String
  order : String
}

///|
pub(all) struct SearchHitView {
  topic : TopicView
  author : AuthorView
  category : CategoryView
  tags : Array[String]
  post_number : Int64
  post_href : String
  title_segments : Array[(String, Bool)]
  snippet_segments : Array[(String, Bool)]
  like_count : Int64
  views : Int64
  created_at : Int64
}

///|
pub(all) struct SiteSettingsValues {
  site_name : String
  site_description : String
  login_required : Bool
  invite_only : Bool
  default_locale : String
  min_trust_to_create_topic : String
  min_trust_to_edit_wiki : String
  max_upload_kb : String
}

///|
pub(all) struct SummaryPostMetric {
  topic_title : String
  href : String
  excerpt : String
  like_count : Int64
  created_at : Int64
}

///|
pub(all) struct SummaryTopicMetric {
  topic : TopicView
  like_count : Int64
  views : Int64
  created_at : Int64
}

///|
pub(all) struct SummaryUserMetric {
  user : AuthorView
  count : Int64
}

///|
pub(all) struct SummaryCategoryMetric {
  category : CategoryView
  post_count : Int64
}

///|
pub(all) struct UserSummaryData {
  top_replies : Array[SummaryPostMetric]
  top_topics : Array[SummaryTopicMetric]
  interacted_users : Array[SummaryUserMetric]
  top_categories : Array[SummaryCategoryMetric]
}

///|
pub(all) struct WebhookEntry {
  id : Int64
  name : String
  payload_url : String
  has_signing_key : Bool
  events : Array[String]
  active : Bool
  created_at : Int64
}

///|
pub(all) struct WebhookDeliveryEntry {
  id : Int64
  webhook_id : Int64
  webhook_name : String
  event_name : String
  delivery_id : String
  status_code : Int64
  response_body : String
  success : Bool
  attempt_count : Int64
  error_message : String
  delivered_at : Int64
}
