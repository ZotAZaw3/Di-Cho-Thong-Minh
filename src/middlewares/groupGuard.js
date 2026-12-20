import { findMembership, listMemberships } from '../repositories/group.repository.js';
import { ApiError } from '../utils/response.js';

/** Header app gửi để chỉ nhóm đang chọn (một người có thể ở nhiều nhóm). */
export const GROUP_HEADER = 'X-Group-Id';

/**
 * API theo nhóm → req.group { id, name, role, timeZone, memberCount }.
 * Nhóm lấy theo header X-Group-Id. Không gửi header: dùng nhóm duy nhất của người dùng; ở nhiều nhóm thì
 * báo lỗi thay vì tự đoán, để không ghi nhầm dữ liệu sang nhóm khác.
 */
export async function requireGroup(req, _res, next) {
  const raw = req.get(GROUP_HEADER)?.trim();
  if (raw) {
    const membership = /^\d{1,15}$/.test(raw) ? await findMembership(req.user.id, Number(raw)) : null;
    if (!membership) throw new ApiError('NO_GROUP', { message: 'Bạn không còn ở nhóm gia đình này, hãy chọn nhóm khác' });
    req.group = membership;
    return next();
  }
  const memberships = await listMemberships(req.user.id);
  if (memberships.length === 0) throw new ApiError('NO_GROUP');
  if (memberships.length > 1) throw new ApiError('GROUP_NOT_SELECTED');
  req.group = memberships[0];
  return next();
}

/** Chỉ trưởng nhóm (dùng sau requireGroup). */
export function requireLeader(req, _res, next) {
  if (req.group?.role !== 'leader') {
    throw new ApiError('FORBIDDEN', { message: 'Chỉ trưởng nhóm được thực hiện thao tác này' });
  }
  next();
}
