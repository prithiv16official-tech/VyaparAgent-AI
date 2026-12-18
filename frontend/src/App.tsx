import { lazy, Suspense, useEffect, useState } from 'react';
import { BrowserRouter, NavLink, Route, Routes } from 'react-router-dom';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { Bot, LayoutDashboard, Package, Receipt, Settings, Store } from 'lucide-react';
import type { Session } from '@supabase/supabase-js';
import { supabase } from './lib/supabase';
import LoginPage from './pages/LoginPage';
import DashboardPage from './pages/DashboardPage';

const AssistantPage = lazy(() => import('./pages/AssistantPage'));
const InventoryPage = lazy(() => import('./pages/InventoryPage'));
const SalesCustomersPage = lazy(() => import('./pages/SalesCustomersPage'));
const SettingsPage = lazy(() => import('./pages/SettingsPage'));

const queryClient = new QueryClient({
  defaultOptions: {
    queries: {
      staleTime: 30_000,
      gcTime: 5 * 60_000,
      refetchOnWindowFocus: false,
      retry: 1,
    },
  },
});

const NAV_ITEMS = [
  { to: '/', label: 'Dashboard', icon: LayoutDashboard },
  { to: '/assistant', label: 'AI Assistant', icon: Bot },
  { to: '/inventory', label: 'Inventory', icon: Package },
  { to: '/sales', label: 'Sales & Customers', icon: Receipt },
  { to: '/settings', label: 'Settings', icon: Settings },
];

export default function App() {
  const [session, setSession] = useState<Session | null>(null);
  const [checking, setChecking] = useState(true);

  useEffect(() => {
    supabase.auth.getSession().then(({ data }) => {
      setSession(data.session);
      setChecking(false);
    });
    const { data: sub } = supabase.auth.onAuthStateChange((event, next) => {
      setSession(next);
      if (event === 'SIGNED_OUT') {
        queryClient.clear();
      }
    });
    return () => sub.subscription.unsubscribe();
  }, []);

  if (checking) {
    return <div className="min-h-screen flex items-center justify-center text-sm text-[#526056]">Loading...</div>;
  }

  if (!session) {
    return <LoginPage />;
  }

  return (
    <QueryClientProvider client={queryClient}>
      <BrowserRouter>
        <div className="min-h-screen flex flex-col md:flex-row bg-[#F8F9F5]">
          <aside className="w-full md:w-56 bg-white border-b md:border-b-0 md:border-r border-[#E2E8E0] p-3 flex md:flex-col gap-2 overflow-x-auto">
            <div className="hidden md:flex items-center gap-2 px-2 py-2 mb-2">
              <div className="w-7 h-7 rounded bg-[#14532D] text-white flex items-center justify-center">
                <Store className="w-4 h-4" />
              </div>
              <span className="font-bold text-sm">VyaparAgent AI</span>
            </div>
            {NAV_ITEMS.map((item) => {
              const Icon = item.icon;
              return (
                <NavLink
                  key={item.to}
                  to={item.to}
                  end={item.to === '/'}
                  className={({ isActive }) =>
                    `flex items-center gap-2 px-3 py-2 rounded-md text-xs font-medium whitespace-nowrap transition-colors ${
                      isActive ? 'bg-[#14532D] text-white' : 'text-[#18221B] hover:bg-[#F8F9F5]'
                    }`
                  }
                >
                  <Icon className="w-4 h-4 shrink-0" />
                  {item.label}
                </NavLink>
              );
            })}
          </aside>

          <main className="flex-1 p-4 md:p-6 max-w-6xl w-full mx-auto">
            <Suspense fallback={<div className="p-6 text-sm text-[#526056]">Loading view...</div>}>
              <Routes>
                <Route path="/" element={<DashboardPage />} />
                <Route path="/assistant" element={<AssistantPage />} />
                <Route path="/inventory" element={<InventoryPage />} />
                <Route path="/sales" element={<SalesCustomersPage />} />
                <Route path="/settings" element={<SettingsPage email={session.user.email} />} />
              </Routes>
            </Suspense>
          </main>
        </div>
      </BrowserRouter>
    </QueryClientProvider>
  );
}
