import { useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { useAuth } from '../../store/auth.store';
import { apiLogin } from '../../api/client';
import Button from '../ui/Button';
import type { ClearanceLevel, ClassLevel } from '../../types';

const MSP_OPTIONS = ['Org1MSP', 'Org2MSP', 'Org3MSP'];

const CLEARANCE_OPTIONS: { value: ClearanceLevel; label: string; style: string; level: ClassLevel }[] = [
  { value: 'HO',       label: 'HO',        style: 'bg-blue-600 text-white border-blue-500',   level: 1 },
  { value: 'OZEL',     label: 'ÖZEL',      style: 'bg-yellow-500 text-black border-yellow-400', level: 2 },
  { value: 'GIZLI',    label: 'GİZLİ',     style: 'bg-orange-600 text-white border-orange-500', level: 3 },
  { value: 'COKGIZLI', label: 'ÇOK GİZLİ', style: 'bg-red-700 text-white border-red-600',      level: 4 },
];

export default function LoginPage() {
  const navigate = useNavigate();
  const { dispatch } = useAuth();

  const [userId, setUserId] = useState('');
  const [mspId, setMspId] = useState('Org1MSP');
  const [clearance, setClearance] = useState<ClearanceLevel>('HO');
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault();
    if (!userId.trim()) { setError('Kullanıcı ID boş olamaz.'); return; }
    setError('');
    setLoading(true);
    try {
      const data = await apiLogin(mspId, userId.trim(), clearance);
      const selected = CLEARANCE_OPTIONS.find(o => o.value === clearance)!;
      dispatch({
        type: 'LOGIN',
        payload: {
          mspId: data.mspId ?? mspId,
          userId: data.userId ?? userId.trim(),
          clearance: data.clearance ?? clearance,
          clearanceLevel: data.clearanceLevel ?? selected.level,
        },
      });
      navigate('/');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Giriş başarısız.');
    } finally {
      setLoading(false);
    }
  }

  return (
    <div className="min-h-screen bg-navy-900 flex items-center justify-center p-4">
      <div className="w-full max-w-md">
        {/* Logo */}
        <div className="text-center mb-8">
          <div className="text-5xl mb-3">🔒</div>
          <h1 className="text-3xl font-bold text-gold tracking-widest">BBG677</h1>
          <p className="text-slate-400 text-sm mt-1">Güvenli Dosya Transfer Sistemi</p>
        </div>

        {/* Card */}
        <div className="bg-navy-800 border border-navy-700 rounded-xl p-6 shadow-2xl">
          <h2 className="text-lg font-semibold text-white mb-5">Sisteme Giriş</h2>

          <form onSubmit={handleSubmit} className="space-y-5">
            {/* User ID */}
            <div>
              <label className="block text-sm font-medium text-slate-300 mb-1.5">
                Kullanıcı ID
              </label>
              <input
                type="text"
                value={userId}
                onChange={e => setUserId(e.target.value)}
                placeholder="örn: admin, user1"
                className="w-full bg-navy-900 border border-navy-700 rounded-lg px-3 py-2.5 text-white placeholder-slate-500 focus:outline-none focus:ring-2 focus:ring-gold focus:border-transparent text-sm"
              />
            </div>

            {/* Organization */}
            <div>
              <label className="block text-sm font-medium text-slate-300 mb-1.5">
                Organizasyon
              </label>
              <select
                value={mspId}
                onChange={e => setMspId(e.target.value)}
                className="w-full bg-navy-900 border border-navy-700 rounded-lg px-3 py-2.5 text-white focus:outline-none focus:ring-2 focus:ring-gold focus:border-transparent text-sm"
              >
                {MSP_OPTIONS.map(opt => (
                  <option key={opt} value={opt}>{opt}</option>
                ))}
              </select>
            </div>

            {/* Clearance Level */}
            <div>
              <label className="block text-sm font-medium text-slate-300 mb-1.5">
                Gizlilik Derecesi
              </label>
              <div className="grid grid-cols-2 gap-2">
                {CLEARANCE_OPTIONS.map(opt => (
                  <button
                    key={opt.value}
                    type="button"
                    onClick={() => setClearance(opt.value)}
                    className={`px-3 py-2.5 rounded-lg text-xs font-bold tracking-wide uppercase border-2 transition-all ${
                      clearance === opt.value
                        ? `${opt.style} ring-2 ring-white/30 scale-[1.02]`
                        : 'bg-navy-900 text-slate-400 border-navy-700 hover:border-navy-600'
                    }`}
                  >
                    {opt.label}
                  </button>
                ))}
              </div>
            </div>

            {/* Error */}
            {error && (
              <div className="bg-red-900/30 border border-red-700 rounded-lg px-4 py-3 text-sm text-red-300">
                {error}
              </div>
            )}

            {/* Submit */}
            <Button
              type="submit"
              variant="primary"
              size="md"
              loading={loading}
              className="w-full"
            >
              Giriş Yap
            </Button>
          </form>
        </div>

        {/* PoC Note */}
        <p className="text-center text-xs text-slate-500 mt-4 px-4">
          PoC: Kimlik doğrulama X-Identity başlığı üzerinden gerçekleştirilmektedir. Üretim ortamı için kullanılmaz.
        </p>
      </div>
    </div>
  );
}
