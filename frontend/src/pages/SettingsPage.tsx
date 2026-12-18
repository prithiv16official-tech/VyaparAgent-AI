import React, { useEffect, useState } from 'react';
import { LogOut } from 'lucide-react';
import { apiFetch } from '../lib/api';
import { supabase } from '../lib/supabase';

interface Business {
  id: string;
  name: string;
  business_type: string;
  address: string | null;
  currency: string;
}

export default function SettingsPage({ email }: { email: string | undefined }) {
  const [business, setBusiness] = useState<Business | null>(null);
  const [name, setName] = useState('');
  const [address, setAddress] = useState('');
  const [saved, setSaved] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    apiFetch<Business>('/api/business')
      .then((b) => {
        setBusiness(b);
        setName(b.name);
        setAddress(b.address || '');
      })
      .catch(() => setBusiness(null));
  }, []);

  const handleSave = async (e: React.FormEvent) => {
    e.preventDefault();
    setSaved(null);
    setError(null);
    try {
      if (business) {
        const updated = await apiFetch<Business>('/api/business', {
          method: 'PATCH',
          body: JSON.stringify({ name, address: address || null }),
        });
        setBusiness(updated);
      } else {
        const created = await apiFetch<Business>('/api/business', {
          method: 'POST',
          body: JSON.stringify({ name, business_type: 'kirana', address: address || null }),
        });
        setBusiness(created);
      }
      setSaved('Business profile saved.');
    } catch (e: any) {
      setError(e.message);
    }
  };

  return (
    <div className="max-w-xl space-y-6">
      <h2 className="text-xl font-bold">Settings</h2>

      <form onSubmit={handleSave} className="bg-white border border-[#E2E8E0] rounded-lg p-5 space-y-4">
        <h3 className="text-sm font-semibold">Business Profile</h3>
        <div>
          <label className="block text-xs font-medium mb-1">Shop Name</label>
          <input required value={name} onChange={(e) => setName(e.target.value)} className="w-full border border-[#E2E8E0] rounded px-3 py-2 text-sm" />
        </div>
        <div>
          <label className="block text-xs font-medium mb-1">Address</label>
          <input value={address} onChange={(e) => setAddress(e.target.value)} className="w-full border border-[#E2E8E0] rounded px-3 py-2 text-sm" />
        </div>
        {saved && <p className="text-xs text-[#14532D]">{saved}</p>}
        {error && <p className="text-xs text-red-600">{error}</p>}
        <button type="submit" className="bg-[#14532D] text-white text-sm font-medium px-4 py-2 rounded hover:bg-[#166534]">
          {business ? 'Update Business' : 'Create Business'}
        </button>
      </form>

      <div className="bg-white border border-[#E2E8E0] rounded-lg p-5 flex items-center justify-between">
        <div>
          <h3 className="text-sm font-semibold">Account</h3>
          <p className="text-xs text-[#526056]">{email || 'Signed in'}</p>
        </div>
        <button
          onClick={() => supabase.auth.signOut()}
          className="inline-flex items-center gap-1.5 border border-[#E2E8E0] px-3 py-1.5 rounded text-sm hover:bg-[#F8F9F5]"
        >
          <LogOut className="w-4 h-4" /> Logout
        </button>
      </div>
    </div>
  );
}
