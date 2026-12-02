const Database = require('better-sqlite3');
const bcrypt = require('bcryptjs');
const { generateGroupCode } = require('./groupCode');
const db = new Database('iset.db');

// Create tables
db.exec(`
  CREATE TABLE IF NOT EXISTS users (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    student_id TEXT UNIQUE NOT NULL,
    name TEXT NOT NULL,
    password TEXT NOT NULL,
    avatar_url TEXT,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP
  );

  CREATE TABLE IF NOT EXISTS messages (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    sender_id INTEGER NOT NULL,
    receiver_id INTEGER NOT NULL,
    content TEXT NOT NULL,
    timestamp DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (sender_id) REFERENCES users(id),
    FOREIGN KEY (receiver_id) REFERENCES users(id)
  );

  CREATE TABLE IF NOT EXISTS notifications (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    user_id INTEGER NOT NULL,
    type TEXT NOT NULL DEFAULT 'system',
    title TEXT NOT NULL,
    body TEXT NOT NULL,
    data TEXT,
    is_read INTEGER NOT NULL DEFAULT 0,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(id)
  );

  CREATE INDEX IF NOT EXISTS idx_notifications_user
    ON notifications (user_id, is_read, created_at);

  CREATE TABLE IF NOT EXISTS groups (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL,
    description TEXT NOT NULL DEFAULT '',
    category TEXT NOT NULL DEFAULT 'study',
    icon TEXT NOT NULL DEFAULT 'groups',
    creator_id INTEGER,
    invite_code TEXT,
    is_private INTEGER NOT NULL DEFAULT 0,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP
  );

  CREATE TABLE IF NOT EXISTS group_members (
    group_id INTEGER NOT NULL,
    user_id INTEGER NOT NULL,
    role TEXT NOT NULL DEFAULT 'member',
    joined_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (group_id, user_id),
    FOREIGN KEY (group_id) REFERENCES groups(id) ON DELETE CASCADE,
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
  );

  CREATE TABLE IF NOT EXISTS group_messages (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    group_id INTEGER NOT NULL,
    sender_id INTEGER NOT NULL,
    content TEXT NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (group_id) REFERENCES groups(id) ON DELETE CASCADE,
    FOREIGN KEY (sender_id) REFERENCES users(id) ON DELETE CASCADE
  );

  CREATE INDEX IF NOT EXISTS idx_group_messages_group
    ON group_messages (group_id, created_at, id);
`);

// Add profile photo storage to existing databases.
const userCols = db.prepare('PRAGMA table_info(users)').all().map((c) => c.name);
if (!userCols.includes('avatar_url')) {
  db.exec('ALTER TABLE users ADD COLUMN avatar_url TEXT');
}

// Add invite_code and is_private to pre-existing groups tables if needed.
const groupCols = db.prepare('PRAGMA table_info(groups)').all().map((c) => c.name);
if (!groupCols.includes('invite_code')) {
  db.exec('ALTER TABLE groups ADD COLUMN invite_code TEXT');
}
if (!groupCols.includes('is_private')) {
  db.exec('ALTER TABLE groups ADD COLUMN is_private INTEGER NOT NULL DEFAULT 0');
}
db.exec('CREATE UNIQUE INDEX IF NOT EXISTS idx_groups_invite_code ON groups (invite_code)');

const missingCodes = db.prepare("SELECT id FROM groups WHERE invite_code IS NULL OR invite_code = ''").all();
if (missingCodes.length) {
  const setCode = db.prepare('UPDATE groups SET invite_code = ? WHERE id = ?');
  const backfillCodes = db.transaction((rows) => {
    for (const row of rows) {
      setCode.run(generateGroupCode(db), row.id);
    }
  });
  backfillCodes(missingCodes);
}

// One-time migration: hash any legacy plaintext passwords already in the DB.
// Existing accounts keep working after the switch to bcrypt.
const legacy = db.prepare("SELECT id, password FROM users WHERE password NOT LIKE '$2a$%' AND password NOT LIKE '$2b$%'").all();
const hashLegacy = db.prepare('UPDATE users SET password = ? WHERE id = ?');
const migrate = db.transaction((rows) => {
  for (const row of rows) {
    hashLegacy.run(bcrypt.hashSync(row.password, 10), row.id);
  }
});
if (legacy.length) migrate(legacy);

// Give every existing account a small set of starter notifications. This only
// runs for users that do not have notifications yet, so deleting them later is
// not undone by a server restart.
const notificationCount = db.prepare(
  'SELECT COUNT(*) AS count FROM notifications WHERE user_id = ?'
);
const insertNotification = db.prepare(
  `INSERT INTO notifications (user_id, type, title, body, data)
   VALUES (?, ?, ?, ?, ?)`
);
const seedNotifications = db.transaction((users) => {
  for (const user of users) {
    if (notificationCount.get(user.id).count > 0) continue;
    insertNotification.run(
      user.id,
      'system',
      `Welcome to ISET Community, ${user.name}!`,
      'Your student account is ready. Discover the student directory, chat with classmates and explore the campus information.',
      JSON.stringify({ screen: 'home' })
    );
    insertNotification.run(
      user.id,
      'announcement',
      'ISET Zaghouan guide is now available offline',
      'Open "ISET info" from the home page to read campus, department and contact details without a connection.',
      JSON.stringify({ screen: 'iset_info' })
    );
  }
});
seedNotifications(db.prepare('SELECT id, name FROM users').all());

// Seed default campus study groups once on an empty database.
const existingGroupCount = db.prepare('SELECT COUNT(*) AS count FROM groups').get().count;
if (existingGroupCount === 0) {
  const insertGroup = db.prepare(
    `INSERT INTO groups (name, description, category, icon, creator_id, invite_code, is_private)
     VALUES (?, ?, ?, ?, NULL, ?, 0)`
  );
  const seedGroups = db.transaction(() => {
    insertGroup.run(
      'Algorithms',
      'Problem solving, data structures and exam prep for TI students.',
      'study',
      'code',
      generateGroupCode(db)
    );
    insertGroup.run(
      'Networks',
      'Cisco, routing, switching and RSI lab discussions.',
      'study',
      'router',
      generateGroupCode(db)
    );
    insertGroup.run(
      'Databases',
      'SQL, relational modeling, UML and project reviews.',
      'study',
      'storage',
      generateGroupCode(db)
    );
    insertGroup.run(
      'English club',
      'Conversation practice, presentations and technical English.',
      'club',
      'translate',
      generateGroupCode(db)
    );
  });
  seedGroups();
}

module.exports = db;
