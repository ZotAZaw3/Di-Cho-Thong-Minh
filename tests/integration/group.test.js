import { describe, it, expect } from 'vitest';
import { hasDb, call, newUser, newFamily, joinGroup } from '../helpers.js';

describe.skipIf(!hasDb)('Nhóm 3 · Nhóm gia đình', () => {
  it('tạo nhóm: người tạo là trưởng nhóm; tạo được nhiều nhóm', async () => {
    const u = await newUser();
    const res = await call('post', '/user/group/', u.token).send({ name: 'Nhà mình' });
    expect(res.status).toBe(201);
    expect(res.body.data.group.name).toBe('Nhà mình');
    expect(res.body.data.members).toEqual([expect.objectContaining({ id: u.id, role: 'leader' })]);
    expect((await call('post', '/user/group/', u.token).send({ name: 'Nhà ngoại' })).status).toBe(201);
    const me = (await call('get', '/user/', u.token)).body.data;
    expect(me.groups.map((g) => [g.name, g.role, g.memberCount])).toEqual([['Nhà mình', 'leader', 1], ['Nhà ngoại', 'leader', 1]]);
  });

  it('chưa có nhóm thì API theo nhóm trả NO_GROUP', async () => {
    const u = await newUser();
    expect((await call('get', '/fridge/', u.token)).body.code).toBe('00225');
    expect((await call('get', '/user/group/', u.token)).body.code).toBe('00096');
  });

  it('mời, xem, xóa thành viên theo username; chỉ trưởng nhóm được mời/xóa', async () => {
    const { leader, members: [m1], groupId } = await newFamily(1);
    const outsider = await newUser();

    const list = await call('get', '/user/group/', m1.token);
    expect(list.body.data.members.map((m) => m.role)).toEqual(['leader', 'member']);

    expect((await call('post', '/user/group/add/', m1.token).send({ username: outsider.username })).body.code).toBe('00101');
    expect((await call('post', '/user/group/add/', leader.token).send({ username: 'khong-ton-tai' })).body.code).toBe('00099');
    expect((await call('post', '/user/group/add/', leader.token).send({ username: m1.username })).body.code).toBe('00099');

    await joinGroup(leader, groupId, outsider);
    expect((await call('get', '/user/group/', leader.token)).body.data.members).toHaveLength(3);

    expect((await call('delete', '/user/group/', leader.token).send({ username: leader.username })).body.code).toBe('00017');
    const del = await call('delete', '/user/group/', leader.token).send({ username: outsider.username });
    expect(del.body.data.members).toHaveLength(2);
    expect((await call('get', '/fridge/', outsider.token)).body.code).toBe('00225');
  });

  it('trưởng nhóm xóa tài khoản thì thành viên lên làm trưởng nhóm', async () => {
    const { leader, members: [m1] } = await newFamily(1);
    await call('delete', '/user/', leader.token).expect(200);
    const res = await call('get', '/user/group/', m1.token);
    expect(res.body.data.members).toEqual([expect.objectContaining({ id: m1.id, role: 'leader' })]);
  });
});

describe.skipIf(!hasDb)('Lời mời vào nhóm', () => {
  const invite = (leader, who, groupId) => call('post', '/user/group/add/', leader.token, groupId).send({ username: who });
  const received = async (u) => (await call('get', '/user/invitation/', u.token)).body.data.invitations;
  const answer = (u, action, invitationId) => call('post', `/user/invitation/${action}/`, u.token).send({ invitationId });

  it('mời xong chưa vào nhóm; chấp nhận thì vào', async () => {
    const { leader, groupId } = await newFamily();
    const u = await newUser({ name: 'Khách' });
    // Mời bằng email cũng được.
    const sent = await invite(leader, u.email);
    expect(sent.body.code).toBe('00102');
    expect(sent.body.data.members).toHaveLength(1);
    expect(sent.body.data.invitations).toEqual([expect.objectContaining({ user: expect.objectContaining({ id: u.id }) })]);
    expect((await call('get', '/fridge/', u.token)).body.code).toBe('00225');

    expect((await invite(leader, u.username)).body.code).toBe('00909');

    const [inv] = await received(u);
    expect(inv).toMatchObject({ group: { id: groupId, memberCount: 1 }, invitedBy: { name: 'Trưởng nhóm' } });
    expect((await answer(u, 'accept', inv.id)).status).toBe(200);
    expect((await call('get', '/user/', u.token)).body.data.group).toMatchObject({ id: groupId, role: 'member' });
    expect(await received(u)).toEqual([]);
    expect((await answer(u, 'accept', inv.id)).status).toBe(404);
    expect((await call('get', '/user/group/', leader.token)).body.data.invitations).toEqual([]);
  });

  it('từ chối thì không vào; mời lại được', async () => {
    const { leader } = await newFamily();
    const u = await newUser();
    await invite(leader, u.username);
    const [inv] = await received(u);
    expect((await answer(u, 'decline', inv.id)).status).toBe(200);
    expect((await answer(u, 'accept', inv.id)).status).toBe(404);
    expect((await call('get', '/user/', u.token)).body.data.groups).toEqual([]);
    expect((await invite(leader, u.username)).status).toBe(200);
  });

  it('không trả lời thay người khác; chỉ trưởng nhóm của nhóm đó thu hồi được', async () => {
    const { leader, members: [m1] } = await newFamily(1);
    const other = await newFamily();
    const u = await newUser();
    await invite(leader, u.username);
    const [inv] = await received(u);
    expect((await answer(m1, 'accept', inv.id)).status).toBe(404);
    expect((await answer(m1, 'decline', inv.id)).status).toBe(404);

    const cancel = (who) => call('delete', '/user/group/invitation/', who.token).send({ invitationId: inv.id });
    expect((await cancel(m1)).status).toBe(403);
    expect((await cancel(other.leader)).status).toBe(404);
    expect((await cancel(leader)).body.data.invitations).toEqual([]);
    expect(await received(u)).toEqual([]);
    expect((await answer(u, 'accept', inv.id)).status).toBe(404);
    // Thành viên thường không thấy danh sách lời mời đã gửi.
    expect((await call('get', '/user/group/', m1.token)).body.data.invitations).toBeUndefined();
  });

  it('nhóm đã lưu trữ thì lời mời mất hiệu lực', async () => {
    const { leader } = await newFamily();
    const u = await newUser();
    await invite(leader, u.username);
    const [inv] = await received(u);
    await call('post', '/user/group/leave/', leader.token).expect(200);
    expect(await received(u)).toEqual([]);
    expect((await answer(u, 'accept', inv.id)).status).toBe(404);
  });
});

describe.skipIf(!hasDb)('Một người ở nhiều nhóm', () => {
  it('dữ liệu và vai trò theo nhóm đang chọn; rời một nhóm không ảnh hưởng nhóm kia', async () => {
    const a = await newFamily();
    const b = await newFamily();
    const u = a.leader;
    await joinGroup(b.leader, b.groupId, u);

    // Chưa chọn nhóm: không tự đoán.
    expect((await call('get', '/fridge/', u.token)).body.code).toBe('00911');
    const add = (g) => call('post', '/fridge/', u.token, g).send({ foodName: 'Cam', quantity: 1, useWithin: 5 });
    expect((await add(b.groupId)).status).toBe(201);
    const fridge = async (g) => (await call('get', '/fridge/', u.token, g)).body.data;
    expect(await fridge(a.groupId)).toHaveLength(0);
    expect(await fridge(b.groupId)).toHaveLength(1);

    // Trưởng nhóm ở A nhưng chỉ là thành viên ở B.
    const guest = await newUser();
    const invite = (g) => call('post', '/user/group/add/', u.token, g).send({ username: guest.username });
    expect((await invite(b.groupId)).body.code).toBe('00101');
    expect((await invite(a.groupId)).status).toBe(200);

    // Nhóm không thuộc về mình, hoặc header sai.
    const c = await newFamily();
    expect((await call('get', '/fridge/', u.token, c.groupId)).body.code).toBe('00225');
    expect((await call('get', '/fridge/', u.token, 'abc')).body.code).toBe('00225');

    await call('post', '/user/group/leave/', u.token, b.groupId).expect(200);
    expect((await call('get', '/user/', u.token)).body.data.groups.map((g) => g.id)).toEqual([a.groupId]);
    expect((await call('get', '/fridge/', u.token, b.groupId)).body.code).toBe('00225');
  });

  it('xóa tài khoản thì rời mọi nhóm và hủy lời mời đang chờ', async () => {
    const a = await newFamily(1);
    const b = await newFamily();
    const c = await newFamily();
    const u = a.leader;
    await joinGroup(b.leader, b.groupId, u);
    await call('post', '/user/group/add/', c.leader.token).send({ username: u.username });

    await call('delete', '/user/', u.token).expect(200);
    const members = async (who) => (await call('get', '/user/group/', who.token)).body.data;
    expect((await members(a.members[0])).members).toEqual([expect.objectContaining({ id: a.members[0].id, role: 'leader' })]);
    expect((await members(b.leader)).members).toHaveLength(1);
    expect((await members(c.leader)).invitations).toEqual([]);
  });
});
