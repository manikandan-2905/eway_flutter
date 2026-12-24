const crypto = require('crypto');

/**
 * Constant-time API key authentication middleware.
 * Protects all /api/invoices routes from unauthorized public access.
 */
function requireApiKey(req, res, next) {
  const configuredKey = (process.env.APP_API_KEY || '').trim();
  if (!configuredKey) {
    return res.status(500).json({
      message: 'Server security misconfiguration: APP_API_KEY is not set.'
    });
  }

  const headerKey = (req.headers['x-api-key'] || '').toString().trim();
  const authHeader = (req.headers['authorization'] || '').toString().trim();
  const bearerKey = authHeader.toLowerCase().startsWith('bearer ')
    ? authHeader.slice(7).trim()
    : '';

  const provided = headerKey || bearerKey;
  if (!provided) {
    return res.status(401).json({ message: 'Unauthorized: API key required.' });
  }

  const a = Buffer.from(provided, 'utf8');
  const b = Buffer.from(configuredKey, 'utf8');
  if (a.length !== b.length || !crypto.timingSafeEqual(a, b)) {
    return res.status(403).json({ message: 'Forbidden: Invalid API key.' });
  }

  return next();
}

module.exports = { requireApiKey };
