import { Routes, Route, Navigate } from 'react-router-dom';
import { useAuth } from './store/auth.store';
import LoginPage from './components/auth/LoginPage';
import Dashboard from './components/dashboard/Dashboard';

export default function App() {
  const { state } = useAuth();
  return (
    <Routes>
      <Route path="/login" element={state.identity ? <Navigate to="/" replace /> : <LoginPage />} />
      <Route path="/*" element={state.identity ? <Dashboard /> : <Navigate to="/login" replace />} />
    </Routes>
  );
}
