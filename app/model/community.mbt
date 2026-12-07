//! Groups, badges and composer drafts.

///|
#derive(Eq, Debug)
pub(all) struct Group {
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
pub fn group_model() -> @repo.ModelDef[Group] {
  @repo.ModelDef::new(
    "groups",
    "id",
    [
      "id",
      "name",
      "slug",
      "color",
      "bio",
      "visibility",
      "member_count",
      "created_at",
    ],
    fn(row) raise @record.DbError {
      if row.length() < 8 {
        raise @record.DecodeFailed(message="groups row has fewer than 8 columns")
      }
      {
        id: int_of(row, 0),
        name: text_of(row, 1),
        slug: text_of(row, 2),
        color: text_of(row, 3),
        bio: text_of(row, 4),
        visibility: int_of(row, 5),
        member_count: int_of(row, 6),
        created_at: int_of(row, 7),
      }
    },
    fn(value) { @record.Int64(value.id) },
    fn(value) {
      [
        ("name", @record.Text(value.name)),
        ("slug", @record.Text(value.slug)),
        ("color", @record.Text(value.color)),
        ("bio", @record.Text(value.bio)),
        ("visibility", @record.Int64(value.visibility)),
        ("member_count", @record.Int64(value.member_count)),
        ("created_at", @record.TimestampUtc(value.created_at)),
      ]
    },
    fn(value) {
      [
        ("name", @record.Text(value.name)),
        ("slug", @record.Text(value.slug)),
        ("color", @record.Text(value.color)),
        ("bio", @record.Text(value.bio)),
        ("visibility", @record.Int64(value.visibility)),
        ("member_count", @record.Int64(value.member_count)),
        ("created_at", @record.TimestampUtc(value.created_at)),
      ]
    },
  )
}

///|
pub let group_slug : @repo.Column[Group, String] = @repo.Column::new(
  "groups",
  "slug",
)

///|
#derive(Eq, Debug)
pub(all) struct GroupMember {
  id : Int64
  group_id : Int64
  user_id : Int64
  created_at : Int64
}

///|
pub fn group_member_model() -> @repo.ModelDef[GroupMember] {
  @repo.ModelDef::new(
    "group_members",
    "id",
    ["id", "group_id", "user_id", "created_at"],
    fn(row) raise @record.DbError {
      if row.length() < 4 {
        raise @record.DecodeFailed(
          message="group_members row has fewer than 4 columns",
        )
      }
      {
        id: int_of(row, 0),
        group_id: int_of(row, 1),
        user_id: int_of(row, 2),
        created_at: int_of(row, 3),
      }
    },
    fn(value) { @record.Int64(value.id) },
    fn(value) {
      [
        ("group_id", @record.Int64(value.group_id)),
        ("user_id", @record.Int64(value.user_id)),
        ("created_at", @record.TimestampUtc(value.created_at)),
      ]
    },
    fn(value) {
      [
        ("group_id", @record.Int64(value.group_id)),
        ("user_id", @record.Int64(value.user_id)),
        ("created_at", @record.TimestampUtc(value.created_at)),
      ]
    },
  )
}

///|
#derive(Eq, Debug)
pub(all) struct Badge {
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
pub fn badge_model() -> @repo.ModelDef[Badge] {
  @repo.ModelDef::new(
    "badges",
    "id",
    [
      "id",
      "name",
      "slug",
      "description",
      "icon",
      "color",
      "badge_type",
      "created_at",
    ],
    fn(row) raise @record.DbError {
      if row.length() < 8 {
        raise @record.DecodeFailed(message="badges row has fewer than 8 columns")
      }
      {
        id: int_of(row, 0),
        name: text_of(row, 1),
        slug: text_of(row, 2),
        description: text_of(row, 3),
        icon: text_of(row, 4),
        color: text_of(row, 5),
        badge_type: int_of(row, 6),
        created_at: int_of(row, 7),
      }
    },
    fn(value) { @record.Int64(value.id) },
    fn(value) {
      [
        ("name", @record.Text(value.name)),
        ("slug", @record.Text(value.slug)),
        ("description", @record.Text(value.description)),
        ("icon", @record.Text(value.icon)),
        ("color", @record.Text(value.color)),
        ("badge_type", @record.Int64(value.badge_type)),
        ("created_at", @record.TimestampUtc(value.created_at)),
      ]
    },
    fn(value) {
      [
        ("name", @record.Text(value.name)),
        ("slug", @record.Text(value.slug)),
        ("description", @record.Text(value.description)),
        ("icon", @record.Text(value.icon)),
        ("color", @record.Text(value.color)),
        ("badge_type", @record.Int64(value.badge_type)),
        ("created_at", @record.TimestampUtc(value.created_at)),
      ]
    },
  )
}

///|
#derive(Eq, Debug)
pub(all) struct UserBadge {
  id : Int64
  badge_id : Int64
  user_id : Int64
  granted_at : Int64
}

///|
pub fn user_badge_model() -> @repo.ModelDef[UserBadge] {
  @repo.ModelDef::new(
    "user_badges",
    "id",
    ["id", "badge_id", "user_id", "granted_at"],
    fn(row) raise @record.DbError {
      if row.length() < 4 {
        raise @record.DecodeFailed(
          message="user_badges row has fewer than 4 columns",
        )
      }
      {
        id: int_of(row, 0),
        badge_id: int_of(row, 1),
        user_id: int_of(row, 2),
        granted_at: int_of(row, 3),
      }
    },
    fn(value) { @record.Int64(value.id) },
    fn(value) {
      [
        ("badge_id", @record.Int64(value.badge_id)),
        ("user_id", @record.Int64(value.user_id)),
        ("granted_at", @record.TimestampUtc(value.granted_at)),
      ]
    },
    fn(value) {
      [
        ("badge_id", @record.Int64(value.badge_id)),
        ("user_id", @record.Int64(value.user_id)),
        ("granted_at", @record.TimestampUtc(value.granted_at)),
      ]
    },
  )
}

///|
#derive(Eq, Debug)
pub(all) struct Draft {
  id : Int64
  user_id : Int64
  draft_key : String
  title : String
  raw : String
  updated_at : Int64
}

///|
pub fn draft_model() -> @repo.ModelDef[Draft] {
  @repo.ModelDef::new(
    "drafts",
    "id",
    ["id", "user_id", "draft_key", "title", "raw", "updated_at"],
    fn(row) raise @record.DbError {
      if row.length() < 6 {
        raise @record.DecodeFailed(message="drafts row has fewer than 6 columns")
      }
      {
        id: int_of(row, 0),
        user_id: int_of(row, 1),
        draft_key: text_of(row, 2),
        title: text_of(row, 3),
        raw: text_of(row, 4),
        updated_at: int_of(row, 5),
      }
    },
    fn(value) { @record.Int64(value.id) },
    fn(value) {
      [
        ("user_id", @record.Int64(value.user_id)),
        ("draft_key", @record.Text(value.draft_key)),
        ("title", @record.Text(value.title)),
        ("raw", @record.Text(value.raw)),
        ("updated_at", @record.TimestampUtc(value.updated_at)),
      ]
    },
    fn(value) {
      [
        ("user_id", @record.Int64(value.user_id)),
        ("draft_key", @record.Text(value.draft_key)),
        ("title", @record.Text(value.title)),
        ("raw", @record.Text(value.raw)),
        ("updated_at", @record.TimestampUtc(value.updated_at)),
      ]
    },
  )
}

//! Associations.

///|
pub fn group_members_users() -> @repo.BelongsTo[GroupMember, User] {
  @repo.belongs_to(
    user_model(),
    foreign_key="user_id",
    owner_key=fn(owner) { @record.Int64(owner.id) },
    child_key=fn(child) { @record.Int64(child.user_id) },
  )
}

///|
pub fn user_groups() -> @repo.ManyToMany[User, Group] {
  @repo.many_to_many(
    group_model(),
    join_table="group_members",
    parent_column="user_id",
    child_column="group_id",
    parent_key=fn(parent) { @record.Int64(parent.id) },
    child_key=fn(child) { @record.Int64(child.id) },
  )
}

///|
pub fn user_badges_many() -> @repo.ManyToMany[User, Badge] {
  @repo.many_to_many(
    badge_model(),
    join_table="user_badges",
    parent_column="user_id",
    child_column="badge_id",
    parent_key=fn(parent) { @record.Int64(parent.id) },
    child_key=fn(child) { @record.Int64(child.id) },
  )
}

///|
#derive(Eq, Debug)
pub(all) struct EmailLog {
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
pub fn email_log_model() -> @repo.ModelDef[EmailLog] {
  @repo.ModelDef::new(
    "email_logs",
    "id",
    [
      "id",
      "user_id",
      "recipient",
      "email_type",
      "subject",
      "body",
      "status",
      "detail",
      "created_at",
    ],
    fn(row) raise @record.DbError {
      if row.length() < 9 {
        raise @record.DecodeFailed(message="email_logs row has fewer than 9 columns")
      }
      {
        id: int_of(row, 0),
        user_id: int_of(row, 1),
        recipient: text_of(row, 2),
        email_type: text_of(row, 3),
        subject: text_of(row, 4),
        body: text_of(row, 5),
        status: text_of(row, 6),
        detail: text_of(row, 7),
        created_at: int_of(row, 8),
      }
    },
    fn(value) { @record.Int64(value.id) },
    fn(value) {
      [
        ("user_id", @record.Int64(value.user_id)),
        ("recipient", @record.Text(value.recipient)),
        ("email_type", @record.Text(value.email_type)),
        ("subject", @record.Text(value.subject)),
        ("body", @record.Text(value.body)),
        ("status", @record.Text(value.status)),
        ("detail", @record.Text(value.detail)),
        ("created_at", @record.TimestampUtc(value.created_at)),
      ]
    },
    fn(value) {
      [
        ("user_id", @record.Int64(value.user_id)),
        ("recipient", @record.Text(value.recipient)),
        ("email_type", @record.Text(value.email_type)),
        ("subject", @record.Text(value.subject)),
        ("body", @record.Text(value.body)),
        ("status", @record.Text(value.status)),
        ("detail", @record.Text(value.detail)),
        ("created_at", @record.TimestampUtc(value.created_at)),
      ]
    },
  )
}

///|
#derive(Eq, Debug)
pub(all) struct Upload {
  id : Int64
  user_id : Int64
  file_name : String
  content_type : String
  byte_size : Int64
  storage_key : String
  created_at : Int64
}

///|
pub fn upload_model() -> @repo.ModelDef[Upload] {
  @repo.ModelDef::new(
    "uploads",
    "id",
    [
      "id",
      "user_id",
      "file_name",
      "content_type",
      "byte_size",
      "storage_key",
      "created_at",
    ],
    fn(row) raise @record.DbError {
      if row.length() < 7 {
        raise @record.DecodeFailed(message="uploads row has fewer than 7 columns")
      }
      {
        id: int_of(row, 0),
        user_id: int_of(row, 1),
        file_name: text_of(row, 2),
        content_type: text_of(row, 3),
        byte_size: int_of(row, 4),
        storage_key: text_of(row, 5),
        created_at: int_of(row, 6),
      }
    },
    fn(value) { @record.Int64(value.id) },
    fn(value) {
      [
        ("user_id", @record.Int64(value.user_id)),
        ("file_name", @record.Text(value.file_name)),
        ("content_type", @record.Text(value.content_type)),
        ("byte_size", @record.Int64(value.byte_size)),
        ("storage_key", @record.Text(value.storage_key)),
        ("created_at", @record.TimestampUtc(value.created_at)),
      ]
    },
    fn(value) {
      [
        ("user_id", @record.Int64(value.user_id)),
        ("file_name", @record.Text(value.file_name)),
        ("content_type", @record.Text(value.content_type)),
        ("byte_size", @record.Int64(value.byte_size)),
        ("storage_key", @record.Text(value.storage_key)),
        ("created_at", @record.TimestampUtc(value.created_at)),
      ]
    },
  )
}

///|
#derive(Eq, Debug)
pub(all) struct StaffLog {
  id : Int64
  actor_id : Int64
  action : String
  target_type : String
  target_id : Int64
  details : String
  created_at : Int64
}

///|
pub fn staff_log_model() -> @repo.ModelDef[StaffLog] {
  @repo.ModelDef::new(
    "staff_logs",
    "id",
    [
      "id",
      "actor_id",
      "action",
      "target_type",
      "target_id",
      "details",
      "created_at",
    ],
    fn(row) raise @record.DbError {
      if row.length() < 7 {
        raise @record.DecodeFailed(message="staff_logs row has fewer than 7 columns")
      }
      {
        id: int_of(row, 0),
        actor_id: int_of(row, 1),
        action: text_of(row, 2),
        target_type: text_of(row, 3),
        target_id: int_of(row, 4),
        details: text_of(row, 5),
        created_at: int_of(row, 6),
      }
    },
    fn(value) { @record.Int64(value.id) },
    fn(value) {
      [
        ("actor_id", @record.Int64(value.actor_id)),
        ("action", @record.Text(value.action)),
        ("target_type", @record.Text(value.target_type)),
        ("target_id", @record.Int64(value.target_id)),
        ("details", @record.Text(value.details)),
        ("created_at", @record.TimestampUtc(value.created_at)),
      ]
    },
    fn(value) {
      [
        ("actor_id", @record.Int64(value.actor_id)),
        ("action", @record.Text(value.action)),
        ("target_type", @record.Text(value.target_type)),
        ("target_id", @record.Int64(value.target_id)),
        ("details", @record.Text(value.details)),
        ("created_at", @record.TimestampUtc(value.created_at)),
      ]
    },
  )
}

///|
#derive(Eq, Debug)
pub(all) struct PostRevision {
  id : Int64
  post_id : Int64
  user_id : Int64
  raw : String
  cooked : String
  version : Int64
  created_at : Int64
}

///|
pub fn post_revision_model() -> @repo.ModelDef[PostRevision] {
  @repo.ModelDef::new(
    "post_revisions",
    "id",
    ["id", "post_id", "user_id", "raw", "cooked", "version", "created_at"],
    fn(row) raise @record.DbError {
      if row.length() < 7 {
        raise @record.DecodeFailed(
          message="post_revisions row has fewer than 7 columns",
        )
      }
      {
        id: int_of(row, 0),
        post_id: int_of(row, 1),
        user_id: int_of(row, 2),
        raw: text_of(row, 3),
        cooked: text_of(row, 4),
        version: int_of(row, 5),
        created_at: int_of(row, 6),
      }
    },
    fn(value) { @record.Int64(value.id) },
    fn(value) {
      [
        ("post_id", @record.Int64(value.post_id)),
        ("user_id", @record.Int64(value.user_id)),
        ("raw", @record.Text(value.raw)),
        ("cooked", @record.Text(value.cooked)),
        ("version", @record.Int64(value.version)),
        ("created_at", @record.TimestampUtc(value.created_at)),
      ]
    },
    fn(value) {
      [
        ("post_id", @record.Int64(value.post_id)),
        ("user_id", @record.Int64(value.user_id)),
        ("raw", @record.Text(value.raw)),
        ("cooked", @record.Text(value.cooked)),
        ("version", @record.Int64(value.version)),
        ("created_at", @record.TimestampUtc(value.created_at)),
      ]
    },
  )
}

///|
#derive(Eq, Debug)
pub(all) struct MutedUser {
  id : Int64
  user_id : Int64
  muted_user_id : Int64
  created_at : Int64
}

///|
pub fn muted_user_model() -> @repo.ModelDef[MutedUser] {
  @repo.ModelDef::new(
    "muted_users",
    "id",
    ["id", "user_id", "muted_user_id", "created_at"],
    fn(row) raise @record.DbError {
      if row.length() < 4 {
        raise @record.DecodeFailed(
          message="muted_users row has fewer than 4 columns",
        )
      }
      {
        id: int_of(row, 0),
        user_id: int_of(row, 1),
        muted_user_id: int_of(row, 2),
        created_at: int_of(row, 3),
      }
    },
    fn(value) { @record.Int64(value.id) },
    fn(value) {
      [
        ("user_id", @record.Int64(value.user_id)),
        ("muted_user_id", @record.Int64(value.muted_user_id)),
        ("created_at", @record.TimestampUtc(value.created_at)),
      ]
    },
    fn(value) {
      [
        ("user_id", @record.Int64(value.user_id)),
        ("muted_user_id", @record.Int64(value.muted_user_id)),
        ("created_at", @record.TimestampUtc(value.created_at)),
      ]
    },
  )
}

///|
#derive(Eq, Debug)
pub(all) struct Invite {
  id : Int64
  code : String
  created_by : Int64
  email : String
  uses_left : Int64
  created_at : Int64
}

///|
pub fn invite_model() -> @repo.ModelDef[Invite] {
  @repo.ModelDef::new(
    "invites",
    "id",
    ["id", "code", "created_by", "email", "uses_left", "created_at"],
    fn(row) raise @record.DbError {
      if row.length() < 6 {
        raise @record.DecodeFailed(message="invites row has fewer than 6 columns")
      }
      {
        id: int_of(row, 0),
        code: text_of(row, 1),
        created_by: int_of(row, 2),
        email: text_of(row, 3),
        uses_left: int_of(row, 4),
        created_at: int_of(row, 5),
      }
    },
    fn(value) { @record.Int64(value.id) },
    fn(value) {
      [
        ("code", @record.Text(value.code)),
        ("created_by", @record.Int64(value.created_by)),
        ("email", @record.Text(value.email)),
        ("uses_left", @record.Int64(value.uses_left)),
        ("created_at", @record.TimestampUtc(value.created_at)),
      ]
    },
    fn(value) {
      [
        ("code", @record.Text(value.code)),
        ("created_by", @record.Int64(value.created_by)),
        ("email", @record.Text(value.email)),
        ("uses_left", @record.Int64(value.uses_left)),
        ("created_at", @record.TimestampUtc(value.created_at)),
      ]
    },
  )
}

///|
#derive(Eq, Debug)
pub(all) struct ApiKey {
  id : Int64
  key_hash : String
  prefix : String
  user_id : Int64
  name : String
  scopes : String
  created_at : Int64
  last_used_at : Int64
  revoked : Bool
}

///|
pub fn api_key_model() -> @repo.ModelDef[ApiKey] {
  @repo.ModelDef::new(
    "api_keys",
    "id",
    [
      "id",
      "key_hash",
      "prefix",
      "user_id",
      "name",
      "scopes",
      "created_at",
      "last_used_at",
      "revoked",
    ],
    fn(row) raise @record.DbError {
      if row.length() < 9 {
        raise @record.DecodeFailed(
          message="api_keys row has fewer than 9 columns",
        )
      }
      {
        id: int_of(row, 0),
        key_hash: text_of(row, 1),
        prefix: text_of(row, 2),
        user_id: int_of(row, 3),
        name: text_of(row, 4),
        scopes: text_of(row, 5),
        created_at: int_of(row, 6),
        last_used_at: int_of(row, 7),
        revoked: bool_of(row, 8),
      }
    },
    fn(value) { @record.Int64(value.id) },
    fn(value) {
      [
        ("key_hash", @record.Text(value.key_hash)),
        ("prefix", @record.Text(value.prefix)),
        ("user_id", @record.Int64(value.user_id)),
        ("name", @record.Text(value.name)),
        ("scopes", @record.Text(value.scopes)),
        ("created_at", @record.TimestampUtc(value.created_at)),
        ("last_used_at", @record.TimestampUtc(value.last_used_at)),
        ("revoked", @record.Bool(value.revoked)),
      ]
    },
    fn(value) {
      [
        ("key_hash", @record.Text(value.key_hash)),
        ("prefix", @record.Text(value.prefix)),
        ("user_id", @record.Int64(value.user_id)),
        ("name", @record.Text(value.name)),
        ("scopes", @record.Text(value.scopes)),
        ("created_at", @record.TimestampUtc(value.created_at)),
        ("last_used_at", @record.TimestampUtc(value.last_used_at)),
        ("revoked", @record.Bool(value.revoked)),
      ]
    },
  )
}

///|
#derive(Eq, Debug)
pub(all) struct CategoryGroup {
  id : Int64
  category_id : Int64
  group_id : Int64
  permission : String
}

///|
pub fn category_group_model() -> @repo.ModelDef[CategoryGroup] {
  @repo.ModelDef::new(
    "category_groups",
    "id",
    ["id", "category_id", "group_id", "permission"],
    fn(row) raise @record.DbError {
      if row.length() < 4 {
        raise @record.DecodeFailed(
          message="category_groups row has fewer than 4 columns",
        )
      }
      {
        id: int_of(row, 0),
        category_id: int_of(row, 1),
        group_id: int_of(row, 2),
        permission: text_of(row, 3),
      }
    },
    fn(value) { @record.Int64(value.id) },
    fn(value) {
      [
        ("category_id", @record.Int64(value.category_id)),
        ("group_id", @record.Int64(value.group_id)),
        ("permission", @record.Text(value.permission)),
      ]
    },
    fn(value) {
      [
        ("category_id", @record.Int64(value.category_id)),
        ("group_id", @record.Int64(value.group_id)),
        ("permission", @record.Text(value.permission)),
      ]
    },
  )
}

///|
#derive(Eq, Debug)
pub(all) struct EmailToken {
  id : Int64
  user_id : Int64
  token : String
  kind : String
  expires_at : Int64
  used_at : Int64
  created_at : Int64
}

///|
pub fn email_token_model() -> @repo.ModelDef[EmailToken] {
  @repo.ModelDef::new(
    "email_tokens",
    "id",
    ["id", "user_id", "token", "kind", "expires_at", "used_at", "created_at"],
    fn(row) raise @record.DbError {
      if row.length() < 7 {
        raise @record.DecodeFailed(message="email_tokens row has fewer than 7 columns")
      }
      {
        id: int_of(row, 0),
        user_id: int_of(row, 1),
        token: text_of(row, 2),
        kind: text_of(row, 3),
        expires_at: int_of(row, 4),
        used_at: int_of(row, 5),
        created_at: int_of(row, 6),
      }
    },
    fn(value) { @record.Int64(value.id) },
    fn(value) {
      [
        ("user_id", @record.Int64(value.user_id)),
        ("token", @record.Text(value.token)),
        ("kind", @record.Text(value.kind)),
        ("expires_at", @record.TimestampUtc(value.expires_at)),
        ("used_at", @record.TimestampUtc(value.used_at)),
        ("created_at", @record.TimestampUtc(value.created_at)),
      ]
    },
    fn(value) {
      [
        ("user_id", @record.Int64(value.user_id)),
        ("token", @record.Text(value.token)),
        ("kind", @record.Text(value.kind)),
        ("expires_at", @record.TimestampUtc(value.expires_at)),
        ("used_at", @record.TimestampUtc(value.used_at)),
      ]
    },
  )
}

///|
#derive(Eq, Debug)
pub(all) struct CategoryModerator {
  id : Int64
  category_id : Int64
  user_id : Int64
}

///|
pub fn category_moderator_model() -> @repo.ModelDef[CategoryModerator] {
  @repo.ModelDef::new(
    "category_moderators",
    "id",
    ["id", "category_id", "user_id"],
    fn(row) raise @record.DbError {
      if row.length() < 3 {
        raise @record.DecodeFailed(
          message="category_moderators row has fewer than 3 columns",
        )
      }
      {
        id: int_of(row, 0),
        category_id: int_of(row, 1),
        user_id: int_of(row, 2),
      }
    },
    fn(value) { @record.Int64(value.id) },
    fn(value) {
      [
        ("category_id", @record.Int64(value.category_id)),
        ("user_id", @record.Int64(value.user_id)),
      ]
    },
    fn(value) {
      [
        ("category_id", @record.Int64(value.category_id)),
        ("user_id", @record.Int64(value.user_id)),
      ]
    },
  )
}
