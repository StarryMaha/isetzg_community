const db = require('./db');

function parseData(raw) {
  if (!raw) return null;
  try {
    return JSON.parse(raw);
  } catch (_) {
    return null;
  }
}

function toPublic(row) {
  if (!row) return null;
  return {
    id: row.id,
    type: row.type,
    title: row.title,
    body: row.body,
    data: parseData(row.data),
    read: row.is_read === 1,
    created_at: row.created_at,
  };
}

function getNotification(id) {
  return toPublic(
    db
      .prepare(
        `SELECT id, user_id, type, title, body, data, is_read, created_at
         FROM notifications WHERE id = ?`
      )
      .get(id)
  );
}

/**
 * Store a notification for one user. Returns the public shape or null when the
 * insert failed. Callers can safely ignore the return value.
 */
function createNotification({ userId, type = 'system', title, body, data = null }) {
  try {
    const result = db
      .prepare(
        `INSERT INTO notifications (user_id, type, title, body, data)
         VALUES (?, ?, ?, ?, ?)`
      )
      .run(
        userId,
        type,
        String(title || '').slice(0, 200),
        String(body || '').slice(0, 1000),
        data ? JSON.stringify(data) : null
      );
    return getNotification(result.lastInsertRowid);
  } catch (_) {
    return null;
  }
}

/** Deliver a notification over the recipient's Socket.IO room, when connected. */
function emitNotification(io, userId, notification) {
  if (!io || !notification) return;
  io.to(`user:${userId}`).emit('notification:new', notification);
}

module.exports = { createNotification, emitNotification, toPublic };
