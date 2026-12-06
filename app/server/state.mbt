///|
/// Application state threaded through every controller action. The database,
/// keys, clock and asset host are injected once and then passed explicitly.
pub struct AppState {
  forum : @db.Forum
  keyring : @security.Keyring
  csrf : @security.CsrfProtection
  sessions : @security.CookieSessionStore
  hasher : @auth.PasswordHasher
  clock : &@core.Clock
  rng : &@core.Rng
  assets : @assets.AssetHost
  logger : &@telemetry.Logger
  secure_cookies : Bool
  site_name : String
  page_size : Int32
  base_url : String
  smtp : @mailer.SmtpConfig?
  broadcaster : @cable.MemoryBroadcaster
  uploads_dir : String
}

///|
pub fn AppState::new(
  forum~ : @db.Forum,
  keyring~ : @security.Keyring,
  clock : &@core.Clock,
  rng : &@core.Rng,
  logger : &@telemetry.Logger,
  assets_root~ : String,
  secure_cookies~ : Bool = false,
  password_cost~ : Int32 = 4,
  site_name~ : String = "MoonLite Forum",
  page_size~ : Int32 = 20,
  base_url~ : String = "http://127.0.0.1:3000",
  smtp~ : @mailer.SmtpConfig? = None,
  uploads_dir~ : String = "data/uploads",
) -> AppState {
  {
    forum,
    keyring,
    csrf: @security.CsrfProtection::new(keyring, rng, secure=secure_cookies),
    sessions: @security.CookieSessionStore::new(
      keyring,
      clock,
      rng,
      secure=secure_cookies,
    ),
    hasher: @auth.PasswordHasher::new(rng, cost=password_cost),
    clock,
    rng,
    assets: @assets.AssetHost::from_directory(assets_root),
    logger,
    secure_cookies,
    site_name,
    page_size,
    base_url,
    smtp,
    broadcaster: @cable.MemoryBroadcaster::new(),
    uploads_dir,
  }
}

///|
pub fn AppState::repo(self : AppState) -> @repo.Repo {
  self.forum.repo()
}

///|
pub fn AppState::forum(self : AppState) -> @db.Forum {
  self.forum
}

///|
pub fn AppState::keyring(self : AppState) -> @security.Keyring {
  self.keyring
}

///|
pub fn AppState::csrf(self : AppState) -> @security.CsrfProtection {
  self.csrf
}

///|
pub fn AppState::sessions(self : AppState) -> @security.CookieSessionStore {
  self.sessions
}

///|
pub fn AppState::hasher(self : AppState) -> @auth.PasswordHasher {
  self.hasher
}

///|
pub fn AppState::clock(self : AppState) -> &@core.Clock {
  self.clock
}

///|
pub fn AppState::rng(self : AppState) -> &@core.Rng {
  self.rng
}

///|
pub fn AppState::assets(self : AppState) -> @assets.AssetHost {
  self.assets
}

///|
pub fn AppState::logger(self : AppState) -> &@telemetry.Logger {
  self.logger
}

///|
pub fn AppState::secure_cookies(self : AppState) -> Bool {
  self.secure_cookies
}

///|
pub fn AppState::site_name(self : AppState) -> String {
  self.site_name
}

///|
pub fn AppState::page_size(self : AppState) -> Int32 {
  self.page_size
}

///|
pub fn AppState::now_micros(self : AppState) -> Int64 {
  self.clock.now_utc_micros()
}

///|
pub fn AppState::base_url(self : AppState) -> String {
  self.base_url
}

///|
pub fn AppState::smtp(self : AppState) -> @mailer.SmtpConfig? {
  self.smtp
}

///|
pub fn AppState::broadcaster(self : AppState) -> @cable.MemoryBroadcaster {
  self.broadcaster
}

///|
pub fn AppState::uploads_dir(self : AppState) -> String {
  self.uploads_dir
}
