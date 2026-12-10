//! Image uploads for the composer. Files live under the configured uploads
//! directory and are served back with a long lived immutable cache header.

///|
fn upload_extension(name : String, content_type : String) -> String {
  let lower = name.to_lower()
  for extension in ["png", "jpg", "jpeg", "gif", "webp"] {
    if lower.has_suffix("." + extension) {
      return extension
    }
  }
  match content_type {
    "image/png" => "png"
    "image/jpeg" => "jpg"
    "image/gif" => "gif"
    "image/webp" => "webp"
    _ => "bin"
  }
}

///|
fn multipart_boundary(content_type : String) -> String? {
  for part in content_type.split(";") {
    let value = part.trim()
    if value.has_prefix("boundary=") {
      let raw = value[9:].to_owned()
      if raw.has_prefix("\"") && raw.has_suffix("\"") {
        return Some(raw[1:raw.length() - 1].to_owned())
      }
      return Some(raw)
    }
  }
  None
}

///|
fn basename(name : String) -> String {
  let mut value = name.replace_all(old="\\", new="/")
  match value.rev_find("/") {
    Some(index) => value = value[index.to_int() + 1:].to_owned()
    None => ()
  }
  if value.is_empty() {
    value = "image"
  }
  value
}

///|
pub async fn parse_and_store_upload_image(
  state : AppState,
  user : @gen.User,
  req : @http.Request,
) -> (Int64, String, String, Int64) raise @controller.ControllerError {
  let content_type = req.header("content-type").unwrap_or("")
  if !content_type.has_prefix("multipart/form-data") {
    raise @controller.InvalidParam(field="file", message=t_req_key(req, @gen.I18nKey::ServerErrorMultipartRequired))
  }
  let boundary = match multipart_boundary(content_type) {
    Some(value) => value
    None => raise @controller.InvalidParam(field="file", message=t_req_key(req, @gen.I18nKey::ServerErrorMissingBoundary))
  }
  let body = req.body().to_bytes() catch {
    err => raise @controller.InvalidParam(field="file", message=@http.HttpError::message(err))
  }
  let form = @http.parse_multipart(body, boundary) catch {
    err => raise @controller.InvalidParam(field="file", message=@http.HttpError::message(err))
  }
  let files = form.files()
  let file = match files {
    [first, ..] => first
    [] => raise @controller.InvalidParam(field="file", message=t_req_key(req, @gen.I18nKey::ServerErrorNoFileUploaded))
  }
  let allowed = ["image/png", "image/jpeg", "image/gif", "image/webp"]
  let media_type = file.content_type().to_lower()
  if !allowed.contains(media_type) {
    raise @controller.InvalidParam(field="file", message=t_req_key(req, @gen.I18nKey::ServerErrorInvalidImageType))
  }
  let settings = load_site_settings(state)
  let limit_bytes = settings.max_upload_kb * 1024L
  if file.size().to_int64() > limit_bytes {
    raise @controller.InvalidParam(
      field="file",
      message=t_args_req_key(
        req,
        @gen.I18nKey::ServerErrorUploadTooLargeKb,
        Map([("kb", settings.max_upload_kb.to_string())]),
      ),
    )
  }
  let file_name = basename(file.file_name())
  let extension = upload_extension(file_name, media_type)
  let random = state.rng().fill_bytes(12) catch {
    err => raise @controller.Conflict(@core.error_message(err))
  }
  let key = @security.hex_encode(random) + "." + extension
  let directory = state.uploads_dir()
  @fs.mkdir(directory, recursive=true, allow_exist=true) catch {
    err => raise @controller.Conflict(@core.error_message(err))
  }
  let path = @core.join_path(directory, key)
  @fs.write_file(path, file.data()) catch {
    err => raise @controller.Conflict(@core.error_message(err))
  }
  let row : @gen.Upload = {
    id: 0L,
    user_id: user.id,
    file_name,
    content_type: media_type,
    byte_size: file.size().to_int64(),
    storage_key: key,
    created_at: state.now_micros(),
  }
  let inserted = state.repo().insert(@gen.upload_model(), row) catch {
    err => raise @controller.Conflict(@record.DbError::message(err))
  }
  let id = match inserted {
    Some(value) => value
    None => raise @controller.Conflict("could not record the upload")
  }
  (id, row.file_name, media_type, row.byte_size)
}

///|
pub fn upload_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let (id, file_name, media_type, byte_size) = parse_and_store_upload_image(
      state,
      user,
      ctx.request(),
    )
    let url = "/uploads/" + id.to_string()
    ctx.json_response(
      @http.Status::created(),
      Json::object(Map([
        ("id", Json::number(id.to_double())),
        ("url", Json::string(url)),
        ("name", Json::string(file_name)),
        ("content_type", Json::string(media_type)),
        ("byte_size", Json::number(byte_size.to_double())),
        ("markdown", Json::string("![" + file_name + "](" + url + ")")),
      ])),
    )
  }
}

///|
pub fn serve_upload_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let id = ctx.param_int("id") catch {
      _ => raise @controller.NotFound(resource="upload")
    }
    let upload = match state.repo().find(@gen.upload_model(), id.to_int64()) {
      Some(value) => value
      None => raise @controller.NotFound(resource="upload")
    }
    let path = @core.join_path(state.uploads_dir(), upload.storage_key)
    let data = @fs.read_file(path) catch {
      _ => raise @controller.NotFound(resource="upload")
    }
    let response = @http.Response::new(@http.Status::ok())
    ignore(response.set_body(@http.Body::from_bytes(data.binary())))
    ignore(response.set_header("content-type", upload.content_type))
    ignore(
      response.set_header("cache-control", "public, max-age=31536000, immutable"),
    )
    ignore(response.set_header("x-content-type-options", "nosniff"))
    ignore(
      response.set_header(
        "content-disposition",
        "inline; filename=\"" + upload.file_name.replace_all(old="\"", new="") + "\"",
      ),
    )
    ctx.finish(response)
  }
}
