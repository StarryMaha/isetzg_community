// Local-only config is loaded first; dotenv does not override existing values.
require('dotenv').config({ path: '.env.local' });
require('dotenv').config();

if (!process.env.JWT_SECRET) {
  console.error('JWT_SECRET is missing. Add it to iset_backend/.env.local and restart the backend.');
  process.exit(1);
}

const express = require('express');
const cors = require('cors');
const path = require('path');
const authRoutes = require('./routes/auth');
const messageRoutes = require('./routes/messages');
const groupRoutes = require('./routes/groups');
const notificationRoutes = require('./routes/notifications');
const networkRoutes = require('./routes/network');
const { setupRealtime } = require('./realtime');

const app = express();
const PORT = process.env.PORT || 3000;

app.use(cors());
app.use(express.json());
app.use('/uploads/avatars', express.static(path.join(__dirname, 'uploads', 'avatars')));

app.use('/api/auth', authRoutes);
app.use('/api/notifications', notificationRoutes);
app.use('/api/network', networkRoutes);

app.get('/', (req, res) => {
    res.json({
        status: 'ISET Backend is running',
        timestamp: new Date()
    });
});

const server = require('http').createServer(app);
const io = setupRealtime(server);
app.set('io', io);

// REST send broadcasts through the same Socket.IO instance as the socket path.
app.use('/api/messages', messageRoutes(io));
app.use('/api/groups', groupRoutes(io));

app.use('/api', (req, res) => {
    res.status(404).json({ error: `API route not found: ${req.method} ${req.originalUrl}` });
});

app.use((error, req, res, next) => {
    const status = error.status || 500;
    res.status(status).json({ error: status === 400 ? 'Invalid request body' : 'Server error' });
});

server.listen(PORT, () => {
    console.log(`Server running on http://localhost:${PORT}`);
});
