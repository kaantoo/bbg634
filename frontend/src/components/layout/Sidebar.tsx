import { NavLink } from 'react-router-dom';
import { useAuth } from '../../store/auth.store';
import ClassificationBadge from '../ui/ClassificationBadge';
import Button from '../ui/Button';
import type { ClassLevel } from '../../types';

const CLEARANCE_LEVEL: Record<string, ClassLevel> = {
  HO: 1,
  OZEL: 2,
  GIZLI: 3,
  COKGIZLI: 4,
};

const navItems = [
  { to: '/', label: 'Dosyalarım', icon: '📁', end: true },
  { to: '/shared', label: 'Paylaşılanlar', icon: '🤝', end: false },
  { to: '/audit', label: 'Denetim İzi', icon: '📋', end: false },
];

export default function Sidebar() {
  const { state, dispatch } = useAuth();
  const identity = state.identity;

  if (!identity) return null;

  const clearanceLevel = CLEARANCE_LEVEL[identity.clearance] ?? 1;

  return (
    <aside className="w-64 flex-shrink-0 bg-navy-800 border-r border-navy-700 flex flex-col h-screen">
      {/* Logo */}
      <div className="px-6 py-5 border-b border-navy-700">
        <div className="flex items-center gap-2">
          <span className="text-2xl">🔒</span>
          <div>
            <div className="text-lg font-bold text-gold tracking-wider">BBG677</div>
            <div className="text-xs text-slate-400">Güvenli Dosya Sistemi</div>
          </div>
        </div>
      </div>

      {/* Navigation */}
      <nav className="flex-1 px-3 py-4 space-y-1">
        {navItems.map(({ to, label, icon, end }) => (
          <NavLink
            key={to}
            to={to}
            end={end}
            className={({ isActive }) =>
              `flex items-center gap-3 px-3 py-2.5 rounded-lg text-sm font-medium transition-colors ${
                isActive
                  ? 'bg-navy-700 text-gold border border-navy-600'
                  : 'text-slate-300 hover:text-white hover:bg-navy-700'
              }`
            }
          >
            <span className="text-base">{icon}</span>
            {label}
          </NavLink>
        ))}
      </nav>

      {/* User Info */}
      <div className="px-4 py-4 border-t border-navy-700 space-y-3">
        <div className="space-y-1">
          <div className="text-xs text-slate-400 uppercase tracking-wider">Kullanıcı</div>
          <div className="text-sm font-semibold text-white truncate">{identity.userId}</div>
          <div className="text-xs text-slate-400">{identity.mspId}</div>
        </div>
        <div>
          <div className="text-xs text-slate-400 uppercase tracking-wider mb-1">Gizlilik Derecesi</div>
          <ClassificationBadge level={clearanceLevel} />
        </div>
        <Button
          variant="ghost"
          size="sm"
          className="w-full justify-start text-red-400 hover:text-red-300 hover:bg-red-900/20"
          onClick={() => dispatch({ type: 'LOGOUT' })}
        >
          <span className="mr-2">🚪</span>
          Çıkış Yap
        </Button>
      </div>
    </aside>
  );
}
