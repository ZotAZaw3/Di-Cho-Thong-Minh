import { send } from '../utils/response.js';
import * as groupService from '../services/group.service.js';

// Nhóm 3.
export const createGroup = async (req, res) => send(res, 'CREATED', await groupService.createGroup(req.user, req.valid));
export const inviteMember = async (req, res) => send(res, 'OK', await groupService.inviteMember(req.user, req.group, req.valid));
export const removeMember = async (req, res) => send(res, 'OK', await groupService.removeMember(req.user, req.group, req.valid));
export const getMembers = async (req, res) => send(res, 'OK', await groupService.getMembers(req.group));
export const leaveGroup = async (req, res) => send(res, 'OK', await groupService.leaveGroup(req.user, req.group));
export const transferLeader = async (req, res) => send(res, 'OK', await groupService.transferLeader(req.user, req.group, req.valid));

// Lời mời vào nhóm (#69–72).
export const listInvitations = async (req, res) => send(res, 'OK', await groupService.listInvitations(req.user));
export const acceptInvitation = async (req, res) => send(res, 'OK', await groupService.acceptInvitation(req.user, req.valid));
export const declineInvitation = async (req, res) => send(res, 'OK', await groupService.declineInvitation(req.user, req.valid));
export const cancelInvitation = async (req, res) => send(res, 'OK', await groupService.cancelInvitation(req.group, req.valid));
