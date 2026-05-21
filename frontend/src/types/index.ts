export type ClearanceLevel = 'HO' | 'OZEL' | 'GIZLI' | 'COKGIZLI';
export type ClassLevel = 1 | 2 | 3 | 4;
export type ClassLabel = 'HIZMETE-OZEL' | 'OZEL' | 'GIZLI' | 'COK-GIZLI';

export interface Identity {
  mspId: string;
  userId: string;
  clearance: ClearanceLevel;
  clearanceLevel: ClassLevel;
}

export interface FileRecord {
  fileID: string;
  classLabel: ClassLabel;
  classLevel: ClassLevel;
  ownerID: string;
  timestamp: string;
  registeredBy: string;
  registeredAt: string;
  sha256?: string;
  cid?: string;
  filename?: string;
}

export interface AccessGrant {
  grantID: string;
  fileID: string;
  granteeID: string;
  grantedBy: string;
  expiresAt: string;
  justification: string;
  grantedAt: string;
  revoked: boolean;
  revokeReason?: string;
}

export interface AuditEntry {
  entryID: string;
  fileID: string;
  accessorID: string;
  action: string;
  timestamp: string;
  txID: string;
  details?: string;
}

export const CLASS_LEVEL_MAP: Record<ClassLabel, ClassLevel> = {
  'HIZMETE-OZEL': 1, 'OZEL': 2, 'GIZLI': 3, 'COK-GIZLI': 4,
};

export const CLASS_LABEL_MAP: Record<ClassLevel, ClassLabel> = {
  1: 'HIZMETE-OZEL', 2: 'OZEL', 3: 'GIZLI', 4: 'COK-GIZLI',
};

export const CLASS_DISPLAY: Record<ClassLevel, string> = {
  1: 'Hizmete Özel', 2: 'Özel', 3: 'Gizli', 4: 'Çok Gizli',
};
