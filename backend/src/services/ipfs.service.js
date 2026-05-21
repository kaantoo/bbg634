/**
 * ipfs.service.js — Private IPFS swarm client
 *
 * Uses the Kubo RPC API (HTTP) to add and retrieve content.
 * Connects only to the private IPFS node (ipfs0) — no public gateway.
 *
 * API docs: https://docs.ipfs.tech/reference/kubo/rpc/
 */

import fetch from 'node-fetch';
import { FormData, Blob } from 'node-fetch';
import logger from '../utils/logger.js';

const IPFS_URL = process.env.IPFS_API_URL || 'http://localhost:5001';

/**
 * Upload bytes to IPFS.
 * @param {Buffer} content — encrypted file bytes
 * @returns {string} CID (Content Identifier)
 */
export async function ipfsAdd(content) {
  const form = new FormData();
  form.append('file', new Blob([content]), 'encrypted');

  const res = await fetch(`${IPFS_URL}/api/v0/add?pin=true&cid-version=1`, {
    method: 'POST',
    body: form,
  });

  if (!res.ok) {
    const text = await res.text();
    throw new Error(`IPFS add failed (${res.status}): ${text}`);
  }

  const data = await res.json();
  logger.info(`IPFS add: CID=${data.Hash}, size=${data.Size}`);
  return data.Hash;  // CIDv1
}

/**
 * Retrieve bytes from IPFS by CID.
 * @param {string} cid
 * @returns {Buffer}
 */
export async function ipfsCat(cid) {
  // URL-encode CID to prevent query string injection
  const res = await fetch(`${IPFS_URL}/api/v0/cat?arg=${encodeURIComponent(cid)}`, { method: 'POST' });

  if (!res.ok) {
    const text = await res.text();
    throw new Error(`IPFS cat failed (${res.status}): ${text}`);
  }

  const buf = Buffer.from(await res.arrayBuffer());
  logger.info(`IPFS cat: CID=${cid}, bytes=${buf.length}`);
  return buf;
}

/**
 * Pin a CID on this node.
 */
export async function ipfsPin(cid) {
  const res = await fetch(`${IPFS_URL}/api/v0/pin/add?arg=${encodeURIComponent(cid)}`, { method: 'POST' });
  if (!res.ok) throw new Error(`IPFS pin failed (${res.status})`);
  logger.info(`IPFS pin: CID=${cid}`);
}
