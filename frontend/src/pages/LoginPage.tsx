import React, { useState } from 'react';
import { Store } from 'lucide-react';
import { supabase } from '../lib/supabase';

export default function LoginPage() {
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [isSignUp, setIsSignUp] = useState(false);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [info, setInfo] = useState<string | null>(null);

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    setLoading(true);
    setError(null);
    setInfo(null);
    try {
      if (isSignUp) {
        const { error: err } = await supabase.auth.signUp({ email, password });
        if (err) throw err;
        setInfo('Account created. You can now sign in.');
        setIsSignUp(false);
      } else {
        const { error: err } = await supabase.auth.signInWithPassword({ email, password });
        if (err) throw err;
      }
    } catch (err: any) {
      setError(err.message || 'Authentication failed');
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="min-h-screen flex items-center justify-center bg-[#F8F9F5] px-4">
      <div className="w-full max-w-md bg-white border border-[#E2E8E0] rounded-lg p-6 shadow-sm">
        <div className="flex items-center gap-2.5 mb-6">
          <div className="w-9 h-9 rounded-md bg-[#14532D] text-white flex items-center justify-center">
            <Store className="w-5 h-5" />
          </div>
          <div>
            <h1 className="text-lg font-bold text-[#18221B]">VyaparAgent AI</h1>
            <p className="text-xs text-[#526056]">Your Shop. Your Language. Your AI Business Partner.</p>
          </div>
        </div>

        <form onSubmit={handleSubmit} className="space-y-4">
          <div>
            <label className="block text-sm font-medium mb-1">Email</label>
            <input
              type="email"
              required
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              className="w-full border border-[#E2E8E0] rounded-md px-3 py-2 text-sm focus:outline-none focus:border-[#14532D]"
              placeholder="owner@shop.com"
            />
          </div>
          <div>
            <label className="block text-sm font-medium mb-1">Password</label>
            <input
              type="password"
              required
              minLength={6}
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              className="w-full border border-[#E2E8E0] rounded-md px-3 py-2 text-sm focus:outline-none focus:border-[#14532D]"
              placeholder="••••••••"
            />
          </div>

          {error && <p className="text-sm text-red-600 bg-red-50 border border-red-200 rounded p-2">{error}</p>}
          {info && <p className="text-sm text-[#14532D] bg-green-50 border border-green-200 rounded p-2">{info}</p>}

          <button
            type="submit"
            disabled={loading}
            className="w-full bg-[#14532D] hover:bg-[#166534] text-white font-medium py-2 rounded-md text-sm transition-colors disabled:opacity-50"
          >
            {loading ? 'Please wait...' : isSignUp ? 'Create Account' : 'Sign In'}
          </button>
        </form>

        <button
          type="button"
          onClick={() => { setIsSignUp(!isSignUp); setError(null); setInfo(null); }}
          className="mt-4 w-full text-center text-xs text-[#14532D] hover:underline"
        >
          {isSignUp ? 'Already have an account? Sign In' : 'New shop owner? Create an account'}
        </button>
      </div>
    </div>
  );
}
