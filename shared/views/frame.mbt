//! Per request view context. Everything here is display data: the controller
//! projects the signed in user and the request state before the view runs.

///|
pub struct Frame {
  i18n : @view.I18n
  site_name : String
  site_description : String
  csrf_token : String
  viewer : @view.Viewer?
  viewer_avatar_upload_id : Int64
  notice : String?
  alert : String?
  stylesheet : String?
  now : Int64
  unread_notifications : Int64
  path : String
  script : @view.VNode?
  editor_script : String?
  csp_nonce : String?
  importmap : @view.VNode?
  stylesheets : Array[@view.VNode]
}

///|
pub fn Frame::new(
  i18n~ : @view.I18n,
  site_name~ : String = "",
  site_description~ : String = "",
  csrf_token~ : String = "",
  viewer~ : @view.Viewer? = None,
  viewer_avatar_upload_id~ : Int64 = 0L,
  notice~ : String? = None,
  alert~ : String? = None,
  stylesheet~ : String? = None,
  now~ : Int64 = 0L,
  unread_notifications~ : Int64 = 0L,
  path~ : String = "",
  script~ : @view.VNode? = None,
  editor_script~ : String? = None,
  csp_nonce~ : String? = None,
  importmap~ : @view.VNode? = None,
  stylesheets~ : Array[@view.VNode] = [],
) -> Frame {
  {
    i18n,
    site_name,
    site_description,
    csrf_token,
    viewer,
    viewer_avatar_upload_id,
    notice,
    alert,
    stylesheet,
    now,
    unread_notifications,
    path,
    script,
    editor_script,
    csp_nonce,
    importmap,
    stylesheets,
  }
}

///|
pub fn Frame::csrf_token(self : Frame) -> String {
  self.csrf_token
}

///|
pub fn Frame::viewer(self : Frame) -> @view.Viewer? {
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
pub fn Frame::site_description(self : Frame) -> String {
  self.site_description
}

///|
pub fn Frame::viewer_avatar_upload_id(self : Frame) -> Int64 {
  self.viewer_avatar_upload_id
}

///|
pub fn Frame::staff(self : Frame) -> Bool {
  match self.viewer {
    Some(viewer) => viewer.admin || viewer.moderator
    None => false
  }
}

///|
pub fn Frame::admin(self : Frame) -> Bool {
  match self.viewer {
    Some(viewer) => viewer.admin
    None => false
  }
}

///|
/// Signed in user id, or `None` for anonymous visitors.
pub fn Frame::viewer_id(self : Frame) -> Int64? {
  match self.viewer {
    Some(viewer) => if viewer.id > 0L { Some(viewer.id) } else { None }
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

///|
/// Translate a key for this request. Missing keys fall back to the key itself.
pub fn Frame::t(self : Frame, key : String) -> String {
  self.i18n.t(key)
}

///|
/// Translate a generated, compile time checked key.
pub fn Frame::t_key(self : Frame, key : @gen.I18nKey) -> String {
  self.i18n.t_msg(key)
}

pub fn Frame::locale(self : Frame) -> String {
  self.i18n.locale()
}

///|
/// Fingerprinted URL of the rich text editor bundle, when one is built.
pub fn Frame::editor_script(self : Frame) -> String? {
  self.editor_script
}

///|
/// Per request CSP nonce, when the security middleware installed one.
pub fn Frame::csp_nonce(self : Frame) -> String? {
  self.csp_nonce
}

///|
/// Import map and preload links for third party ES modules.
pub fn Frame::importmap(self : Frame) -> @view.VNode? {
  self.importmap
}

///|
/// Stylesheet links resolved by the `app/assets/styles/` convention.
pub fn Frame::stylesheets(self : Frame) -> Array[@view.VNode] {
  self.stylesheets
}
