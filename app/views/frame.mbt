//! Per request view context. Everything here is display data: the controller
//! projects the signed in user and the request state before the view runs.

///|
pub struct Frame {
  site_name : String
  csrf_token : String
  viewer : @model.User?
  notice : String?
  alert : String?
  stylesheet : String?
  now : Int64
  unread_notifications : Int64
  path : String
  script : @view.VNode?
}

///|
pub fn Frame::new(
  site_name~ : String,
  csrf_token~ : String,
  viewer~ : @model.User?,
  notice~ : String?,
  alert~ : String?,
  stylesheet~ : String?,
  now~ : Int64,
  unread_notifications~ : Int64 = 0L,
  path~ : String,
  script~ : @view.VNode?,
) -> Frame {
  {
    site_name,
    csrf_token,
    viewer,
    notice,
    alert,
    stylesheet,
    now,
    unread_notifications,
    path,
    script,
  }
}

///|
pub fn Frame::csrf_token(self : Frame) -> String {
  self.csrf_token
}

///|
pub fn Frame::viewer(self : Frame) -> @model.User? {
  self.viewer
}

///|
pub fn Frame::now(self : Frame) -> Int64 {
  self.now
}

///|
pub fn Frame::site_name(self : Frame) -> String {
  self.site_name
}

///|
pub fn Frame::staff(self : Frame) -> Bool {
  match self.viewer {
    Some(user) => user.admin || user.moderator
    None => false
  }
}

///|
pub fn Frame::admin(self : Frame) -> Bool {
  match self.viewer {
    Some(user) => user.admin
    None => false
  }
}

///|
/// Signed in user id, or `None` for anonymous visitors.
pub fn Frame::viewer_id(self : Frame) -> Int64? {
  match self.viewer {
    Some(user) => Some(user.id)
    None => None
  }
}

///|
pub fn Frame::can_write(self : Frame) -> Bool {
  match self.viewer {
    Some(_) => true
    None => false
  }
}
