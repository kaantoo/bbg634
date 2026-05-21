import { useState, useEffect, useCallback } from 'react';
import { Routes, Route } from 'react-router-dom';
import Sidebar from '../layout/Sidebar';
import TopBar from '../layout/TopBar';
import FileCard from './FileCard';
import FileDetail from '../file/FileDetail';
import UploadModal from '../upload/UploadModal';
import Spinner from '../ui/Spinner';
import Button from '../ui/Button';
import ClassificationBadge from '../ui/ClassificationBadge';
import { apiGetFiles, apiGetSharedFiles, apiDownload, apiGetAuditTrail } from '../../api/client';
import { useAuth } from '../../store/auth.store';
import type { FileRecord, AuditEntry, ClassLevel } from '../../types';

// ─── File Grid ───────────────────────────────────────────────────────────────

function FileGrid() {
  const { state } = useAuth();
  const identity = state.identity!;

  const maxLevel = identity.clearanceLevel as ClassLevel;
  const levels: ClassLevel[] = ([1, 2, 3, 4] as ClassLevel[]).filter(l => l <= maxLevel);

  const [filter, setFilter] = useState<ClassLevel | 'all'>('all');
  const [files, setFiles] = useState<FileRecord[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [selectedFile, setSelectedFile] = useState<FileRecord | null>(null);
  const [showUpload, setShowUpload] = useState(false);
  const [downloadingId, setDownloadingId] = useState<string | null>(null);
  const [downloadError, setDownloadError] = useState('');

  const fetchFiles = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const requests = levels.map(l => apiGetFiles(identity, identity.userId, l));
      const results = await Promise.all(requests);
      const merged = results.flat();
      const seen = new Set<string>();
      const unique = merged.filter(f => {
        if (seen.has(f.fileID)) return false;
        seen.add(f.fileID);
        return true;
      });
      setFiles(unique);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Dosyalar yüklenemedi.');
    } finally {
      setLoading(false);
    }
  }, [identity]); // eslint-disable-line react-hooks/exhaustive-deps

  useEffect(() => { fetchFiles(); }, [fetchFiles]);

  const displayed = filter === 'all' ? files : files.filter(f => f.classLevel === filter);

  async function handleDownload(file: FileRecord) {
    setDownloadingId(file.fileID);
    setDownloadError('');
    try {
      await apiDownload(identity, file.fileID, file.filename || file.fileID);
    } catch (err) {
      setDownloadError(err instanceof Error ? err.message : 'İndirme başarısız.');
    } finally {
      setDownloadingId(null);
    }
  }

  const uploadAction = (
    <Button variant="primary" size="sm" onClick={() => setShowUpload(true)}>
      + Dosya Yükle
    </Button>
  );

  return (
    <>
      <div className="flex flex-col h-full">
        <TopBar title="Dosyalarım" action={uploadAction} />
        <div className="flex-1 overflow-y-auto p-6 space-y-5">
          {/* Filter Bar */}
          <div className="flex flex-wrap gap-2 items-center">
            <button
              onClick={() => setFilter('all')}
              className={`px-3 py-1.5 rounded-lg text-xs font-medium transition-colors border ${
                filter === 'all'
                  ? 'bg-navy-700 text-white border-navy-600'
                  : 'text-slate-400 border-navy-700 hover:border-navy-600 hover:text-slate-300'
              }`}
            >
              Tümü ({files.length})
            </button>
            {levels.map(l => {
              const count = files.filter(f => f.classLevel === l).length;
              return (
                <button
                  key={l}
                  onClick={() => setFilter(l)}
                  className={`flex items-center gap-1.5 px-2.5 py-1 rounded-lg text-xs border transition-colors ${
                    filter === l ? 'bg-navy-700 border-navy-600' : 'border-navy-700 hover:border-navy-600'
                  }`}
                >
                  <ClassificationBadge level={l} />
                  <span className="text-slate-400">({count})</span>
                </button>
              );
            })}
            <button
              onClick={fetchFiles}
              className="ml-auto text-xs text-slate-500 hover:text-slate-300 transition-colors px-2 py-1 rounded"
              title="Yenile"
            >
              ↻ Yenile
            </button>
          </div>

          {/* Download error */}
          {downloadError && (
            <div className="bg-red-900/30 border border-red-700 rounded-lg px-4 py-3 text-sm text-red-300 flex justify-between items-center">
              <span>{downloadError}</span>
              <button onClick={() => setDownloadError('')} className="text-red-400 hover:text-red-200 ml-4">✕</button>
            </div>
          )}

          {/* Content */}
          {loading && (
            <div className="flex items-center justify-center py-20">
              <Spinner className="h-10 w-10" />
            </div>
          )}
          {!loading && error && (
            <div className="bg-red-900/30 border border-red-700 rounded-lg px-4 py-3 text-sm text-red-300">
              {error}
            </div>
          )}
          {!loading && !error && displayed.length === 0 && (
            <div className="text-center py-20 text-slate-500">
              <div className="text-4xl mb-3">📭</div>
              <div className="text-sm">Henüz dosya yok.</div>
              <div className="text-xs mt-2 text-slate-600">Yükle butonuna basarak dosya ekleyin.</div>
            </div>
          )}
          {!loading && !error && displayed.length > 0 && (
            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-4 gap-4">
              {displayed.map(file => (
                <FileCard
                  key={file.fileID}
                  file={file}
                  onDetail={setSelectedFile}
                  onDownload={handleDownload}
                  downloadLoading={downloadingId === file.fileID}
                />
              ))}
            </div>
          )}
        </div>
      </div>

      {selectedFile && (
        <FileDetail file={selectedFile} onClose={() => setSelectedFile(null)} />
      )}
      {showUpload && (
        <UploadModal
          onClose={() => {
            setShowUpload(false);
            fetchFiles();
          }}
        />
      )}
    </>
  );
}

// ─── Shared Page ─────────────────────────────────────────────────────────────

function SharedPage() {
  const { state } = useAuth();
  const identity = state.identity!;

  const [files, setFiles] = useState<FileRecord[]>([]);
  const [loading, setLoading] = useState(true);
  const [selectedFile, setSelectedFile] = useState<FileRecord | null>(null);
  const [downloadingId, setDownloadingId] = useState<string | null>(null);

  useEffect(() => {
    setLoading(true);
    apiGetSharedFiles(identity)
      .then(setFiles)
      .finally(() => setLoading(false));
  }, [identity]); // eslint-disable-line react-hooks/exhaustive-deps

  async function handleDownload(file: FileRecord) {
    setDownloadingId(file.fileID);
    try { await apiDownload(identity, file.fileID, file.filename || file.fileID); }
    catch (err) { console.error(err); }
    finally { setDownloadingId(null); }
  }

  return (
    <>
      <div className="flex flex-col h-full">
        <TopBar title="Paylaşılanlar" />
        <div className="flex-1 overflow-y-auto p-6">
          {loading && <div className="flex items-center justify-center py-20"><Spinner className="h-10 w-10" /></div>}
          {!loading && files.length === 0 && (
            <div className="text-center py-20 text-slate-500">
              <div className="text-4xl mb-3">🤝</div>
              <div className="text-sm">Henüz paylaşılan dosya yok.</div>
              <div className="text-xs mt-2 text-slate-600">Başka kullanıcılar size erişim verdiğinde burada görünür.</div>
            </div>
          )}
          {!loading && files.length > 0 && (
            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-4 gap-4">
              {files.map(file => (
                <FileCard key={file.fileID} file={file} onDetail={setSelectedFile} onDownload={handleDownload} downloadLoading={downloadingId === file.fileID} />
              ))}
            </div>
          )}
        </div>
      </div>
      {selectedFile && <FileDetail file={selectedFile} onClose={() => setSelectedFile(null)} />}
    </>
  );
}

// ─── Audit Page ───────────────────────────────────────────────────────────────

function AuditPage() {
  const { state } = useAuth();
  const identity = state.identity!;

  const maxLevel = identity.clearanceLevel as ClassLevel;
  const levels: ClassLevel[] = ([1, 2, 3, 4] as ClassLevel[]).filter(l => l <= maxLevel);

  const [entries, setEntries] = useState<(AuditEntry & { classLevel: number })[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');

  useEffect(() => {
    let cancelled = false;
    (async () => {
      setLoading(true);
      setError('');
      try {
        const fileRequests = levels.map(l => apiGetFiles(identity, identity.userId, l));
        const fileResults = await Promise.all(fileRequests);
        const allFiles = fileResults.flat();
        const seen = new Set<string>();
        const unique = allFiles.filter(f => { if (seen.has(f.fileID)) return false; seen.add(f.fileID); return true; });

        const auditRequests = unique.map(f => apiGetAuditTrail(identity, f.fileID, f.classLevel).then(es => es.map(e => ({ ...e, classLevel: f.classLevel }))));
        const auditResults = await Promise.allSettled(auditRequests);
        const combined = auditResults.flatMap(r => r.status === 'fulfilled' ? r.value : []);
        combined.sort((a, b) => new Date(b.timestamp).getTime() - new Date(a.timestamp).getTime());
        if (!cancelled) setEntries(combined);
      } catch (err) {
        if (!cancelled) setError(err instanceof Error ? err.message : 'Denetim kaydı alınamadı.');
      } finally {
        if (!cancelled) setLoading(false);
      }
    })();
    return () => { cancelled = true; };
  }, [identity]); // eslint-disable-line react-hooks/exhaustive-deps

  const ACTION_STYLES: Record<string, string> = {
    REGISTER: 'bg-blue-900/40 text-blue-300 border-blue-700',
    DOWNLOAD: 'bg-green-900/40 text-green-300 border-green-700',
    READ:     'bg-green-900/40 text-green-300 border-green-700',
    GRANT:    'bg-yellow-900/40 text-yellow-300 border-yellow-700',
    REVOKE:   'bg-orange-900/40 text-orange-300 border-orange-700',
    DENIED:   'bg-red-900/40 text-red-300 border-red-700',
    VERIFY:   'bg-purple-900/40 text-purple-300 border-purple-700',
  };

  return (
    <div className="flex flex-col h-full">
      <TopBar title="Denetim İzi" />
      <div className="flex-1 overflow-y-auto p-6">
        {loading && (
          <div className="flex items-center justify-center py-20">
            <Spinner className="h-10 w-10" />
          </div>
        )}
        {!loading && error && (
          <div className="bg-red-900/30 border border-red-700 rounded-lg px-4 py-3 text-sm text-red-300">{error}</div>
        )}
        {!loading && !error && entries.length === 0 && (
          <div className="text-center py-20 text-slate-500">
            <div className="text-4xl mb-3">📋</div>
            <div className="text-sm">Henüz denetim kaydı yok.</div>
            <div className="text-xs mt-2 text-slate-600">Dosya yüklendikçe ve erişildikçe buraya kaydedilir.</div>
          </div>
        )}
        {!loading && !error && entries.length > 0 && (
          <div className="space-y-2 max-w-3xl mx-auto">
            <div className="text-xs text-slate-500 mb-3">{entries.length} kayıt — en yeniden en eskiye</div>
            {entries.map((entry, i) => {
              const styleKey = Object.keys(ACTION_STYLES).find(k => entry.action?.toUpperCase().includes(k)) ?? '';
              const style = ACTION_STYLES[styleKey] ?? 'bg-slate-800 text-slate-300 border-slate-600';
              const dateStr = entry.timestamp ? new Date(entry.timestamp).toLocaleString('tr-TR', { day: '2-digit', month: '2-digit', year: 'numeric', hour: '2-digit', minute: '2-digit', second: '2-digit' }) : '—';
              const shortFileId = entry.fileID ? `${entry.fileID.slice(0, 8)}…` : '—';
              const shortTx = entry.txID ? `${entry.txID.slice(0, 12)}…` : '—';
              return (
                <div key={entry.entryID || i} className="bg-navy-800 border border-navy-700 rounded-lg px-4 py-3 space-y-1.5">
                  <div className="flex items-center justify-between gap-3 flex-wrap">
                    <div className="flex items-center gap-2">
                      <span className={`text-xs font-bold px-2 py-0.5 rounded border uppercase tracking-wide ${style}`}>{entry.action}</span>
                      <ClassificationBadge level={entry.classLevel as ClassLevel} />
                    </div>
                    <span className="text-xs text-slate-500">{dateStr}</span>
                  </div>
                  <div className="flex gap-4 text-xs text-slate-400 flex-wrap">
                    <span><span className="text-slate-600">Dosya: </span>{shortFileId}</span>
                    <span><span className="text-slate-600">Erişen: </span>{entry.accessorID}</span>
                  </div>
                  {entry.details && <div className="text-xs text-slate-500 italic">{entry.details}</div>}
                  <div className="text-xs font-mono text-slate-700">Tx: {shortTx}</div>
                </div>
              );
            })}
          </div>
        )}
      </div>
    </div>
  );
}

// ─── Dashboard Shell ──────────────────────────────────────────────────────────

export default function Dashboard() {
  return (
    <div className="flex h-screen bg-navy-900 overflow-hidden">
      <Sidebar />
      <main className="flex-1 flex flex-col min-w-0 overflow-hidden">
        <Routes>
          <Route path="/" element={<FileGrid />} />
          <Route path="/shared" element={<SharedPage />} />
          <Route path="/audit" element={<AuditPage />} />
        </Routes>
      </main>
    </div>
  );
}
