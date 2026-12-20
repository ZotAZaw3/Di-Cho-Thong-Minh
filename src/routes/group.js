import { Router } from 'express';
import { requireAuth } from '../middlewares/auth.js';
import { requireGroup, requireLeader } from '../middlewares/groupGuard.js';
import { validate } from '../middlewares/validate.js';
import * as s from '../models/user.schema.js';
import * as c from '../controllers/group.controller.js';

// Nhóm 3 (Nhóm gia đình) · BE1 (Long) · T04.2
export const groupRouter = Router();

groupRouter.post('/user/group', requireAuth, validate(s.createGroup), c.createGroup);
groupRouter.post('/user/group/add', requireAuth, requireGroup, requireLeader, validate(s.memberRef), c.inviteMember);
groupRouter.delete('/user/group', requireAuth, requireGroup, requireLeader, validate(s.memberRef, 'input'), c.removeMember);
groupRouter.get('/user/group', requireAuth, requireGroup, c.getMembers);
groupRouter.post('/user/group/leave', requireAuth, requireGroup, c.leaveGroup);
groupRouter.put('/user/group/leader', requireAuth, requireGroup, requireLeader, validate(s.memberRef), c.transferLeader);

// Lời mời vào nhóm: người được mời xem và trả lời; trưởng nhóm thu hồi.
groupRouter.get('/user/invitation', requireAuth, c.listInvitations);
groupRouter.post('/user/invitation/accept', requireAuth, validate(s.invitationRef), c.acceptInvitation);
groupRouter.post('/user/invitation/decline', requireAuth, validate(s.invitationRef), c.declineInvitation);
groupRouter.delete('/user/group/invitation', requireAuth, requireGroup, requireLeader, validate(s.invitationRef, 'input'), c.cancelInvitation);
