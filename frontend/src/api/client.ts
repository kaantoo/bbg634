import type { FileRecord, AuditEntry } from '../types';

const BASE = '/api';

function identityHeader(identity: { mspId: string; userId: string; clearance: string }) {
  return { 'X-Identity': JSON.stringify(identity) };
}

export async function apiLogin(mspId: string, userId: string, clearance: string) {
  const res = await fetch(`${BASE}/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ mspId, userId, clearance }),
  });
  if (!res.ok) throw new Error((await res.json()).error ?? 'Login failed');
  return res.json();
}

export async function apiUpload(
  identity: { mspId: string; userId: string; clearance: string },
  file: File,
  classLevel: number,
  ownerID: string
): Promise<{ fileID: string; cid: string; classLabel: string; elapsedMs: number }> {
  const form = new FormData();
  form.append('file', file);
  form.append('classLevel', classLevel.toString());
  form.append('ownerID', ownerID);
  const res = await fetch(`${BASE}/files/upload`, {
    method: 'POST',
    headers: identityHeader(identity),
    body: form,
  });
  if (!res.ok) throw new Error((await res.json()).error ?? 'Upload failed');
  return res.json();
}

export async function apiGetSharedFiles(
  identity: { mspId: string; userId: string; clearance: string }
): Promise<FileRecord[]> {
  const res = await fetch(`${BASE}/files/shared`, {
    headers: identityHeader(identity),
  });
  if (!res.ok) return [];
  const data = await res.json();
  return Array.isArray(data) ? data : [];
}

export async function apiGetFiles(
  identity: { mspId: string; userId: string; clearance: string },
  ownerID: string,
  classLevel: number
): Promise<FileRecord[]> {
  const res = await fetch(`${BASE}/files?ownerID=${encodeURIComponent(ownerID)}&classLevel=${classLevel}`, {
    headers: identityHeader(identity),
  });
  if (!res.ok) return [];
  const data = await res.json();
  return Array.isArray(data) ? data : (data.records ?? []);
}

export async function apiGrantAccess(
  identity: { mspId: string; userId: string; clearance: string },
  fileID: string,
  granteeID: string,
  expiresAt: string,
  justification: string
) {
  const res = await fetch(`${BASE}/files/${fileID}/grant`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', ...identityHeader(identity) },
    body: JSON.stringify({ granteeID, expiresAt, justification }),
  });
  if (!res.ok) throw new Error((await res.json()).error ?? 'Grant failed');
  return res.json();
}

export async function apiRevokeAccess(
  identity: { mspId: string; userId: string; clearance: string },
  fileID: string,
  granteeID: string,
  reason: string
) {
  const res = await fetch(`${BASE}/files/${fileID}/revoke`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', ...identityHeader(identity) },
    body: JSON.stringify({ granteeID, reason }),
  });
  if (!res.ok) throw new Error((await res.json()).error ?? 'Revoke failed');
  return res.json();
}

export async function apiVerifyIntegrity(
  identity: { mspId: string; userId: string; clearance: string },
  fileID: string,
  hash: string
): Promise<{ integrityMatch: boolean }> {
  const res = await fetch(`${BASE}/files/${fileID}/verify?hash=${encodeURIComponent(hash)}`, {
    headers: identityHeader(identity),
  });
  if (!res.ok) throw new Error((await res.json()).error ?? 'Verify failed');
  return res.json();
}

export async function apiGetAuditTrail(
  identity: { mspId: string; userId: string; clearance: string },
  fileID: string,
  classLevel?: number
): Promise<AuditEntry[]> {
  const qs = classLevel ? `?classLevel=${classLevel}` : '';
  const res = await fetch(`${BASE}/audit/${fileID}${qs}`, {
    headers: identityHeader(identity),
  });
  if (!res.ok) return [];
  const data = await res.json();
  return data.entries ?? [];
}

export async function apiDownload(
  identity: { mspId: string; userId: string; clearance: string },
  fileID: string,
  fallbackName?: string
) {
  const res = await fetch(`${BASE}/files/${fileID}/download`, {
    headers: identityHeader(identity),
  });
  if (!res.ok) throw new Error((await res.json()).error ?? 'Download failed');
  // Use server-provided filename from Content-Disposition, fallback to provided name
  const disposition = res.headers.get('Content-Disposition');
  const match = disposition?.match(/filename="([^"]+)"/);
  const fileName = match?.[1] || fallbackName || fileID;
  const blob = await res.blob();
  const url  = URL.createObjectURL(blob);
  const a    = document.createElement('a');
  a.href = url; a.download = fileName; a.click();
  URL.revokeObjectURL(url);
}
