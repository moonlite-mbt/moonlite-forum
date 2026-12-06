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
