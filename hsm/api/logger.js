"use strict";
const { createLogger, format, transports } = require("winston");

module.exports = createLogger({
  level: process.env.LOG_LEVEL || "info",
  format: format.combine(
    format.timestamp({ format: "YYYY-MM-DD HH:mm:ss" }),
    format.printf(({ timestamp, level, message }) =>
      `[${timestamp}] [HSM] [${level.toUpperCase()}] ${message}`
    )
  ),
  transports: [
    new transports.Console(),
    new transports.File({ filename: "/app/logs/hsm.log", maxsize: 10 * 1024 * 1024, maxFiles: 5 }),
  ],
});
