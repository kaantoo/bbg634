import React, { createContext, useContext, useReducer, useEffect, type ReactNode } from 'react';
import type { Identity } from '../types';

interface AuthState { identity: Identity | null }
type AuthAction = { type: 'LOGIN'; payload: Identity } | { type: 'LOGOUT' };

const STORAGE_KEY = 'bbg677_identity';

function loadFromStorage(): AuthState {
  try {
    const stored = localStorage.getItem(STORAGE_KEY);
    return stored ? { identity: JSON.parse(stored) } : { identity: null };
  } catch { return { identity: null }; }
}

const AuthContext = createContext<{ state: AuthState; dispatch: React.Dispatch<AuthAction> } | null>(null);

function reducer(state: AuthState, action: AuthAction): AuthState {
  switch (action.type) {
    case 'LOGIN':  return { identity: action.payload };
    case 'LOGOUT': return { identity: null };
    default: return state;
  }
}

export function AuthProvider({ children }: { children: ReactNode }) {
  const [state, dispatch] = useReducer(reducer, undefined, loadFromStorage);

  useEffect(() => {
    if (state.identity) {
      localStorage.setItem(STORAGE_KEY, JSON.stringify(state.identity));
    } else {
      localStorage.removeItem(STORAGE_KEY);
    }
  }, [state.identity]);

  return <AuthContext.Provider value={{ state, dispatch }}>{children}</AuthContext.Provider>;
}

export function useAuth() {
  const ctx = useContext(AuthContext);
  if (!ctx) throw new Error('useAuth must be used inside AuthProvider');
  return ctx;
}
