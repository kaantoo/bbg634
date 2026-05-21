"use strict";
/**
 * kmip-server-simple.js — BBG677 Demo HSM (Node.js crypto tabanlı)
 *
 * PoC için PKCS11 yerine Node.js crypto kullanır.
 * API yüzeyi aynı — backend değişikliği gerektirmez.
 *
 * Gerçek üretimde: pkcs11js + SoftHSM/HSM donanımı kullanılır.
 */

const express = require("express");
const crypto  = require("crypto");
const winston = require("winston");

const app  = express();
const PORT = parseInt(process.env.PORT || "3200", 10);

// Logger
const logger = winston.createLogger({
  level: "info",
  format: winston.format.combine(
    winston.format.timestamp({ format: "YYYY-MM-DD HH:mm:ss" }),
    winston.format.printf(({ timestamp, level, message }) =>
      `[${timestamp}] [HSM] [${level.toUpperCase()}] ${message}`
    )
  ),
  transports: [new winston.transports.Console()],
});

app.use(express.json());

// ── Simüle edilmiş KEK'ler (her org için sabit 32-byte key) ─────────────────
// Gerçek HSM'de bu key'ler SoftHSM token'ında saklanır ve asla dışarı çıkmaz.
const ORG_KEKS = {
  org1: crypto.scryptSync("BBG677-ORG1-KEK-SECRET", "org1-salt", 32),
  org2: crypto.scryptSync("BBG677-ORG2-KEK-SECRET", "org2-salt", 32),
  org3: crypto.scryptSync("BBG677-ORG3-KEK-SECRET", "org3-salt", 32),
};

// Rate limiter: 60s cooldown per fileID
const unwrapTimestamps = new Map();
const COOLDOWN_MS = 60_000;

/**
 * Wrap (şifrele) bir DEK'i Org KEK ile.
 * AES-256-GCM kullanır (PoC için AES-KWP yerine).
 */
function wrapDEK(orgName, rawDEK) {
  const kek = ORG_KEKS[orgName];
  if (!kek) throw new Error(`Unknown org: ${orgName}`);
  const iv = crypto.randomBytes(12);
  const cipher = crypto.createCipheriv("aes-256-gcm", kek, iv);
  const ct = Buffer.concat([cipher.update(rawDEK), cipher.final()]);
  const tag = cipher.getAuthTag();
  // Format: [12B iv][16B tag][32B ciphertext] = 60 bytes → base64
  return Buffer.concat([iv, tag, ct]).toString("base64");
}

/**
 * Unwrap (çöz) bir DEK'i Org KEK ile.
 */
function unwrapDEK(orgName, wrappedBase64) {
  const kek = ORG_KEKS[orgName];
  if (!kek) throw new Error(`Unknown org: ${orgName}`);
  const buf = Buffer.from(wrappedBase64, "base64");
  const iv  = buf.subarray(0, 12);
  const tag = buf.subarray(12, 28);
  const ct  = buf.subarray(28);
  const decipher = crypto.createDecipheriv("aes-256-gcm", kek, iv);
  decipher.setAuthTag(tag);
  return Buffer.concat([decipher.update(ct), decipher.final()]);
}

// ── POST /api/keys/dek/generate ─────────────────────────────────────────────
app.post("/api/keys/dek/generate", (req, res) => {
  const { orgName, fileID, classLevel } = req.body;
  if (!orgName || !fileID) {
    return res.status(400).json({ error: "orgName and fileID required" });
  }
  const org = orgName.toLowerCase();
  if (!ORG_KEKS[org]) {
    return res.status(400).json({ error: `Unknown org: ${orgName}` });
  }
  try {
    const rawDEK    = crypto.randomBytes(32);   // AES-256 DEK
    const wrappedDEK = wrapDEK(org, rawDEK);
    rawDEK.fill(0);  // DEK'i hemen sil
    const fipsLevel = (classLevel >= 3) ? "L3-sim" : "L2-sim";
    logger.info(`DEK generated for file ${fileID} (org: ${orgName}, FIPS: ${fipsLevel})`);
    return res.status(201).json({
      wrappedDEK,
      fileID,
      orgName,
      algorithm: "AES-256-GCM",
      wrappingAlgorithm: "AES-256-GCM-wrap",
      fipsLevel,
      timestamp: new Date().toISOString(),
    });
  } catch (err) {
    logger.error(`DEK generate error: ${err.message}`);
    return res.status(500).json({ error: err.message });
  }
});

// ── POST /api/keys/dek/unwrap ────────────────────────────────────────────────
app.post("/api/keys/dek/unwrap", (req, res) => {
  const { orgName, fileID, wrappedDEK } = req.body;
  if (!orgName || !fileID || !wrappedDEK) {
    return res.status(400).json({ error: "orgName, fileID, wrappedDEK required" });
  }

  // Rate limiting
  const lastUnwrap = unwrapTimestamps.get(fileID);
  if (lastUnwrap && (Date.now() - lastUnwrap) < COOLDOWN_MS) {
    const retry = Math.ceil((COOLDOWN_MS - (Date.now() - lastUnwrap)) / 1000);
    return res.status(429).json({ error: `Rate limited. Retry after ${retry}s`, retryAfterSeconds: retry });
  }

  const org = orgName.toLowerCase();
  try {
    const rawDEK = unwrapDEK(org, wrappedDEK);
    unwrapTimestamps.set(fileID, Date.now());

    // Cleanup old entries
    if (unwrapTimestamps.size > 10_000) {
      const cutoff = Date.now() - COOLDOWN_MS * 2;
      for (const [k, v] of unwrapTimestamps) { if (v < cutoff) unwrapTimestamps.delete(k); }
    }

    logger.info(`DEK unwrapped for file ${fileID} (org: ${orgName})`);
    return res.status(200).json({
      dekHex: rawDEK.toString("hex"),
      fileID, orgName,
      algorithm: "AES-256-GCM",
      expiresAt: new Date(Date.now() + COOLDOWN_MS).toISOString(),
      warning: "Raw key material. Use within 60 seconds and discard.",
    });
  } catch (err) {
    logger.error(`DEK unwrap error: ${err.message}`);
    return res.status(500).json({ error: err.message });
  }
});

// ── GET /api/keys/health ─────────────────────────────────────────────────────
app.get("/api/keys/health", (_req, res) => {
  const tokens = { root: "ok", org1: "ok", org2: "ok", org3: "ok" };
  res.status(200).json({
    timestamp: new Date().toISOString(),
    status: "healthy",
    tokens,
    mode: "PoC-NodeCrypto",
    note: "Prod: pkcs11js + SoftHSM2",
  });
});

// ── GET /api/keys/hierarchy ──────────────────────────────────────────────────
app.get("/api/keys/hierarchy", (_req, res) => {
  res.json({
    description: "BBG677 3-tier AES key hierarchy (PoC — Node.js crypto)",
    mode: "demo",
    levels: {
      orgKEKs: ["ORG1-KEK", "ORG2-KEK", "ORG3-KEK"],
      dek: { algorithm: "AES-256-GCM", scope: "per-file", lifetimeAfterUnwrap: "60s" },
    },
  });
});

app.listen(PORT, "0.0.0.0", () => {
  logger.info(`BBG677 HSM API (PoC mode) listening on port ${PORT}`);
});
