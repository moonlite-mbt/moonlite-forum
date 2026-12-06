//! Image uploads: multipart parsing, storage and immutable serving.

///|
fn multipart_body(boundary : String, filename : String, media_type : String, content : String) -> Bytes {
  @utf8.encode(
    "--" + boundary + "\r\n" +
    "Content-Disposition: form-data; name=\"file\"; filename=\"" + filename + "\"\r\n" +
    "Content-Type: " + media_type + "\r\n\r\n" +
    content + "\r\n" +
    "--" + boundary + "--\r\n",
  )
}

///|
async test "images upload, serve and embed in markdown" {
  let fixture = open_fixture(".test_tmp/uploads")
  let client = fixture.client
  ignore(login(client, "admin", demo_password))
  let token = csrf_from(client, "/t/new")
  let boundary = "forumupload"
  let uploaded = client.request(
    @http.Method::Post,
    "/uploads",
    body=@http.Body::from_bytes(
      multipart_body(boundary, "pixel.png", "image/png", "fake-png-bytes"),
    ),
    headers=[
      ("content-type", "multipart/form-data; boundary=" + boundary),
      ("x-csrf-token", token),
    ],
  )
  ignore(uploaded.assert_status(201))
  let payload = uploaded.text()
  if !payload.contains("\"url\":\"/uploads/") ||
    !payload.contains("\"markdown\":\"![pixel.png](/uploads/") {
    fail("the upload response must expose the url and markdown: " + payload)
  }
  let id = match extract_after(payload, "\"url\":\"/uploads/") {
    Some(value) => value
    None => abort("missing upload id")
  }
  let served = client.get("/uploads/" + id).assert_status(200)
  if served.header("content-type") != Some("image/png") {
    fail("the upload must serve its media type")
  }
  if !served.text().contains("fake-png-bytes") {
    fail("the upload must serve the stored bytes")
  }
  let rows = fixture.state.repo().all(@model.upload_model()) catch {
    err => abort("uploads: " + @record.DbError::message(err))
  }
  if rows.length() != 1 || rows[0].byte_size <= 0L {
    fail("the upload row must be recorded")
  }
  let preview = client.post_form("/preview", [
    ("raw", "![pixel.png](/uploads/" + id + ")"),
    ("_csrf", token),
  ])
  ignore(preview.assert_status(200).assert_text_contains("<img"))
  // Only images are accepted.
  let rejected = client.request(
    @http.Method::Post,
    "/uploads",
    body=@http.Body::from_bytes(
      multipart_body(boundary, "notes.txt", "text/plain", "hello"),
    ),
    headers=[
      ("content-type", "multipart/form-data; boundary=" + boundary),
      ("x-csrf-token", token),
    ],
  )
  ignore(rejected.assert_status(400))
  // Anonymous clients need a session.
  let router = @server.router(fixture.state) catch {
    err => abort("router: " + @core.error_message(err))
  }
  let anonymous = @test.TestClient::new(router.to_handler())
  ignore(anonymous.get("/uploads/" + id).assert_status(200))
}
