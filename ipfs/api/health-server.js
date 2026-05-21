/**
 * BBG677 Phase 2 — IPFS Cluster Health Server
 * Node.js 20 / Express — uses built-in fetch (no node-fetch needed)
 *
 * Endpoints:
 *   GET /health        — overall health of all 3 IPFS nodes
 *   GET /health/ipfs0  — health of node 0 only
 *   GET /health/ipfs1  — health of node 1 only
 *   GET /health/ipfs2  — health of node 2 only
 *
 * Environment variables:
 *   PORT       (default 3100)
 *   IPFS0_URL  (default http://ipfs0:5001)
 *   IPFS1_URL  (default http://ipfs1:5001)
 *   IPFS2_URL  (default http://ipfs2:5001)
 */

import express from "express";

const app = express();
const PORT = parseInt(process.env.PORT ?? "3100", 10);

// Node definitions — URL comes from environment (Docker Compose sets these)
const NODE_CONFIG = [
  { name: "ipfs0", url: process.env.IPFS0_URL ?? "http://ipfs0:5001" },
  { name: "ipfs1", url: process.env.IPFS1_URL ?? "http://ipfs1:5001" },
  { name: "ipfs2", url: process.env.IPFS2_URL ?? "http://ipfs2:5001" },
];

// ── Helpers ────────────────────────────────────────────────────────────────────

/** Fetch JSON from an IPFS API endpoint. Returns null on any error. */
async function ipfsFetch(baseUrl, path, timeoutMs = 5000) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    const res = await fetch(`${baseUrl}/api/v0${path}`, {
      method: "POST",   // Kubo API requires POST for most endpoints
      signal: controller.signal,
    });
    if (!res.ok) return null;
    return await res.json();
  } catch {
    return null;
  } finally {
    clearTimeout(timer);
  }
}

/**
 * Check health of a single IPFS node.
 * Returns a NodeHealth object.
 */
async function checkNode(name, baseUrl) {
  const [idData, versionData, peersData, pinsData] = await Promise.all([
    ipfsFetch(baseUrl, "/id"),
    ipfsFetch(baseUrl, "/version"),
    ipfsFetch(baseUrl, "/swarm/peers"),
    ipfsFetch(baseUrl, "/pin/ls?type=recursive"),
  ]);

  const reachable = idData !== null;

  // Count peers — Kubo returns { Peers: [...] } or { Peers: null }
  const peers =
    reachable && peersData?.Peers ? peersData.Peers.length : 0;

  // Count pins — Kubo returns { Keys: { "<cid>": { Type: "recursive" } } }
  const pins =
    reachable && pinsData?.Keys ? Object.keys(pinsData.Keys).length : 0;

  const status = !reachable
    ? "unhealthy"
    : peers === 0
    ? "degraded"
    : "healthy";

  return {
    status,
    peerId: idData?.ID ?? null,
    version: versionData?.Version ?? null,
    peers,
    pins,
    agentVersion: idData?.AgentVersion ?? null,
    url: baseUrl,
  };
}

/**
 * Derive overall cluster health from individual node statuses.
 * healthy  — all nodes healthy
 * degraded — at least one node degraded (0 peers) but none unreachable
 * unhealthy — at least one node unreachable
 */
function deriveOverall(nodeResults) {
  const statuses = Object.values(nodeResults).map((n) => n.status);
  if (statuses.every((s) => s === "healthy")) return "healthy";
  if (statuses.some((s) => s === "unhealthy")) return "unhealthy";
  return "degraded";
}

// ── Routes ─────────────────────────────────────────────────────────────────────

/** GET /health — all nodes */
app.get("/health", async (_req, res) => {
  const results = await Promise.all(
    NODE_CONFIG.map(({ name, url }) => checkNode(name, url))
  );

  const nodes = {};
  NODE_CONFIG.forEach(({ name }, i) => {
    nodes[name] = results[i];
  });

  const overall = deriveOverall(nodes);
  const httpStatus = overall === "unhealthy" ? 503 : 200;

  res.status(httpStatus).json({
    timestamp: new Date().toISOString(),
    overall,
    nodes,
  });
});

/** GET /health/:node — single node */
app.get("/health/:node", async (req, res) => {
  const nodeName = req.params.node;
  const config = NODE_CONFIG.find((n) => n.name === nodeName);

  if (!config) {
    return res.status(404).json({
      error: `Unknown node '${nodeName}'. Valid nodes: ${NODE_CONFIG.map((n) => n.name).join(", ")}`,
    });
  }

  const result = await checkNode(config.name, config.url);
  const httpStatus = result.status === "unhealthy" ? 503 : 200;

  res.status(httpStatus).json({
    timestamp: new Date().toISOString(),
    node: config.name,
    ...result,
  });
});

/** GET / — redirect to /health */
app.get("/", (_req, res) => {
  res.redirect("/health");
});

// ── Start ──────────────────────────────────────────────────────────────────────

app.listen(PORT, "0.0.0.0", () => {
  console.log(`[BBG677-HEALTH] Listening on port ${PORT}`);
  console.log(`[BBG677-HEALTH] Monitoring nodes:`);
  NODE_CONFIG.forEach(({ name, url }) => {
    console.log(`  ${name}: ${url}`);
  });
});
