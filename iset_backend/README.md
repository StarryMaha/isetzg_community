# ISET backend

1. Copy `.env.example` to `.env` and set a real `JWT_SECRET`.
2. `npm install`
3. `node server.js`

The SQLite database (`iset.db`) is created automatically on first run and is not committed.
Auth API: `/api/auth/register`, `/api/auth/login`, `/api/auth/me`, `/api/auth/users`.
Profile API (Bearer token required):

- `PATCH /api/auth/profile` with `{ "name": "New Name" }` updates the display name.
- `PATCH /api/auth/password` with `{ "current_password": "…", "new_password": "…" }` changes the password.
- `PUT /api/auth/profile/photo` uploads a raw JPEG, PNG, or WebP body (up to 5 MiB), with the matching `Content-Type` header.
- `DELETE /api/auth/profile/photo` removes the profile photo.

Profile responses include `user.avatar_url`. Photo URLs are served from `/uploads/avatars/`.
Messaging: Socket.IO (JWT via `Authorization` header or `auth.token`) plus `GET /api/messages/:userId` for history.
