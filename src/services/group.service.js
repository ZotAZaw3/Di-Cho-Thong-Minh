import { withTransaction } from '../config/db.js';
import * as groups from '../repositories/group.repository.js';
import * as invitations from '../repositories/invitation.repository.js';
import * as users from '../repositories/user.repository.js';
import { presentMember, presentReceivedInvitation, presentSentInvitation } from '../models/presenters.js';
import { ApiError } from '../utils/response.js';
import { leaveGroup as leaveGroupOf } from './user.service.js';

// Nhóm 3 · Nhóm gia đình. Một người ở được nhiều nhóm; người tạo là trưởng nhóm, người khác vào bằng lời mời.

async function groupView(groupId, db) {
  const group = await groups.findGroupById(groupId, db);
  const members = await groups.listMembers(groupId, db);
  return { group, members: members.map(presentMember) };
}

/** Trưởng nhóm thấy thêm các lời mời đang chờ. */
async function leaderView(groupId, db) {
  const sent = await invitations.listSent(groupId, db);
  return { ...(await groupView(groupId, db)), invitations: sent.map(presentSentInvitation) };
}

export async function createGroup(user, { name }) {
  return withTransaction(async (db) => {
    const group = await groups.insertGroup(name ?? `Gia đình ${user.full_name}`, user.id, db);
    await groups.upsertMember(group.id, user.id, 'leader', db);
    return groupView(group.id, db);
  });
}

/** Trưởng nhóm mời một người. Người đó chỉ vào nhóm sau khi chấp nhận (acceptInvitation). */
export async function inviteMember(user, group, { username }) {
  return withTransaction(async (db) => {
    const target = await users.findUserByLogin(username, db);
    if (!target) throw new ApiError('NOT_FOUND', { message: `Không tìm thấy người dùng "${username}"` });
    await groups.lockActiveGroup(group.id, db);
    if (await groups.findMembership(target.id, group.id, db)) {
      throw new ApiError('ALREADY_IN_GROUP', { message: 'Người này đã ở trong nhóm' });
    }
    if (!(await invitations.insertInvitation(group.id, target.id, user.id, db))) {
      throw new ApiError('CONFLICT', { message: 'Đã mời người này, đang chờ họ trả lời' });
    }
    return leaderView(group.id, db);
  });
}

export async function removeMember(user, group, { username }) {
  return withTransaction(async (db) => {
    const target = await users.findUserByLogin(username, db);
    if (!target) throw new ApiError('NOT_FOUND', { message: `Không tìm thấy người dùng "${username}"` });
    if (target.id === user.id) throw new ApiError('FORBIDDEN', { message: 'Trưởng nhóm không thể tự xóa mình khỏi nhóm', reason: 'self' });
    const removed = await groups.markLeft(group.id, target.id, db);
    if (!removed) throw new ApiError('NOT_FOUND', { message: 'Người này không ở trong nhóm' });
    await groups.reassignOpenWork(group.id, target.id, user.id, db);
    return groupView(group.id, db);
  });
}

/** Thành viên tự rời nhóm (trưởng nhóm rời thì người vào sớm nhất lên thay). */
export async function leaveGroup(user, group) {
  await withTransaction((db) => leaveGroupOf(user.id, group.id, db));
  return null;
}

/** Trưởng nhóm chuyển quyền cho một thành viên khác. */
export async function transferLeader(user, group, { username }) {
  return withTransaction(async (db) => {
    const target = await users.findUserByLogin(username, db);
    if (!target) throw new ApiError('NOT_FOUND', { message: `Không tìm thấy người dùng "${username}"` });
    if (target.id === user.id) throw new ApiError('BAD_REQUEST', { message: 'Bạn đang là trưởng nhóm' });
    if (!(await groups.findMembership(target.id, group.id, db))) throw new ApiError('NOT_FOUND', { message: 'Người này không ở trong nhóm' });
    await groups.setRole(group.id, user.id, 'member', db);
    await groups.setRole(group.id, target.id, 'leader', db);
    return groupView(group.id, db);
  });
}

export const getMembers = (group) => (group.role === 'leader' ? leaderView(group.id) : groupView(group.id));

// ----- Lời mời -----

/** Lời mời đang chờ người dùng trả lời. */
export async function listInvitations(user) {
  const rows = await invitations.listReceived(user.id);
  return { total: rows.length, invitations: rows.map(presentReceivedInvitation) };
}

const GONE = 'Lời mời không còn hiệu lực (đã trả lời hoặc đã bị thu hồi)';

export async function acceptInvitation(user, { invitationId }) {
  return withTransaction(async (db) => {
    const pending = await invitations.findPendingForUser(invitationId, user.id, db);
    // Khóa nhóm trước khi nhận, để nhóm không bị lưu trữ giữa chừng (người cuối cùng vừa rời).
    if (!pending || !(await groups.lockActiveGroup(pending.group_id, db))) throw new ApiError('NOT_FOUND', { message: GONE });
    if (!(await invitations.respond(invitationId, user.id, 'accepted', db))) throw new ApiError('NOT_FOUND', { message: GONE });
    await groups.upsertMember(pending.group_id, user.id, 'member', db);
    return groupView(pending.group_id, db);
  });
}

export async function declineInvitation(user, { invitationId }) {
  if (!(await invitations.respond(invitationId, user.id, 'declined'))) throw new ApiError('NOT_FOUND', { message: GONE });
  return null;
}

/** Trưởng nhóm thu hồi lời mời chưa được trả lời. */
export async function cancelInvitation(group, { invitationId }) {
  if (!(await invitations.cancel(invitationId, group.id))) throw new ApiError('NOT_FOUND', { message: GONE });
  return leaderView(group.id);
}
