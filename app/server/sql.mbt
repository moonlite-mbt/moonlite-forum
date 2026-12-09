//! Helpers for the hand written SQL shared by both supported dialects.

///|
/// Runs an INSERT and returns the generated primary key. PostgreSQL reports it
/// through `RETURNING`; SQLite exposes it as the rowid of the last insert.
async fn insert_row_id(
  conn : &@record.AsyncConnection,
  dialect : @record.Dialect,
  sql : String,
  params : Array[@record.SqlValue],
) -> Int64 raise @record.DbError {
  if dialect == @record.Postgres {
    let result = conn.query(sql + " RETURNING id", params)
    match result.rows() {
      [row, ..] =>
        match row {
          [first, ..] => first.as_int().unwrap_or(0L)
          [] => 0L
        }
      [] => 0L
    }
  } else {
    conn.execute(sql, params).last_insert_id().unwrap_or(0L)
  }
}
