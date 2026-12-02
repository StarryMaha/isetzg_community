const express = require('express');

const router = express.Router();

const MIN_BYTES = 64 * 1024;
const MAX_BYTES = 20 * 1024 * 1024;

// GET /api/network/ping — tiny response used to measure latency.
router.get('/ping', (req, res) => {
  res.set('Cache-Control', 'no-store');
  res.json({ ok: true, server_time: Date.now() });
});

// GET /api/network/speedtest?bytes=5000000 — payload used by the Wi-Fi
// dashboard to measure real download throughput from the campus backend.
router.get('/speedtest', (req, res) => {
  const requested = Number(req.query.bytes);
  const bytes = Number.isFinite(requested)
    ? Math.min(Math.max(Math.floor(requested), MIN_BYTES), MAX_BYTES)
    : 5 * 1024 * 1024;

  const payload = Buffer.alloc(bytes, 0x2e);
  res.set({
    'Content-Type': 'application/octet-stream',
    'Content-Length': String(bytes),
    'Cache-Control': 'no-store, no-cache, must-revalidate',
    Pragma: 'no-cache',
  });
  res.end(payload);
});

// POST /api/network/speedtest — accepts a raw payload to measure upload throughput.
router.post(
  '/speedtest',
  express.raw({ type: '*/*', limit: '10mb' }),
  (req, res) => {
    const received = Buffer.isBuffer(req.body) ? req.body.length : 0;
    res.set('Cache-Control', 'no-store');
    res.json({ ok: true, received_bytes: received });
  }
);

module.exports = router;
