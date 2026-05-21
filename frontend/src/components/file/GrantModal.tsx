import { useState } from 'react';
import Modal from '../ui/Modal';
import Button from '../ui/Button';
import { apiGrantAccess, apiRevokeAccess } from '../../api/client';
import { useAuth } from '../../store/auth.store';

type Tab = 'grant' | 'revoke';

interface GrantModalProps {
  fileID: string;
  onClose: () => void;
}

export default function GrantModal({ fileID, onClose }: GrantModalProps) {
  const { state } = useAuth();
  const identity = state.identity!;

  const [tab, setTab] = useState<Tab>('grant');

  // Grant state
  const [granteeID, setGranteeID] = useState('');
  const [expiresAt, setExpiresAt] = useState('');
  const [justification, setJustification] = useState('');
  const [grantLoading, setGrantLoading] = useState(false);
  const [grantSuccess, setGrantSuccess] = useState('');
  const [grantError, setGrantError] = useState('');

  // Revoke state
  const [revokeGranteeID, setRevokeGranteeID] = useState('');
  const [reason, setReason] = useState('');
  const [revokeLoading, setRevokeLoading] = useState(false);
  const [revokeSuccess, setRevokeSuccess] = useState('');
  const [revokeError, setRevokeError] = useState('');

  async function handleGrant() {
    if (!granteeID.trim()) { setGrantError('Kullanıcı ID boş olamaz.'); return; }
    if (!justification.trim()) { setGrantError('Gerekçe zorunludur.'); return; }
    setGrantError('');
    setGrantSuccess('');
    setGrantLoading(true);
    try {
      await apiGrantAccess(identity, fileID, granteeID.trim(), expiresAt, justification.trim());
      setGrantSuccess(`${granteeID.trim()} kullanıcısına erişim verildi.`);
      setGranteeID('');
      setExpiresAt('');
      setJustification('');
    } catch (err) {
      setGrantError(err instanceof Error ? err.message : 'Erişim verilemedi.');
    } finally {
      setGrantLoading(false);
    }
  }

  async function handleRevoke() {
    if (!revokeGranteeID.trim()) { setRevokeError('Kullanıcı ID boş olamaz.'); return; }
    if (!reason.trim()) { setRevokeError('Gerekçe zorunludur.'); return; }
    setRevokeError('');
    setRevokeSuccess('');
    setRevokeLoading(true);
    try {
      await apiRevokeAccess(identity, fileID, revokeGranteeID.trim(), reason.trim());
      setRevokeSuccess(`${revokeGranteeID.trim()} kullanıcısının erişimi iptal edildi.`);
      setRevokeGranteeID('');
      setReason('');
    } catch (err) {
      setRevokeError(err instanceof Error ? err.message : 'Erişim iptal edilemedi.');
    } finally {
      setRevokeLoading(false);
    }
  }

  return (
    <Modal title="Erişim Yönetimi" onClose={onClose}>
      {/* Tabs */}
      <div className="flex gap-1 mb-5 bg-navy-900 rounded-lg p-1">
        {(['grant', 'revoke'] as Tab[]).map(t => (
          <button
            key={t}
            onClick={() => setTab(t)}
            className={`flex-1 py-2 text-sm font-medium rounded-md transition-colors ${
              tab === t
                ? 'bg-navy-700 text-white'
                : 'text-slate-400 hover:text-slate-300'
            }`}
          >
            {t === 'grant' ? 'Erişim Ver' : 'Erişimi İptal Et'}
          </button>
        ))}
      </div>

      {tab === 'grant' && (
        <div className="space-y-4">
          <div>
            <label className="block text-sm font-medium text-slate-300 mb-1.5">
              Kullanıcı ID
            </label>
            <input
              type="text"
              value={granteeID}
              onChange={e => setGranteeID(e.target.value)}
              placeholder="örn: user2"
              className="w-full bg-navy-900 border border-navy-700 rounded-lg px-3 py-2.5 text-white placeholder-slate-500 focus:outline-none focus:ring-2 focus:ring-gold focus:border-transparent text-sm"
            />
          </div>

          <div>
            <label className="block text-sm font-medium text-slate-300 mb-1.5">
              Son Geçerlilik Tarihi
            </label>
            <input
              type="datetime-local"
              value={expiresAt}
              onChange={e => setExpiresAt(e.target.value)}
              className="w-full bg-navy-900 border border-navy-700 rounded-lg px-3 py-2.5 text-white focus:outline-none focus:ring-2 focus:ring-gold focus:border-transparent text-sm"
            />
          </div>

          <div>
            <label className="block text-sm font-medium text-slate-300 mb-1.5">
              Gerekçe <span className="text-red-400">*</span>
            </label>
            <textarea
              value={justification}
              onChange={e => setJustification(e.target.value)}
              rows={3}
              placeholder="Erişim verilme gerekçesini açıklayın..."
              className="w-full bg-navy-900 border border-navy-700 rounded-lg px-3 py-2.5 text-white placeholder-slate-500 focus:outline-none focus:ring-2 focus:ring-gold focus:border-transparent text-sm resize-none"
            />
          </div>

          {grantError && (
            <div className="bg-red-900/30 border border-red-700 rounded-lg px-4 py-3 text-sm text-red-300">
              {grantError}
            </div>
          )}
          {grantSuccess && (
            <div className="bg-green-900/30 border border-green-700 rounded-lg px-4 py-3 text-sm text-green-300">
              {grantSuccess}
            </div>
          )}

          <Button
            variant="primary"
            size="md"
            loading={grantLoading}
            onClick={handleGrant}
            className="w-full"
          >
            Erişim Ver
          </Button>
        </div>
      )}

      {tab === 'revoke' && (
        <div className="space-y-4">
          <div>
            <label className="block text-sm font-medium text-slate-300 mb-1.5">
              Kullanıcı ID
            </label>
            <input
              type="text"
              value={revokeGranteeID}
              onChange={e => setRevokeGranteeID(e.target.value)}
              placeholder="örn: user2"
              className="w-full bg-navy-900 border border-navy-700 rounded-lg px-3 py-2.5 text-white placeholder-slate-500 focus:outline-none focus:ring-2 focus:ring-gold focus:border-transparent text-sm"
            />
          </div>

          <div>
            <label className="block text-sm font-medium text-slate-300 mb-1.5">
              İptal Gerekçesi <span className="text-red-400">*</span>
            </label>
            <textarea
              value={reason}
              onChange={e => setReason(e.target.value)}
              rows={3}
              placeholder="Erişim iptalinin gerekçesini açıklayın..."
              className="w-full bg-navy-900 border border-navy-700 rounded-lg px-3 py-2.5 text-white placeholder-slate-500 focus:outline-none focus:ring-2 focus:ring-gold focus:border-transparent text-sm resize-none"
            />
          </div>

          {revokeError && (
            <div className="bg-red-900/30 border border-red-700 rounded-lg px-4 py-3 text-sm text-red-300">
              {revokeError}
            </div>
          )}
          {revokeSuccess && (
            <div className="bg-green-900/30 border border-green-700 rounded-lg px-4 py-3 text-sm text-green-300">
              {revokeSuccess}
            </div>
          )}

          <Button
            variant="danger"
            size="md"
            loading={revokeLoading}
            onClick={handleRevoke}
            className="w-full"
          >
            Erişimi İptal Et
          </Button>
        </div>
      )}
    </Modal>
  );
}
