import { createLogger, format, transports } from 'winston';

export default createLogger({
  level: process.env.LOG_LEVEL || 'info',
  format: format.combine(
    format.timestamp({ format: 'YYYY-MM-DD HH:mm:ss' }),
    format.printf(({ timestamp, level, message }) =>
      `[${timestamp}] [BACKEND] [${level.toUpperCase()}] ${message}`
    )
  ),
  transports: [
    new transports.Console(),
    new transports.File({ filename: 'logs/backend.log', maxsize: 10 * 1024 * 1024, maxFiles: 5 }),
  ],
});
