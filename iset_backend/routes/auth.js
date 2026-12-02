const express = require('express');
const jwt = require('jsonwebtoken');
const bcrypt = require('bcryptjs');
const crypto = require('crypto');
const fs = require('fs');
const path = require('path');
const db = require('../db');
const { authRequired, JWT_SECRET } = require('../middleware/auth');
const { createNotification } = require('../notifications');

const router = express.Router();
const avatarDir = path.join(__dirname, '..', 'uploads', 'avatars');
const MAX_AVATAR_BYTES = 5 * 1024 * 1024;

function getProfile(userId) {
  return db
    .prepare('SELECT id, student_id, name, avatar_url FROM users WHERE id = ?')
    .get(userId);
}

function removeStoredAvatar(avatarUrl) {
  if (typeof avatarUrl !== 'string' || !avatarUrl.startsWith('/uploads/avatars/')) return;
  const filePath = path.join(avatarDir, path.basename(avatarUrl));
  try {
    fs.unlinkSync(filePath);
  } catch (error) {
    if (error.code !== 'ENOENT') throw error;
  }
}

// Register
router.post('/register', (req, res) => {
  const { student_id, name, password } = req.body || {};

  if (!student_id || !name || !password) {
    return res.status(400).json({ error: 'All fields required' });
  }
  const sid = String(student_id).trim();
  const displayName = String(name).trim();
  if (!sid || !displayName || String(password).length < 6) {
    return res.status(400).json({ error: 'Invalid input (password must be at least 6 characters)' });
  }

  try {
    const hash = bcrypt.hashSync(String(password), 10);
    const stmt = db.prepare('INSERT INTO users (student_id, name, password) VALUES (?, ?, ?)');
    const result = stmt.run(sid, displayName, hash);

    createNotification({
      userId: result.lastInsertRowid,
      type: 'system',
      title: `Welcome to ISET Community, ${displayName}!`,
      body: 'Your student account is ready. Discover the student directory, chat with classmates and explore the campus information.',
      data: { screen: 'home' },
    });
    createNotification({
      userId: result.lastInsertRowid,
      type: 'announcement',
      title: 'ISET Zaghouan guide is now available offline',
      body: 'Open "ISET info" from the home page to read campus, department and contact details without a connection.',
      data: { screen: 'iset_info', section: 'about' },
    });

    res.status(201).json({
      message: 'User registered',
      user_id: result.lastInsertRowid
    });
  } catch (error) {
    if (error.message.includes('UNIQUE')) {
      return res.status(409).json({ error: 'Student ID already exists' });
    }
    return res.status(500).json({ error: 'Registration failed' });
  }
});

// Login
router.post('/login', (req, res) => {
  const { student_id, password } = req.body || {};

  if (!student_id || !password) {
    return res.status(400).json({ error: 'All fields required' });
  }

  const user = db.prepare('SELECT * FROM users WHERE student_id = ?').get(String(student_id).trim());

  if (!user || !bcrypt.compareSync(String(password), user.password)) {
    return res.status(401).json({ error: 'Invalid credentials' });
  }

  const token = jwt.sign(
    { user_id: user.id, id: user.id, student_id: user.student_id },
    JWT_SECRET,
    { expiresIn: '7d' }
  );

  res.json({
    token,
    user: {
      id: user.id,
      student_id: user.student_id,
      name: user.name,
      avatar_url: user.avatar_url || null,
    }
  });
});

// Update the signed-in user's display name.
router.patch('/profile', authRequired, (req, res) => {
  const rawName = req.body?.name;
  if (typeof rawName !== 'string' || !rawName.trim()) {
    return res.status(400).json({ error: 'Name is required' });
  }
  const name = rawName.trim();
  if (name.length > 60) {
    return res.status(400).json({ error: 'Name must be 60 characters or fewer' });
  }
  try {
    db.prepare('UPDATE users SET name = ? WHERE id = ?').run(name, req.user.user_id);
    const user = getProfile(req.user.user_id);
    if (!user) return res.status(404).json({ error: 'User not found' });
    return res.json({ user });
  } catch (_) {
    return res.status(500).json({ error: 'Failed to update profile' });
  }
});

// Change password after confirming the current password.
router.patch('/password', authRequired, (req, res) => {
  const currentPassword = req.body?.current_password;
  const newPassword = req.body?.new_password;
  if (typeof currentPassword !== 'string' || typeof newPassword !== 'string') {
    return res.status(400).json({ error: 'Current and new passwords are required' });
  }
  if (newPassword.length < 6) {
    return res.status(400).json({ error: 'New password must be at least 6 characters' });
  }
  try {
    const user = db.prepare('SELECT password FROM users WHERE id = ?').get(req.user.user_id);
    if (!user) return res.status(404).json({ error: 'User not found' });
    if (!bcrypt.compareSync(currentPassword, user.password)) {
      return res.status(400).json({ error: 'Current password is incorrect' });
    }
    const hash = bcrypt.hashSync(newPassword, 10);
    db.prepare('UPDATE users SET password = ? WHERE id = ?').run(hash, req.user.user_id);
    return res.json({ message: 'Password updated' });
  } catch (_) {
    return res.status(500).json({ error: 'Failed to update password' });
  }
});

// Upload the signed-in user's avatar as a raw image/jpeg, image/png, or
// image/webp request body. Images are capped at 5 MiB and stored locally.
router.put(
  '/profile/photo',
  authRequired,
  express.raw({ type: ['image/jpeg', 'image/png', 'image/webp'], limit: MAX_AVATAR_BYTES }),
  (req, res) => {
    const image = req.body;
    if (!Buffer.isBuffer(image) || image.length === 0) {
      return res.status(400).json({ error: 'Send a JPEG, PNG, or WebP image' });
    }
    const mime = req.headers['content-type']?.split(';')[0].trim().toLowerCase();
    const formats = {
      'image/jpeg': { ext: 'jpg', valid: image.length >= 3 && image[0] === 0xff && image[1] === 0xd8 && image[2] === 0xff },
      'image/png': { ext: 'png', valid: image.length >= 8 && image.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])) },
      'image/webp': { ext: 'webp', valid: image.length >= 12 && image.toString('ascii', 0, 4) === 'RIFF' && image.toString('ascii', 8, 12) === 'WEBP' },
    };
    const format = formats[mime];
    if (!format || !format.valid) {
      return res.status(400).json({ error: 'Image content does not match its supported format' });
    }

    try {
      const current = db.prepare('SELECT avatar_url FROM users WHERE id = ?').get(req.user.user_id);
      if (!current) return res.status(404).json({ error: 'User not found' });
      fs.mkdirSync(avatarDir, { recursive: true });
      const filename = `${req.user.user_id}-${crypto.randomBytes(12).toString('hex')}.${format.ext}`;
      const filePath = path.join(avatarDir, filename);
      fs.writeFileSync(filePath, image, { flag: 'wx' });
      const avatarUrl = `/uploads/avatars/${filename}`;
      try {
        db.prepare('UPDATE users SET avatar_url = ? WHERE id = ?').run(avatarUrl, req.user.user_id);
      } catch (error) {
        fs.unlinkSync(filePath);
        throw error;
      }
      removeStoredAvatar(current.avatar_url);
      return res.json({ user: getProfile(req.user.user_id) });
    } catch (_) {
      return res.status(500).json({ error: 'Failed to save profile photo' });
    }
  }
);

// Remove the signed-in user's avatar.
router.delete('/profile/photo', authRequired, (req, res) => {
  try {
    const current = db.prepare('SELECT avatar_url FROM users WHERE id = ?').get(req.user.user_id);
    if (!current) return res.status(404).json({ error: 'User not found' });
    db.prepare('UPDATE users SET avatar_url = NULL WHERE id = ?').run(req.user.user_id);
    removeStoredAvatar(current.avatar_url);
    return res.json({ user: getProfile(req.user.user_id) });
  } catch (_) {
    return res.status(500).json({ error: 'Failed to remove profile photo' });
  }
});

// Get all users (protected). Optional ?q= filters name and student ID.
router.get('/users', authRequired, (req, res) => {
  const me = req.user.user_id;
  const query = String(req.query.q || '').trim();
  if (!query) {
    const users = db.prepare('SELECT id, student_id, name, avatar_url FROM users WHERE id != ?').all(me);
    return res.json({ users });
  }
  const like = `%${query}%`;
  const users = db
    .prepare(
      `SELECT id, student_id, name, avatar_url FROM users
       WHERE id != ? AND (name LIKE ? OR student_id LIKE ?)
       ORDER BY name COLLATE NOCASE
       LIMIT 50`
    )
    .all(me, like, like);
  res.json({ users });
});

// Validate/restore a session and fetch current user info (protected)
router.get('/me', authRequired, (req, res) => {
  const user = getProfile(req.user.user_id);
  if (!user) return res.status(401).json({ error: 'User not found' });
  res.json({ user });
});

module.exports = router;
