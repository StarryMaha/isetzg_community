const express = require('express');
const db = require('../db');
const authRequired = require('../middleware/auth');
const { generateGroupCode } = require('../groupCode');
const { createNotification, emitNotification } = require('../notifications');

const ALLOWED_CATEGORIES = new Set(['study', 'club', 'department', 'project']);
const ALLOWED_ICONS = new Set([
  'groups',
  'code',
  'router',
  'storage',
  'translate',
  'school',
  'science',
]);

function normalizeCategory(raw) {
  const value = String(raw || '').trim().toLowerCase();
  return ALLOWED_CATEGORIES.has(value) ? value : 'study';
}

function normalizeIcon(raw) {
  const value = String(raw || '').trim().toLowerCase();
  return ALLOWED_ICONS.has(value) ? value : 'groups';
}

function joinUserSocketsToGroup(io, userId, groupId) {
  if (!io) return;
  io.in(`user:${userId}`).socketsJoin(`group:${groupId}`);
}

function leaveUserSocketsFromGroup(io, userId, groupId) {
  if (!io) return;
  io.in(`user:${userId}`).socketsLeave(`group:${groupId}`);
}

function formatGroup(row) {
  if (!row) return null;
  const isMember = Boolean(row.my_role);
  return {
    id: row.id,
    name: row.name,
    description: row.description || '',
    category: row.category || 'study',
    icon: row.icon || 'groups',
    creator_id: row.creator_id ?? null,
    is_private: row.is_private === 1,
    invite_code: isMember ? row.invite_code || null : null,
    created_at: row.created_at,
    member_count: Number(row.member_count || 0),
    is_member: isMember,
    role: row.my_role || null,
    last_message: row.last_message || null,
    last_message_at: row.last_message_at || null,
  };
}

function getGroupForUser(groupId, userId) {
  const row = db
    .prepare(
      `SELECT g.id, g.name, g.description, g.category, g.icon, g.creator_id,
              g.invite_code, g.is_private, g.created_at,
              (SELECT COUNT(*) FROM group_members gm WHERE gm.group_id = g.id) AS member_count,
              (SELECT gm.role FROM group_members gm WHERE gm.group_id = g.id AND gm.user_id = ?) AS my_role,
              (SELECT m.content FROM group_messages m WHERE m.group_id = g.id ORDER BY m.created_at DESC, m.id DESC LIMIT 1) AS last_message,
              (SELECT m.created_at FROM group_messages m WHERE m.group_id = g.id ORDER BY m.created_at DESC, m.id DESC LIMIT 1) AS last_message_at
       FROM groups g
       WHERE g.id = ?`
    )
    .get(userId, groupId);
  return formatGroup(row);
}

function getMembership(groupId, userId) {
  return db
    .prepare('SELECT role FROM group_members WHERE group_id = ? AND user_id = ?')
    .get(groupId, userId);
}

module.exports = (io) => {
  const router = express.Router();

  // GET /api/groups — list all visible groups with membership status and latest message.
  router.get('/', authRequired, (req, res) => {
    const userId = req.user.user_id;
    const query = String(req.query.q || '').trim();
    try {
      const searchFilter = query
        ? 'AND (g.name LIKE ? OR g.description LIKE ? OR g.category LIKE ?)'
        : '';
      const sql = `
        SELECT g.id, g.name, g.description, g.category, g.icon, g.creator_id,
               g.invite_code, g.is_private, g.created_at,
               (SELECT COUNT(*) FROM group_members gm WHERE gm.group_id = g.id) AS member_count,
               (SELECT gm.role FROM group_members gm WHERE gm.group_id = g.id AND gm.user_id = ?) AS my_role,
               (SELECT m.content FROM group_messages m WHERE m.group_id = g.id ORDER BY m.created_at DESC, m.id DESC LIMIT 1) AS last_message,
               (SELECT m.created_at FROM group_messages m WHERE m.group_id = g.id ORDER BY m.created_at DESC, m.id DESC LIMIT 1) AS last_message_at
        FROM groups g
        WHERE (g.is_private = 0 OR EXISTS (
          SELECT 1 FROM group_members gm2 WHERE gm2.group_id = g.id AND gm2.user_id = ?
        ))
        ${searchFilter}
        ORDER BY (my_role IS NOT NULL) DESC,
                 COALESCE(last_message_at, g.created_at) DESC,
                 g.id DESC
      `;
      const rows = query
        ? db
            .prepare(sql)
            .all(userId, userId, `%${query}%`, `%${query}%`, `%${query}%`)
        : db.prepare(sql).all(userId, userId);
      return res.json({ groups: rows.map(formatGroup) });
    } catch (_) {
      return res.status(500).json({ error: 'Failed to load groups' });
    }
  });

  // POST /api/groups — create a new group, generate an invite code, and optionally add members.
  router.post('/', authRequired, (req, res) => {
    const userId = req.user.user_id;
    const { name, description, category, icon, is_private, member_ids } =
      req.body || {};

    if (typeof name !== 'string' || name.trim().length < 2) {
      return res.status(400).json({ error: 'Group name must be at least 2 characters' });
    }
    const cleanName = name.trim().slice(0, 60);
    const cleanDesc =
      typeof description === 'string' ? description.trim().slice(0, 300) : '';
    const cleanCategory = normalizeCategory(category);
    const cleanIcon = normalizeIcon(icon);
    const privateFlag = is_private === true || is_private === 1 ? 1 : 0;

    const extraIds = Array.isArray(member_ids)
      ? Array.from(
          new Set(
            member_ids
              .map((v) => Number(v))
              .filter((id) => Number.isInteger(id) && id > 0 && id !== userId)
          )
        )
      : [];

    try {
      const creator = db.prepare('SELECT name FROM users WHERE id = ?').get(userId);
      const createTx = db.transaction(() => {
        const inviteCode = generateGroupCode(db);
        const result = db
          .prepare(
            `INSERT INTO groups (name, description, category, icon, creator_id, invite_code, is_private)
             VALUES (?, ?, ?, ?, ?, ?, ?)`
          )
          .run(
            cleanName,
            cleanDesc,
            cleanCategory,
            cleanIcon,
            userId,
            inviteCode,
            privateFlag
          );

        const groupId = Number(result.lastInsertRowid);
        const addMember = db.prepare(
          `INSERT OR IGNORE INTO group_members (group_id, user_id, role)
           VALUES (?, ?, ?)`
        );
        addMember.run(groupId, userId, 'admin');

        const addedMemberIds = [];
        const checkUser = db.prepare('SELECT id FROM users WHERE id = ?');
        for (const memberId of extraIds) {
          if (checkUser.get(memberId)) {
            addMember.run(groupId, memberId, 'member');
            addedMemberIds.push(memberId);
          }
        }
        return { groupId, addedMemberIds };
      });

      const { groupId, addedMemberIds } = createTx();
      joinUserSocketsToGroup(io, userId, groupId);

      for (const memberId of addedMemberIds) {
        joinUserSocketsToGroup(io, memberId, groupId);
        const notif = createNotification({
          userId: memberId,
          type: 'group',
          title: `Added to ${cleanName}`,
          body: `${creator?.name || 'A student'} added you to the study group "${cleanName}".`,
          data: { screen: 'group', group_id: groupId, group_name: cleanName },
        });
        emitNotification(io, memberId, notif);
      }

      const group = getGroupForUser(groupId, userId);
      return res.status(201).json({ group });
    } catch (_) {
      return res.status(500).json({ error: 'Failed to create group' });
    }
  });

  // POST /api/groups/join-by-code — join a group using its invite code.
  router.post('/join-by-code', authRequired, (req, res) => {
    const userId = req.user.user_id;
    const rawCode = req.body?.code;
    const code = String(rawCode || '').trim().toUpperCase().replace(/[^A-Z0-9]/g, '');
    if (code.length < 4) {
      return res.status(400).json({ error: 'Enter a valid group invite code' });
    }
    try {
      // Normalize persisted values too, so legacy codes containing spaces or
      // separators still match the same way as submitted codes.
      const target = db
        .prepare('SELECT id, invite_code FROM groups WHERE invite_code IS NOT NULL')
        .all()
        .find((group) =>
          String(group.invite_code)
            .toUpperCase()
            .replace(/[^A-Z0-9]/g, '') === code
        );
      if (!target) {
        return res.status(404).json({ error: 'No group found with that code' });
      }
      const existingCount = db
        .prepare('SELECT COUNT(*) AS count FROM group_members WHERE group_id = ?')
        .get(target.id).count;
      const role = existingCount === 0 ? 'admin' : 'member';
      db.prepare(
        `INSERT OR IGNORE INTO group_members (group_id, user_id, role)
         VALUES (?, ?, ?)`
      ).run(target.id, userId, role);

      joinUserSocketsToGroup(io, userId, target.id);
      return res.json({ group: getGroupForUser(target.id, userId) });
    } catch (_) {
      return res.status(500).json({ error: 'Failed to join group by code' });
    }
  });

  // POST /api/groups/:id/invite-code — generate a new invite code (admin only).
  router.post('/:id/invite-code', authRequired, (req, res) => {
    const groupId = Number(req.params.id);
    const userId = req.user.user_id;
    if (!Number.isInteger(groupId) || groupId <= 0) {
      return res.status(400).json({ error: 'Invalid group ID' });
    }
    try {
      const exists = db
        .prepare('SELECT id, is_private FROM groups WHERE id = ?')
        .get(groupId);
      if (!exists) return res.status(404).json({ error: 'Group not found' });
      if (exists.is_private === 1 && !getMembership(groupId, userId)) {
        return res.status(403).json({
          error: 'This group is private. Enter its invite code to join.',
        });
      }

      const membership = getMembership(groupId, userId);
      if (!membership || membership.role !== 'admin') {
        return res.status(403).json({ error: 'Only group admins can generate a new code' });
      }

      const code = generateGroupCode(db);
      db.prepare('UPDATE groups SET invite_code = ? WHERE id = ?').run(code, groupId);
      return res.json({ invite_code: code, group: getGroupForUser(groupId, userId) });
    } catch (_) {
      return res.status(500).json({ error: 'Failed to generate invite code' });
    }
  });

  // GET /api/groups/:id — get group details and member list.
  router.get('/:id', authRequired, (req, res) => {
    const groupId = Number(req.params.id);
    if (!Number.isInteger(groupId) || groupId <= 0) {
      return res.status(400).json({ error: 'Invalid group ID' });
    }
    try {
      const group = getGroupForUser(groupId, req.user.user_id);
      if (!group) return res.status(404).json({ error: 'Group not found' });
      if (group.is_private && !group.is_member) {
        return res.status(403).json({ error: 'This group is private. Join with an invite code.' });
      }

      const members = db
        .prepare(
          `SELECT u.id, u.student_id, u.name, gm.role, gm.joined_at
           FROM group_members gm
           JOIN users u ON u.id = gm.user_id
           WHERE gm.group_id = ?
           ORDER BY (gm.role = 'admin') DESC, u.name COLLATE NOCASE`
        )
        .all(groupId);

      return res.json({ group, members });
    } catch (_) {
      return res.status(500).json({ error: 'Failed to load group details' });
    }
  });

  // POST /api/groups/:id/join — join a group.
  router.post('/:id/join', authRequired, (req, res) => {
    const groupId = Number(req.params.id);
    const userId = req.user.user_id;
    if (!Number.isInteger(groupId) || groupId <= 0) {
      return res.status(400).json({ error: 'Invalid group ID' });
    }
    try {
      const exists = db
        .prepare('SELECT id, is_private FROM groups WHERE id = ?')
        .get(groupId);
      if (!exists) return res.status(404).json({ error: 'Group not found' });
      if (exists.is_private === 1 && !getMembership(groupId, userId)) {
        return res.status(403).json({
          error: 'This group is private. Enter its invite code to join.',
        });
      }

      const existingCount = db
        .prepare('SELECT COUNT(*) AS count FROM group_members WHERE group_id = ?')
        .get(groupId).count;
      const role = existingCount === 0 ? 'admin' : 'member';

      db.prepare(
        `INSERT OR IGNORE INTO group_members (group_id, user_id, role)
         VALUES (?, ?, ?)`
      ).run(groupId, userId, role);

      joinUserSocketsToGroup(io, userId, groupId);
      return res.json({ group: getGroupForUser(groupId, userId) });
    } catch (_) {
      return res.status(500).json({ error: 'Failed to join group' });
    }
  });

  // POST /api/groups/:id/leave — leave a group.
  router.post('/:id/leave', authRequired, (req, res) => {
    const groupId = Number(req.params.id);
    const userId = req.user.user_id;
    if (!Number.isInteger(groupId) || groupId <= 0) {
      return res.status(400).json({ error: 'Invalid group ID' });
    }
    try {
      const exists = db
        .prepare('SELECT id, is_private FROM groups WHERE id = ?')
        .get(groupId);
      if (!exists) return res.status(404).json({ error: 'Group not found' });
      if (exists.is_private === 1 && !getMembership(groupId, userId)) {
        return res.status(403).json({
          error: 'This group is private. Enter its invite code to join.',
        });
      }

      db.transaction(() => {
        const membership = getMembership(groupId, userId);
        if (!membership) return;
        db.prepare('DELETE FROM group_members WHERE group_id = ? AND user_id = ?').run(
          groupId,
          userId
        );
        if (membership.role === 'admin') {
          const adminsLeft = db
            .prepare(
              "SELECT COUNT(*) AS count FROM group_members WHERE group_id = ? AND role = 'admin'"
            )
            .get(groupId).count;
          if (adminsLeft === 0) {
            const nextMember = db
              .prepare(
                'SELECT user_id FROM group_members WHERE group_id = ? ORDER BY joined_at ASC LIMIT 1'
              )
              .get(groupId);
            if (nextMember) {
              db.prepare(
                "UPDATE group_members SET role = 'admin' WHERE group_id = ? AND user_id = ?"
              ).run(groupId, nextMember.user_id);
            }
          }
        }
      })();

      leaveUserSocketsFromGroup(io, userId, groupId);
      return res.json({ group: getGroupForUser(groupId, userId) });
    } catch (_) {
      return res.status(500).json({ error: 'Failed to leave group' });
    }
  });

  // POST /api/groups/:id/members — add a classmate to the group.
  router.post('/:id/members', authRequired, (req, res) => {
    const groupId = Number(req.params.id);
    const actorId = req.user.user_id;
    const targetId = Number(req.body?.user_id);
    if (!Number.isInteger(groupId) || groupId <= 0) {
      return res.status(400).json({ error: 'Invalid group ID' });
    }
    if (!Number.isInteger(targetId) || targetId <= 0) {
      return res.status(400).json({ error: 'Invalid user ID' });
    }
    try {
      const groupRow = db
        .prepare('SELECT id, name FROM groups WHERE id = ?')
        .get(groupId);
      if (!groupRow) return res.status(404).json({ error: 'Group not found' });

      if (!getMembership(groupId, actorId)) {
        return res.status(403).json({ error: 'Join the group before adding members' });
      }

      const target = db
        .prepare('SELECT id, student_id, name FROM users WHERE id = ?')
        .get(targetId);
      if (!target) return res.status(404).json({ error: 'User not found' });

      const insert = db
        .prepare(
          `INSERT OR IGNORE INTO group_members (group_id, user_id, role)
           VALUES (?, ?, 'member')`
        )
        .run(groupId, targetId);

      joinUserSocketsToGroup(io, targetId, groupId);

      if (insert.changes > 0) {
        const actor = db.prepare('SELECT name FROM users WHERE id = ?').get(actorId);
        const notif = createNotification({
          userId: targetId,
          type: 'group',
          title: `Added to ${groupRow.name}`,
          body: `${actor?.name || 'A student'} added you to "${groupRow.name}".`,
          data: {
            screen: 'group',
            group_id: groupId,
            group_name: groupRow.name,
          },
        });
        emitNotification(io, targetId, notif);
      }

      const members = db
        .prepare(
          `SELECT u.id, u.student_id, u.name, gm.role, gm.joined_at
           FROM group_members gm
           JOIN users u ON u.id = gm.user_id
           WHERE gm.group_id = ?
           ORDER BY (gm.role = 'admin') DESC, u.name COLLATE NOCASE`
        )
        .all(groupId);

      return res.status(201).json({
        group: getGroupForUser(groupId, actorId),
        members,
      });
    } catch (_) {
      return res.status(500).json({ error: 'Failed to add member' });
    }
  });

  // DELETE /api/groups/:id — delete a group (admin only).
  router.delete('/:id', authRequired, (req, res) => {
    const groupId = Number(req.params.id);
    const userId = req.user.user_id;
    if (!Number.isInteger(groupId) || groupId <= 0) {
      return res.status(400).json({ error: 'Invalid group ID' });
    }
    try {
      const membership = getMembership(groupId, userId);
      if (!membership) {
        const exists = db.prepare('SELECT id FROM groups WHERE id = ?').get(groupId);
        return res.status(exists ? 403 : 404).json({
          error: exists ? 'Only group admins can delete this group' : 'Group not found',
        });
      }
      if (membership.role !== 'admin') {
        return res.status(403).json({ error: 'Only group admins can delete this group' });
      }

      db.transaction(() => {
        db.prepare('DELETE FROM group_messages WHERE group_id = ?').run(groupId);
        db.prepare('DELETE FROM group_members WHERE group_id = ?').run(groupId);
        db.prepare('DELETE FROM groups WHERE id = ?').run(groupId);
      })();

      if (io) io.to(`group:${groupId}`).emit('group:deleted', { group_id: groupId });
      return res.json({ ok: true });
    } catch (_) {
      return res.status(500).json({ error: 'Failed to delete group' });
    }
  });

  // GET /api/groups/:id/messages — retrieve group message history.
  router.get('/:id/messages', authRequired, (req, res) => {
    const groupId = Number(req.params.id);
    const userId = req.user.user_id;
    if (!Number.isInteger(groupId) || groupId <= 0) {
      return res.status(400).json({ error: 'Invalid group ID' });
    }
    try {
      const exists = db
        .prepare('SELECT id, is_private FROM groups WHERE id = ?')
        .get(groupId);
      if (!exists) return res.status(404).json({ error: 'Group not found' });
      if (exists.is_private === 1 && !getMembership(groupId, userId)) {
        return res.status(403).json({
          error: 'This group is private. Enter its invite code to join.',
        });
      }

      if (!getMembership(groupId, userId)) {
        return res.status(403).json({ error: 'Join this group to view messages' });
      }

      const messages = db
        .prepare(
          `SELECT m.id, m.group_id, m.sender_id, u.name AS sender_name, u.student_id AS sender_student_id,
                  m.content, m.created_at
           FROM group_messages m
           JOIN users u ON u.id = m.sender_id
           WHERE m.group_id = ?
           ORDER BY m.created_at ASC, m.id ASC
           LIMIT 200`
        )
        .all(groupId);

      return res.json({ messages });
    } catch (_) {
      return res.status(500).json({ error: 'Failed to load group messages' });
    }
  });

  // POST /api/groups/:id/messages — send a message to a group.
  router.post('/:id/messages', authRequired, (req, res) => {
    const groupId = Number(req.params.id);
    const userId = req.user.user_id;
    const { content } = req.body || {};
    if (!Number.isInteger(groupId) || groupId <= 0) {
      return res.status(400).json({ error: 'Invalid group ID' });
    }
    if (typeof content !== 'string' || !content.trim()) {
      return res.status(400).json({ error: 'Message content is required' });
    }

    try {
      const exists = db
        .prepare('SELECT id, is_private FROM groups WHERE id = ?')
        .get(groupId);
      if (!exists) return res.status(404).json({ error: 'Group not found' });
      if (exists.is_private === 1 && !getMembership(groupId, userId)) {
        return res.status(403).json({
          error: 'This group is private. Enter its invite code to join.',
        });
      }

      if (!getMembership(groupId, userId)) {
        return res.status(403).json({ error: 'Join this group before sending messages' });
      }

      const text = content.trim().slice(0, 4000);
      const result = db
        .prepare(
          'INSERT INTO group_messages (group_id, sender_id, content) VALUES (?, ?, ?)'
        )
        .run(groupId, userId, text);

      const message = db
        .prepare(
          `SELECT m.id, m.group_id, m.sender_id, u.name AS sender_name, u.student_id AS sender_student_id,
                  m.content, m.created_at
           FROM group_messages m
           JOIN users u ON u.id = m.sender_id
           WHERE m.id = ?`
        )
        .get(result.lastInsertRowid);

      if (io) io.to(`group:${groupId}`).emit('group:message:new', message);
      return res.status(201).json({ message });
    } catch (_) {
      return res.status(500).json({ error: 'Failed to send group message' });
    }
  });

  return router;
};
