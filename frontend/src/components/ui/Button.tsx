import type { ButtonHTMLAttributes } from 'react';

interface ButtonProps extends ButtonHTMLAttributes<HTMLButtonElement> {
  variant?: 'primary' | 'secondary' | 'danger' | 'ghost';
  size?: 'sm' | 'md';
  loading?: boolean;
}

const BASE = 'inline-flex items-center justify-center font-medium rounded transition-colors focus:outline-none focus:ring-2 focus:ring-gold focus:ring-offset-2 focus:ring-offset-navy-800 disabled:opacity-50 disabled:cursor-not-allowed';
const VARIANTS = {
  primary:   'bg-gold text-navy-900 hover:bg-gold-light',
  secondary: 'bg-navy-700 text-white hover:bg-navy-600 border border-navy-600',
  danger:    'bg-red-700 text-white hover:bg-red-600',
  ghost:     'text-slate-300 hover:text-white hover:bg-navy-700',
};
const SIZES = { sm: 'px-3 py-1.5 text-sm', md: 'px-4 py-2 text-sm' };

export default function Button({ variant = 'primary', size = 'md', loading, children, className, ...props }: ButtonProps) {
  return (
    <button className={`${BASE} ${VARIANTS[variant]} ${SIZES[size]}${className ? ` ${className}` : ''}`} disabled={loading || props.disabled} {...props}>
      {loading && <svg className="animate-spin -ml-1 mr-2 h-4 w-4" fill="none" viewBox="0 0 24 24"><circle className="opacity-25" cx="12" cy="12" r="10" stroke="currentColor" strokeWidth="4"/><path className="opacity-75" fill="currentColor" d="M4 12a8 8 0 018-8v8z"/></svg>}
      {children}
    </button>
  );
}
