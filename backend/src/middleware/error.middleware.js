import logger from '../utils/logger.js';

export function errorMiddleware(err, _req, res, _next) {
  const status = err.status || 500;
  // Log full error server-side (including stack)
  logger.error(`[${status}] ${err.message}${err.stack ? '\n' + err.stack : ''}`);
  // Return sanitized message to client — never expose stack traces or internal paths
  const clientMessage = status < 500
    ? (err.message || 'Bad request')
    : 'Internal server error';
  res.status(status).json({ error: clientMessage });
}

export function asyncHandler(fn) {
  return (req, res, next) => Promise.resolve(fn(req, res, next)).catch(next);
}
