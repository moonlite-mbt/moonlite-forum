///|
/// Development fallback so `moon run app/main` boots without configuration. It
/// is public by design: production must supply `MOONLITE_SECRET_KEY_BASE`.
let development_secret : String = "moonlite-forum-development-secret-rotate-me"

///|
fn keyring(rng : &@core.Rng, production : Bool) -> @security.Keyring {
  let configured = match @env.get_env_var("MOONLITE_SECRET_KEY_BASE") {
    Some(value) => value.trim().to_owned()
    None => ""
  }
  let secret = if configured.length() >= 32 {
    configured
  } else if production {
    abort(
      "MOONLITE_SECRET_KEY_BASE must be set to at least 32 bytes in production",
    )
  } else {
    development_secret
  }
  @security.Keyring::from_secret(@security.string_to_bytes(secret), rng) catch {
    _ => abort("MOONLITE_SECRET_KEY_BASE must be at least 32 bytes")
  }
}

///|
fn base_url() -> String {
  match @env.get_env_var("MOONLITE_BASE_URL") {
    Some(value) => {
      let trimmed = value.trim().to_owned()
      if trimmed.is_empty() {
        "http://127.0.0.1:3000"
      } else if trimmed.has_suffix("/") {
        trimmed[:trimmed.length() - 1].to_owned()
      } else {
        trimmed
      }
    }
    None => "http://127.0.0.1:3000"
  }
}

///|
fn uploads_dir() -> String {
  match @env.get_env_var("MOONLITE_UPLOADS_DIR") {
    Some(value) =>
      if value.trim().is_empty() {
        "data/uploads"
      } else {
        value.trim().to_owned()
      }
    None => "data/uploads"
  }
}

///|
fn smtp_config() -> @mailer.SmtpConfig? {
  match @env.get_env_var("SMTP_HOST") {
    Some(host) =>
      if host.trim().is_empty() {
        None
      } else {
        Some(
          @mailer.SmtpConfig::new(
            host.trim().to_owned(),
            port=match @env.get_env_var("SMTP_PORT") {
              Some(value) => try {
                @string.parse_int64(value).to_int()
              } catch {
                _ => 587
              }
              None => 587
            },
            username=@env.get_env_var("SMTP_USERNAME").unwrap_or(""),
            password=@env.get_env_var("SMTP_PASSWORD").unwrap_or(""),
            security=match @env.get_env_var("SMTP_SECURITY") {
              Some("tls") | Some("implicit") => @mailer.SmtpSecurity::ImplicitTls
              Some("plain") => @mailer.SmtpSecurity::Plain
              _ => @mailer.SmtpSecurity::StartTls
            },
          ),
        )
      }
    None => None
  }
}

///|
fn database_url() -> String {
  match @env.get_env_var("DATABASE_URL") {
    Some(value) =>
      if value.trim().is_empty() {
        "sqlite:db/forum.db"
      } else {
        value
      }
    None => "sqlite:db/forum.db"
  }
}

///|
fn port_from_env() -> Int32 {
  match @env.get_env_var("MOONLITE_PORT") {
    Some(value) =>
      try {
        @string.parse_int(value)
      } catch {
        _ => 3000
      }
    None => 3000
  }
}

///|
fn demo_password() -> String {
  match @env.get_env_var("MOONLITE_DEMO_PASSWORD") {
    Some(value) => value
    None => "moonlite-demo"
  }
}

///|
async fn main {
  let env = @core.Env::from_optional(@env.get_env_var("MOONLITE_ENV"))
  let system_clock = @host.SystemClock::new()
  let system_rng = @host.SystemRng::new()
  let clock : &@core.Clock = system_clock
  let rng : &@core.Rng = system_rng
  let logger : &@telemetry.Logger = @telemetry.ConsoleLogger::new(
    clock,
    min_level=@telemetry.Info,
    format=@telemetry.Text,
  )
  @fs.mkdir("db", recursive=true, allow_exist=true) catch { _ => () }
  let url = database_url()
  println("database: " + url)
  let forum = @db.Forum::open(url~) catch {
    err => {
      println("cannot open the database: " + @record.DbError::message(err))
      return
    }
  }
  let state = @server.AppState::new(
    forum~,
    keyring=keyring(rng, env.is_production()),
    clock,
    rng,
    logger,
    assets_root="app/assets",
    secure_cookies=env.is_production(),
    password_cost=if env.is_production() { 12 } else { 4 },
    base_url=base_url(),
    smtp=smtp_config(),
    uploads_dir=uploads_dir(),
  )
  let password_hash = state.hasher().hash(demo_password()) catch {
    err => {
      println("cannot hash the demo password: " + @auth.AuthError::message(err))
      return
    }
  }
  let seeded = forum.seed(
    password_hash~,
    now_micros=clock.now_utc_micros(),
  ) catch {
    err => {
      println("cannot seed the demo data: " + @record.DbError::message(err))
      return
    }
  }
  if seeded {
    println("demo accounts: admin, ruby, moon (password: " + demo_password() + ")")
  }
  let router = @server.router(state) catch {
    err => {
      println("cannot build the routes: " + @core.error_message(err))
      return
    }
  }
  println("routes:")
  for info in router.routes() {
    println("  " + info.verb().to_string() + " " + info.pattern())
  }
  let port = port_from_env()
  println("MoonLite forum listening on http://127.0.0.1:" + port.to_string())
  @http.serve(
    router.to_handler(),
    @http.ServerConfig::new(host="127.0.0.1", port~),
  ) catch {
    err => println("server stopped: " + @core.error_message(err))
  }
}
