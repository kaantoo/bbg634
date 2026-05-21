import { useState, useRef, type DragEvent } from 'react';
import Modal from '../ui/Modal';
import Button from '../ui/Button';
import ClassificationBadge from '../ui/ClassificationBadge';
import { apiUpload } from '../../api/client';
import { useAuth } from '../../store/auth.store';
import type { ClassLevel } from '../../types';

const LEVELS: { level: ClassLevel; label: string }[] = [
  { level: 1, label: 'Hizmete Özel' },
  { level: 2, label: 'Özel' },
  { level: 3, label: 'Gizli' },
  { level: 4, label: 'Çok Gizli' },
];

interface UploadModalProps {
  onClose: () => void;
}

export default function UploadModal({ onClose }: UploadModalProps) {
  const { state } = useAuth();
  const identity = state.identity!;

  const [file, setFile] = useState<File | null>(null);
  const [classLevel, setClassLevel] = useState<ClassLevel>(1);
  const [dragging, setDragging] = useState(false);
  const [loading, setLoading] = useState(false);
  const [success, setSuccess] = useState<{ fileID: string; elapsedMs: number } | null>(null);
  const [error, setError] = useState('');
  const fileInputRef = useRef<HTMLInputElement>(null);

  function handleDrop(e: DragEvent<HTMLDivElement>) {
    e.preventDefault();
    setDragging(false);
    const dropped = e.dataTransfer.files[0];
    if (dropped) setFile(dropped);
  }

  function handleDragOver(e: DragEvent<HTMLDivElement>) {
    e.preventDefault();
    setDragging(true);
  }

  function handleDragLeave() {
    setDragging(false);
  }

  async function handleSubmit() {
    if (!file) { setError('Lütfen bir dosya seçin.'); return; }
    setError('');
    setLoading(true);
    try {
      const result = await apiUpload(identity, file, classLevel, identity.userId);
      setSuccess({ fileID: result.fileID, elapsedMs: result.elapsedMs });
      setTimeout(() => onClose(), 2000);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Yükleme başarısız.');
    } finally {
      setLoading(false);
    }
  }

  return (
    <Modal title="Dosya Yükle" onClose={onClose}>
      <div className="space-y-5">
        {/* Drop Zone */}
        <div
          className={`border-2 border-dashed rounded-xl p-8 text-center cursor-pointer transition-colors ${
            dragging
              ? 'border-gold bg-gold/5'
              : 'border-navy-700 hover:border-navy-600 hover:bg-navy-700/30'
          }`}
          onDrop={handleDrop}
          onDragOver={handleDragOver}
          onDragLeave={handleDragLeave}
          onClick={() => fileInputRef.current?.click()}
        >
          <input
            ref={fileInputRef}
            type="file"
            className="hidden"
            onChange={e => setFile(e.target.files?.[0] ?? null)}
          />
          <div className="text-3xl mb-3">📂</div>
          {file ? (
            <div>
              <div className="text-sm font-medium text-white">{file.name}</div>
              <div className="text-xs text-slate-400 mt-1">{(file.size / 1024).toFixed(1)} KB</div>
            </div>
          ) : (
            <div>
              <div className="text-sm text-slate-300">Dosyayı buraya sürükleyin</div>
              <div className="text-xs text-slate-500 mt-1">veya seçmek için tıklayın</div>
            </div>
          )}
        </div>

        {/* Classification Selector */}
        <div>
          <label className="block text-sm font-medium text-slate-300 mb-2">
            Gizlilik Sınıflandırması
          </label>
          <div className="grid grid-cols-2 gap-2">
            {LEVELS.map(({ level, label }) => {
              const aboveClearance = level > identity.clearanceLevel;
              return (
                <button
                  key={level}
                  type="button"
                  disabled={aboveClearance}
                  onClick={() => setClassLevel(level)}
                  className={`px-3 py-3 rounded-lg border-2 transition-all flex flex-col items-center gap-1.5 ${
                    aboveClearance
                      ? 'opacity-40 cursor-not-allowed border-navy-700 bg-navy-900'
                      : classLevel === level
                      ? 'border-white/40 bg-navy-700 ring-2 ring-gold/30'
                      : 'border-navy-700 bg-navy-900 hover:border-navy-600'
                  }`}
                >
                  <ClassificationBadge level={level} />
                  {aboveClearance && (
                    <span className="text-xs text-slate-500">Yetkisiz</span>
                  )}
                </button>
              );
            })}
          </div>
        </div>

        {/* Error */}
        {error && (
          <div className="bg-red-900/30 border border-red-700 rounded-lg px-4 py-3 text-sm text-red-300">
            {error}
          </div>
        )}

        {/* Success */}
        {success && (
          <div className="bg-green-900/30 border border-green-700 rounded-lg px-4 py-3 text-sm text-green-300">
            <div className="font-semibold mb-1">Yükleme Başarılı!</div>
            <div className="font-mono text-xs break-all">Dosya ID: {success.fileID}</div>
            <div className="text-xs mt-1">{success.elapsedMs} ms</div>
          </div>
        )}

        {/* Actions */}
        {!success && (
          <div className="flex gap-3 pt-1">
            <Button variant="ghost" size="md" onClick={onClose} className="flex-1">
              İptal
            </Button>
            <Button
              variant="primary"
              size="md"
              loading={loading}
              onClick={handleSubmit}
              className="flex-1"
            >
              Yükle
            </Button>
          </div>
        )}
      </div>
    </Modal>
  );
}
