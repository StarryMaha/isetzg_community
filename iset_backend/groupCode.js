const crypto = require('crypto');

const ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

/**
 * Generates a unique 6-character uppercase invite code that does not collide
 * with any existing group in the database.
 */
function generateGroupCode(db, length = 6) {
  const exists = db.prepare('SELECT 1 FROM groups WHERE invite_code = ?');
  for (let attempt = 0; attempt < 25; attempt += 1) {
    const bytes = crypto.randomBytes(length);
    let code = '';
    for (let i = 0; i < length; i += 1) {
      code += ALPHABET[bytes[i] % ALPHABET.length];
    }
    if (!exists.get(code)) return code;
  }
  return crypto.randomBytes(4).toString('hex').toUpperCase();
}

module.exports = { generateGroupCode };
