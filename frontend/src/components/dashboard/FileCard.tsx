import type { FileRecord } from '../../types';
import ClassificationBadge from '../ui/ClassificationBadge';
import Button from '../ui/Button';

const BORDER_COLORS: Record<number, string> = {
  1: 'border-blue-600',
  2: 'border-yellow-500',
  3: 'border-orange-600',
  4: 'border-red-700',
};

interface FileCardProps {
  file: FileRecord;
  onDetail: (file: FileRecord) => void;
  onDownload: (file: FileRecord) => void;
  downloadLoading?: boolean;
}

export default function FileCard({ file, onDetail, onDownload, downloadLoading }: FileCardProps) {
  const borderColor = BORDER_COLORS[file.classLevel] ?? 'border-navy-700';
  const displayName = file.filename || `${file.fileID.slice(0, 8)}…`;

  const registeredDate = file.registeredAt
    ? new Date(file.registeredAt).toLocaleDateString('tr-TR', {
        day: '2-digit', month: '2-digit', year: 'numeric',
      })
    : '—';

  return (
    <div
      className={`bg-navy-800 border border-navy-700 border-l-4 ${borderColor} rounded-xl p-4 flex flex-col gap-3 hover:border-navy-600 hover:shadow-lg hover:shadow-black/20 transition-all cursor-pointer`}
      onClick={() => onDetail(file)}
    >
      {/* Header */}
      <div className="flex items-start justify-between gap-2">
        <div className="min-w-0 flex-1">
          <div className="text-sm font-semibold text-white truncate" title={displayName}>
            {displayName}
          </div>
          <div className="text-xs text-slate-500 mt-0.5 font-mono truncate">{file.fileID.slice(0, 8)}…</div>
        </div>
        <ClassificationBadge level={file.classLevel} />
      </div>

      {/* Owner + Date */}
      <div className="space-y-0.5">
        <div className="text-xs text-slate-500">
          Sahip: <span className="text-slate-400">{file.ownerID}</span>
        </div>
        <div className="text-xs text-slate-500">
          Kayıt: <span className="text-slate-400">{registeredDate}</span>
        </div>
      </div>

      {/* Actions */}
      <div className="flex gap-2 pt-1" onClick={e => e.stopPropagation()}>
        <Button variant="ghost" size="sm" className="flex-1" onClick={() => onDetail(file)}>
          Detay
        </Button>
        <Button
          variant="secondary"
          size="sm"
          className="flex-1"
          loading={downloadLoading}
          onClick={() => onDownload(file)}
        >
          İndir
        </Button>
      </div>
    </div>
  );
}
