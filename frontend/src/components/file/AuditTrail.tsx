import { useEffect, useState } from 'react';
import { apiGetAuditTrail } from '../../api/client';
import { useAuth } from '../../store/auth.store';
import Spinner from '../ui/Spinner';
import type { AuditEntry } from '../../types';

const ACTION_STYLES: Record<string, string> = {
  REGISTER: 'bg-blue-900/40 text-blue-300 border-blue-700',
  DOWNLOAD:  'bg-green-900/40 text-green-300 border-green-700',
  READ:      'bg-green-900/40 text-green-300 border-green-700',
  GRANT:     'bg-yellow-900/40 text-yellow-300 border-yellow-700',
  REVOKE:    'bg-orange-900/40 text-orange-300 border-orange-700',
  DENIED:    'bg-red-900/40 text-red-300 border-red-700',
  VERIFY:    'bg-purple-900/40 text-purple-300 border-purple-700',
};

function getActionStyle(action: string): string {
  const key = Object.keys(ACTION_STYLES).find(k => action.toUpperCase().includes(k));
  return key ? ACTION_STYLES[key] : 'bg-slate-800 text-slate-300 border-slate-600';
}

interface AuditTrailProps {
  fileID: string;
  classLevel?: number;
}

export default function AuditTrail({ fileID, classLevel }: AuditTrailProps) {
  const { state } = useAuth();
  const identity = state.identity!;

  const [entries, setEntries] = useState<AuditEntry[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');

  useEffect(() => {
    let cancelled = false;
    setLoading(true);
    setError('');
    apiGetAuditTrail(identity, fileID, classLevel)
      .then(data => { if (!cancelled) { setEntries(data); setLoading(false); } })
      .catch(err => {
        if (!cancelled) {
          setError(err instanceof Error ? err.message : 'Denetim kaydı alınamadı.');
          setLoading(false);
        }
      });
    return () => { cancelled = true; };
  }, [fileID, identity]);

  if (loading) {
    return (
      <div className="flex items-center justify-center py-12">
        <Spinner className="h-8 w-8" />
      </div>
    );
  }

  if (error) {
    return (
      <div className="bg-red-900/30 border border-red-700 rounded-lg px-4 py-3 text-sm text-red-300">
        {error}
      </div>
    );
  }

  if (entries.length === 0) {
    return (
      <div className="text-center py-10 text-slate-500 text-sm">
        Henüz denetim kaydı yok.
      </div>
    );
  }

  return (
    <div className="space-y-2">
      {entries.map(entry => {
        const actionStyle = getActionStyle(entry.action);
        const dateStr = entry.timestamp
          ? new Date(entry.timestamp).toLocaleString('tr-TR', {
              day: '2-digit', month: '2-digit', year: 'numeric',
              hour: '2-digit', minute: '2-digit', second: '2-digit',
            })
          : '—';
        const shortTx = entry.txID
          ? `${entry.txID.slice(0, 12)}…${entry.txID.slice(-6)}`
          : '—';

        return (
          <div
            key={entry.entryID}
            className="bg-navy-900 border border-navy-700 rounded-lg px-4 py-3 space-y-1.5"
          >
            <div className="flex items-center justify-between gap-3">
              <span className={`text-xs font-bold px-2 py-0.5 rounded border uppercase tracking-wide ${actionStyle}`}>
                {entry.action}
              </span>
              <span className="text-xs text-slate-500">{dateStr}</span>
            </div>
            <div className="text-sm text-slate-300">
              <span className="text-slate-500 text-xs">Erişen: </span>
              {entry.accessorID}
            </div>
            {entry.details && (
              <div className="text-xs text-slate-500 italic">{entry.details}</div>
            )}
            <div className="text-xs font-mono text-slate-600 truncate" title={entry.txID}>
              Tx: {shortTx}
            </div>
          </div>
        );
      })}
    </div>
  );
}
