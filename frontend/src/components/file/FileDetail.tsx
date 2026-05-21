import { useState, type ReactNode } from 'react';
import Modal from '../ui/Modal';
import Button from '../ui/Button';
import ClassificationBadge from '../ui/ClassificationBadge';
import AuditTrail from './AuditTrail';
import GrantModal from './GrantModal';
import { apiVerifyIntegrity, apiDownload } from '../../api/client';
import { useAuth } from '../../store/auth.store';
import type { FileRecord } from '../../types';

type Tab = 'info' | 'audit';

interface FileDetailProps {
  file: FileRecord;
  onClose: () => void;
}

export default function FileDetail({ file, onClose }: FileDetailProps) {
  const { state } = useAuth();
  const identity = state.identity!;

  const [tab, setTab] = useState<Tab>('info');
  const [verifyResult, setVerifyResult] = useState<boolean | null>(null);
  const [verifyLoading, setVerifyLoading] = useState(false);
  const [verifyError, setVerifyError] = useState('');
  const [downloadLoading, setDownloadLoading] = useState(false);
  const [downloadError, setDownloadError] = useState('');
  const [showGrantModal, setShowGrantModal] = useState(false);

  async function handleVerify() {
    setVerifyError('');
    setVerifyResult(null);
    setVerifyLoading(true);
    try {
      // Pass sha256 if available; backend falls back to keystore if not
      const result = await apiVerifyIntegrity(identity, file.fileID, file.sha256 || '');
      setVerifyResult(result.integrityMatch);
    } catch (err) {
      setVerifyError(err instanceof Error ? err.message : 'Doğrulama başarısız.');
    } finally {
      setVerifyLoading(false);
    }
  }

  async function handleDownload() {
    setDownloadLoading(true);
    setDownloadError('');
    try {
      await apiDownload(identity, file.fileID, file.filename || file.fileID);
    } catch (err) {
      setDownloadError(err instanceof Error ? err.message : 'İndirme başarısız.');
    } finally {
      setDownloadLoading(false);
    }
  }

  const registeredDate = file.registeredAt
    ? new Date(file.registeredAt).toLocaleString('tr-TR', {
        day: '2-digit', month: '2-digit', year: 'numeric',
        hour: '2-digit', minute: '2-digit',
      })
    : '—';

  const documentDate = file.timestamp
    ? new Date(file.timestamp).toLocaleString('tr-TR', {
        day: '2-digit', month: '2-digit', year: 'numeric',
        hour: '2-digit', minute: '2-digit',
      })
    : '—';

  return (
    <>
      <Modal title="Dosya Detayı" onClose={onClose} wide>
        {/* Tabs */}
        <div className="flex gap-1 mb-5 bg-navy-900 rounded-lg p-1">
          {(['info', 'audit'] as Tab[]).map(t => (
            <button
              key={t}
              onClick={() => setTab(t)}
              className={`flex-1 py-2 text-sm font-medium rounded-md transition-colors ${
                tab === t
                  ? 'bg-navy-700 text-white'
                  : 'text-slate-400 hover:text-slate-300'
              }`}
            >
              {t === 'info' ? 'Bilgiler' : 'Denetim İzi'}
            </button>
          ))}
        </div>

        {tab === 'info' && (
          <div className="space-y-5">
            {/* Metadata Grid */}
            <div className="grid grid-cols-2 gap-3">
              <MetaField label="Dosya ID">
                <span className="font-mono text-xs break-all">{file.fileID}</span>
              </MetaField>
              <MetaField label="Sınıflandırma">
                <ClassificationBadge level={file.classLevel} />
              </MetaField>
              <MetaField label="Sahip">
                <span className="text-sm">{file.ownerID}</span>
              </MetaField>
              <MetaField label="Kaydeden">
                <span className="text-sm">{file.registeredBy || '—'}</span>
              </MetaField>
              <MetaField label="Kayıt Tarihi">
                <span className="text-sm">{registeredDate}</span>
              </MetaField>
              <MetaField label="Belge Tarihi">
                <span className="text-sm">{documentDate}</span>
              </MetaField>
              {file.sha256 && (
                <MetaField label="SHA-256 Hash" wide>
                  <span className="font-mono text-xs break-all text-slate-400">{file.sha256}</span>
                </MetaField>
              )}
              {file.cid && (
                <MetaField label="IPFS CID" wide>
                  <span className="font-mono text-xs break-all text-slate-400">{file.cid}</span>
                </MetaField>
              )}
            </div>

            {/* Integrity Check */}
            <div className="bg-navy-900 border border-navy-700 rounded-xl p-4 space-y-3">
              <h3 className="text-sm font-semibold text-slate-300">Bütünlük Doğrulama</h3>
              <p className="text-xs text-slate-500">
                Dosyanın blockchain'deki kaydı ile IPFS'teki içeriğinin eşleştiğini kriptografik olarak doğrular.
              </p>
              <Button
                variant="secondary"
                size="sm"
                loading={verifyLoading}
                onClick={handleVerify}
                disabled={!file.sha256}
              >
                Bütünlüğü Doğrula
              </Button>
              {verifyError && (
                <div className="text-sm text-red-400">{verifyError}</div>
              )}
              {verifyResult !== null && (
                <div className={`flex items-center gap-2 text-sm font-medium ${verifyResult ? 'text-green-400' : 'text-red-400'}`}>
                  <span className="text-lg">{verifyResult ? '✅' : '❌'}</span>
                  {verifyResult ? 'Bütünlük doğrulandı — dosya değiştirilmemiş' : 'Bütünlük doğrulanamadı — dosya manipüle edilmiş olabilir'}
                </div>
              )}
            </div>

            {/* Action Buttons */}
            {downloadError && (
              <div className="bg-red-900/30 border border-red-700 rounded-lg px-3 py-2 text-sm text-red-300">
                {downloadError}
              </div>
            )}
            <div className="flex gap-3 pt-1">
              <Button
                variant="secondary"
                size="md"
                loading={downloadLoading}
                onClick={handleDownload}
                className="flex-1"
              >
                İndir
              </Button>
              <Button
                variant="primary"
                size="md"
                onClick={() => setShowGrantModal(true)}
                className="flex-1"
              >
                Erişim Yönet
              </Button>
            </div>
          </div>
        )}

        {tab === 'audit' && <AuditTrail fileID={file.fileID} classLevel={file.classLevel} />}
      </Modal>

      {showGrantModal && (
        <GrantModal fileID={file.fileID} onClose={() => setShowGrantModal(false)} />
      )}
    </>
  );
}

function MetaField({
  label, children, wide,
}: {
  label: string;
  children: ReactNode;
  wide?: boolean;
}) {
  return (
    <div className={`bg-navy-900 border border-navy-700 rounded-lg p-3 ${wide ? 'col-span-2' : ''}`}>
      <div className="text-xs text-slate-500 uppercase tracking-wider mb-1">{label}</div>
      <div className="text-white">{children}</div>
    </div>
  );
}
