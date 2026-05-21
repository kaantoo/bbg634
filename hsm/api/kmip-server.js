"use strict";
/**
 * kmip-server.js — BBG677 KMIP-like Key Management REST API
 *
 * Endpoints:
 *   POST /api/keys/dek/generate          — generate + wrap DEK for a file
 *   POST /api/keys/dek/unwrap            — unwrap DEK for authorized download
 *   GET  /api/keys/health                — HSM token health status
 *   GET  /api/keys/hierarchy             — describe the key hierarchy (no secrets)
 *
 * Authentication: In PoC, caller presents orgName + fileID.
 * Production: mutual TLS + Fabric client cert validation.
 */

const express = require("express");
const { v4: uuidv4 } = require("uuid");
const { KeyHierarchyManager } = require("./key-hierarchy");
const logger = require("./logger");

const app  = express();
const PORT = parseInt(process.env.PORT || "3200", 10);
const khm  = new KeyHierarchyManager();

app.use(express.json());

// ── Request logging middleware ──────────────────────────────────────────────
app.use((req, _res, next) => {
  logger.info(`${req.method} ${req.path} — from ${req.ip}`);
  next();
});

// ── POST /api/keys/dek/generate ────────────────────────────────────────────
// Body: { orgName, fileID, classLevel }
// Returns: { wrappedDEK: "<base64>", fileID, orgName, algorithm: "AES-256-GCM" }
app.post("/api/keys/dek/generate", async (req, res) => {
  const { orgName, fileID, classLevel } = req.body;

  if (!orgName || !fileID) {
    return res.status(400).json({ error: "orgName and fileID are required" });
  }

  const validOrgs = ["org1", "org2", "org3"];
  if (!validOrgs.includes(orgName.toLowerCase())) {
    return res.status(400).json({ error: `Invalid orgName. Must be one of: ${validOrgs.join(", ")}` });
  }

  const fipsLevel = classLevel >= 3 ? "L3" : "L2";
  logger.info(`DEK generate request: fileID=${fileID}, org=${orgName}, class=${classLevel}, FIPS=${fipsLevel}`);

  try {
    const wrappedDEK = await khm.generateAndWrapDEK(orgName.toLowerCase(), fileID);
    return res.status(201).json({
      wrappedDEK,
      fileID,
      orgName,
      algorithm: "AES-256-GCM",
      wrappingAlgorithm: "AES-KWP",
      fipsLevel,
      timestamp: new Date().toISOString(),
    });
  } catch (err) {
    logger.error(`DEK generate failed for ${fileID}: ${err.message}`);
    return res.status(500).json({ error: err.message });
  }
});

// ── Server-side unwrap rate limiter ───────────────────────────────────────
// Tracks last unwrap time per fileID — enforces 60-second cooldown server-side.
const unwrapTimestamps = new Map();
const UNWRAP_COOLDOWN_MS = 60_000;

// ── POST /api/keys/dek/unwrap ──────────────────────────────────────────────
// Body: { orgName, fileID, wrappedDEK }
// Returns: { dekHex: "<64-char hex>", fileID, expiresAt }
// WARNING: raw key bytes returned — caller must use and discard immediately.
app.post("/api/keys/dek/unwrap", async (req, res) => {
  const { orgName, fileID, wrappedDEK } = req.body;

  if (!orgName || !fileID || !wrappedDEK) {
    return res.status(400).json({ error: "orgName, fileID, and wrappedDEK are required" });
  }

  // Server-side TTL enforcement: reject if same fileID was unwrapped within cooldown window
  const lastUnwrap = unwrapTimestamps.get(fileID);
  if (lastUnwrap && (Date.now() - lastUnwrap) < UNWRAP_COOLDOWN_MS) {
    const retryAfter = Math.ceil((UNWRAP_COOLDOWN_MS - (Date.now() - lastUnwrap)) / 1000);
    logger.warn(`DEK unwrap rate-limited for fileID=${fileID}, retry in ${retryAfter}s`);
    return res.status(429).json({
      error: `DEK unwrap rate-limited. Retry after ${retryAfter} seconds.`,
      retryAfterSeconds: retryAfter,
    });
  }

  logger.info(`DEK unwrap request: fileID=${fileID}, org=${orgName}`);

  try {
    const rawDEK = await khm.unwrapDEKForDecrypt(orgName.toLowerCase(), wrappedDEK);

    // Record timestamp for rate limiting
    unwrapTimestamps.set(fileID, Date.now());
    // Clean up old entries to prevent memory growth
    if (unwrapTimestamps.size > 10_000) {
      const cutoff = Date.now() - UNWRAP_COOLDOWN_MS * 2;
      for (const [k, v] of unwrapTimestamps) { if (v < cutoff) unwrapTimestamps.delete(k); }
    }

    const expiresAt = new Date(Date.now() + UNWRAP_COOLDOWN_MS).toISOString();

    return res.status(200).json({
      dekHex: rawDEK.toString("hex"),
      fileID,
      orgName,
      algorithm: "AES-256-GCM",
      expiresAt,
      warning: "Raw key material. Use within 60 seconds and discard. Never log or persist.",
    });
  } catch (err) {
    logger.error(`DEK unwrap failed for ${fileID}: ${err.message}`);
    return res.status(500).json({ error: err.message });
  }
});

// ── GET /api/keys/health ───────────────────────────────────────────────────
app.get("/api/keys/health", async (_req, res) => {
  try {
    const tokens = await khm.healthCheck();
    const allOk  = Object.values(tokens).every((v) => v === "ok");
    return res.status(allOk ? 200 : 503).json({
      timestamp: new Date().toISOString(),
      status: allOk ? "healthy" : "degraded",
      tokens,
      pkcs11Lib: process.env.PKCS11_LIB,
    });
  } catch (err) {
    return res.status(503).json({ status: "unhealthy", error: err.message });
  }
});

// ── GET /api/keys/hierarchy ────────────────────────────────────────────────
app.get("/api/keys/hierarchy", (_req, res) => {
  res.json({
    description: "BBG677 3-tier AES key hierarchy (FIPS 140-3 simulation)",
    levels: {
      rootKEK: {
        label: "BBG677-ROOT-KEK",
        token: "BBG677-ROOT",
        algorithm: "AES-256",
        extractable: false,
        fipsLevel: "L3-simulation",
        note: "Root key — never leaves SoftHSM",
      },
      orgKEKs: ["BBG677-ORG1-KEK", "BBG677-ORG2-KEK", "BBG677-ORG3-KEK"].map((label) => ({
        label,
        algorithm: "AES-256",
        extractable: false,
        wrappedByRootKEK: true,
        fipsLevel: "L2/L3-simulation",
      })),
      dek: {
        algorithm: "AES-256-GCM",
        scope: "per-file, one-time",
        wrappedByOrgKEK: true,
        storedIn: "Hyperledger Fabric PDC (ledger)",
        lifetimeAfterUnwrap: "60 seconds",
      },
    },
  });
});

// ── Start ──────────────────────────────────────────────────────────────────
khm.initialize();
app.listen(PORT, "0.0.0.0", () => {
  logger.info(`BBG677 HSM/KMIP API listening on port ${PORT}`);
  logger.info(`PKCS#11 library: ${process.env.PKCS11_LIB}`);
});

// Graceful shutdown
process.on("SIGTERM", () => { khm.close(); process.exit(0); });
process.on("SIGINT",  () => { khm.close(); process.exit(0); });
