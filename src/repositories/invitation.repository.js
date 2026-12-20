import { query, queryOne } from '../config/db.js';

/** Tạo lời mời; đã có lời mời đang chờ của nhóm này cho người đó thì trả null. */
export const insertInvitation = (groupId, userId, invitedBy, db) =>
  queryOne(
    `INSERT INTO group_invitations (group_id, user_id, invited_by) VALUES ($1, $2, $3)
     ON CONFLICT (group_id, user_id) WHERE status = 'pending' DO NOTHING RETURNING *`,
    [groupId, userId, invitedBy],
    db,
  );

/** Lời mời đang chờ người dùng trả lời. */
export const listReceived = (userId, db) =>
  query(
    `SELECT i.id, i.created_at, g.id AS group_id, g.name AS group_name,
       u.full_name AS inviter_name, u.username AS inviter_username,
       (SELECT count(*)::int FROM group_members m WHERE m.group_id = g.id AND m.left_at IS NULL) AS member_count
     FROM group_invitations i
     JOIN family_groups g ON g.id = i.group_id AND g.archived_at IS NULL
     JOIN users u ON u.id = i.invited_by
     WHERE i.user_id = $1 AND i.status = 'pending'
     ORDER BY i.created_at DESC, i.id DESC`,
    [userId],
    db,
  );

/** Lời mời nhóm đã gửi, chưa được trả lời. */
export const listSent = (groupId, db) =>
  query(
    `SELECT i.id, i.created_at, u.id AS user_id, u.full_name, u.username, u.email, u.avatar_url
     FROM group_invitations i JOIN users u ON u.id = i.user_id
     WHERE i.group_id = $1 AND i.status = 'pending'
     ORDER BY i.created_at DESC, i.id DESC`,
    [groupId],
    db,
  );

export const findPendingForUser = (id, userId, db) =>
  queryOne(`SELECT * FROM group_invitations WHERE id = $1 AND user_id = $2 AND status = 'pending'`, [id, userId], db);

/** Người được mời trả lời. Trả null nếu lời mời không còn chờ (đã trả lời, bị thu hồi) hoặc không phải của họ. */
export const respond = (id, userId, status, db) =>
  queryOne(
    `UPDATE group_invitations SET status = $3, responded_at = now()
     WHERE id = $1 AND user_id = $2 AND status = 'pending' RETURNING *`,
    [id, userId, status],
    db,
  );

/** Trưởng nhóm thu hồi lời mời đã gửi. */
export const cancel = (id, groupId, db) =>
  queryOne(
    `UPDATE group_invitations SET status = 'cancelled', responded_at = now()
     WHERE id = $1 AND group_id = $2 AND status = 'pending' RETURNING *`,
    [id, groupId],
    db,
  );

export const cancelAllOfUser = (userId, db) =>
  query(
    `UPDATE group_invitations SET status = 'cancelled', responded_at = now() WHERE user_id = $1 AND status = 'pending'`,
    [userId],
    db,
  );

export const cancelAllOfGroup = (groupId, db) =>
  query(
    `UPDATE group_invitations SET status = 'cancelled', responded_at = now() WHERE group_id = $1 AND status = 'pending'`,
    [groupId],
    db,
  );
