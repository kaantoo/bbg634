import type { ClassLevel } from '../../types';
import { CLASS_DISPLAY } from '../../types';

const STYLES: Record<ClassLevel, string> = {
  1: 'bg-blue-600 text-white',
  2: 'bg-yellow-500 text-black',
  3: 'bg-orange-600 text-white',
  4: 'bg-red-700 text-white',
};

export default function ClassificationBadge({ level }: { level: ClassLevel }) {
  return (
    <span className={`inline-flex items-center px-2.5 py-0.5 rounded text-xs font-bold tracking-wide uppercase ${STYLES[level]}`}>
      {CLASS_DISPLAY[level]}
    </span>
  );
}
