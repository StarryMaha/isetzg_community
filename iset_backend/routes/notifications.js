const express = require('express');
const db = require('../db');
const authRequired = require('../middleware/auth');
const { createNotification, emitNotification, toPublic } = require('../notifications');

const router = express.Router();

// GET /api/notifications — the current user's inbox.
router.get('/', authRequired, (req, res) => {
  const userId = req.user.user_id;
  try {
    const rows = db
      .prepare(
        `SELECT id, type, title, body, data, is_read, created_at
         FROM notifications
         WHERE user_id = ?
         ORDER BY created_at DESC, id DESC
         LIMIT 100`
      )
      .all(userId);
    const unread = db
      .prepare(
        'SELECT COUNT(*) AS count FROM notifications WHERE user_id = ? AND is_read = 0'
      )
      .get(userId).count;

    return res.json({ notifications: rows.map(toPublic), unread });
  } catch (_) {
    return res.status(500).json({ error: 'Failed to load notifications' });
  }
});

// POST /api/notifications/read-all — mark the whole inbox as read.
router.post('/read-all', authRequired, (req, res) => {
  try {
    const result = db
      .prepare('UPDATE notifications SET is_read = 1 WHERE user_id = ? AND is_read = 0')
      .run(req.user.user_id);
    return res.json({ updated: result.changes });
  } catch (_) {
    return res.status(500).json({ error: 'Failed to update notifications' });
  }
});

// POST /api/notifications/:id/read — mark a single notification as read.
router.post('/:id/read', authRequired, (req, res) => {
  const id = Number(req.params.id);
  if (!Number.isInteger(id) || id <= 0) {
    return res.status(400).json({ error: 'Invalid notification ID' });
  }
  try {
    const result = db
      .prepare('UPDATE notifications SET is_read = 1 WHERE id = ? AND user_id = ?')
      .run(id, req.user.user_id);
    if (!result.changes) {
      return res.status(404).json({ error: 'Notification not found' });
    }
    return res.json({ ok: true });
  } catch (_) {
    return res.status(500).json({ error: 'Failed to update notification' });
  }
});

// POST /api/notifications — create a notification for yourself. Kept small and
// authenticated so the feature can be tested without an admin panel.
router.post('/', authRequired, (req, res) => {
  const { title, body, type, data } = req.body || {};
  if (typeof title !== 'string' || !title.trim() || typeof body !== 'string' || !body.trim()) {
    return res.status(400).json({ error: 'Title and body are required' });
  }
  const notification = createNotification({
    userId: req.user.user_id,
    type: typeof type === 'string' && type.trim() ? type.trim() : 'system',
    title: title.trim(),
    body: body.trim(),
    data: data && typeof data === 'object' ? data : null,
  });
  if (!notification) {
    return res.status(500).json({ error: 'Failed to create notification' });
  }
  emitNotification(req.app.get('io'), req.user.user_id, notification);
  return res.status(201).json(notification);
});

// DELETE /api/notifications/:id — dismiss a single notification.
router.delete('/:id', authRequired, (req, res) => {
  const id = Number(req.params.id);
  if (!Number.isInteger(id) || id <= 0) {
    return res.status(400).json({ error: 'Invalid notification ID' });
  }
  try {
    const result = db
      .prepare('DELETE FROM notifications WHERE id = ? AND user_id = ?')
      .run(id, req.user.user_id);
    if (!result.changes) {
      return res.status(404).json({ error: 'Notification not found' });
    }
    return res.json({ ok: true });
  } catch (_) {
    return res.status(500).json({ error: 'Failed to delete notification' });
  }
});

module.exports = router;
