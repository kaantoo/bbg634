import type { ReactNode } from 'react';

interface TopBarProps {
  title: string;
  action?: ReactNode;
}

export default function TopBar({ title, action }: TopBarProps) {
  return (
    <header className="h-14 bg-navy-800 border-b border-navy-700 flex items-center justify-between px-6 flex-shrink-0">
      <h1 className="text-base font-semibold text-white tracking-wide">{title}</h1>
      {action && <div className="flex items-center gap-2">{action}</div>}
    </header>
  );
}
