import { useQuery } from '@tanstack/react-query';
import { AlertTriangle, IndianRupee, Package, TrendingUp } from 'lucide-react';
import { Bar, BarChart, ResponsiveContainer, Tooltip, XAxis, YAxis } from 'recharts';
import { apiFetch } from '../lib/api';

interface DashboardSummary {
  total_products: number;
  inventory_value: number;
  today_revenue: number;
  monthly_revenue: number;
  gross_profit: number;
  total_expenses: number;
  outstanding_credit: number;
  low_stock_alerts: Array<{ id: string; alert_type: string; message: string }>;
  recent_transactions: Array<{ id: string; total_amount: number; payment_method: string; created_at: string }>;
  sales_chart: Array<{ date: string; revenue: number; profit: number }>;
}

export default function DashboardPage() {
  const { data, isLoading, error } = useQuery<DashboardSummary>({
    queryKey: ['dashboard-summary'],
    queryFn: () => apiFetch<DashboardSummary>('/api/dashboard/summary'),
  });

  if (isLoading) {
    return (
      <div className="space-y-6 animate-pulse">
        <div className="h-7 w-48 bg-[#E2E8E0] rounded" />
        <div className="grid grid-cols-2 lg:grid-cols-4 gap-4">
          {[1, 2, 3, 4].map((i) => (
            <div key={i} className="h-20 bg-white border border-[#E2E8E0] rounded-lg" />
          ))}
        </div>
        <div className="h-64 bg-white border border-[#E2E8E0] rounded-lg" />
      </div>
    );
  }
  if (error) return <div className="p-6 text-sm text-red-600">Error: {(error as Error).message}</div>;
  if (!data) return null;

  const stats = [
    { label: "Today's Revenue", value: `₹${data.today_revenue.toFixed(2)}`, icon: IndianRupee },
    { label: 'Gross Profit', value: `₹${data.gross_profit.toFixed(2)}`, icon: TrendingUp },
    { label: 'Total Products', value: String(data.total_products), icon: Package },
    { label: 'Active Alerts', value: String(data.low_stock_alerts.length), icon: AlertTriangle },
  ];

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <h2 className="text-xl font-bold">Business Dashboard</h2>
        <span className="text-xs text-[#526056]">Inventory Value: ₹{data.inventory_value.toFixed(2)}</span>
      </div>

      <div className="grid grid-cols-2 lg:grid-cols-4 gap-4">
        {stats.map((s) => {
          const Icon = s.icon;
          return (
            <div key={s.label} className="bg-white border border-[#E2E8E0] rounded-lg p-4">
              <div className="flex items-center justify-between text-xs text-[#526056] mb-1">
                <span>{s.label}</span>
                <Icon className="w-4 h-4 text-[#14532D]" />
              </div>
              <div className="text-xl font-bold">{s.value}</div>
            </div>
          );
        })}
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-3 gap-6">
        <div className="lg:col-span-2 bg-white border border-[#E2E8E0] rounded-lg p-4">
          <h3 className="text-sm font-semibold mb-3">Sales & Profit Trend</h3>
          {data.sales_chart.length === 0 ? (
            <p className="text-xs text-[#526056] py-12 text-center">No sales recorded yet.</p>
          ) : (
            <div className="h-56">
              <ResponsiveContainer width="100%" height="100%">
                <BarChart data={data.sales_chart}>
                  <XAxis dataKey="date" tick={{ fontSize: 11 }} />
                  <YAxis tick={{ fontSize: 11 }} />
                  <Tooltip />
                  <Bar dataKey="revenue" fill="#14532D" name="Revenue (₹)" radius={[3, 3, 0, 0]} />
                  <Bar dataKey="profit" fill="#F59E0B" name="Profit (₹)" radius={[3, 3, 0, 0]} />
                </BarChart>
              </ResponsiveContainer>
            </div>
          )}
        </div>

        <div className="bg-white border border-[#E2E8E0] rounded-lg p-4">
          <h3 className="text-sm font-semibold mb-3">Low-Stock & Alerts</h3>
          {data.low_stock_alerts.length === 0 ? (
            <p className="text-xs text-[#526056]">All stock levels look healthy.</p>
          ) : (
            <ul className="space-y-2">
              {data.low_stock_alerts.map((a) => (
                <li key={a.id} className="text-xs p-2.5 rounded bg-amber-50 border border-amber-200 text-[#18221B]">
                  <span className="font-semibold uppercase text-[10px] text-[#B45309] mr-1.5">{a.alert_type}</span>
                  {a.message}
                </li>
              ))}
            </ul>
          )}
        </div>
      </div>

      <div className="bg-white border border-[#E2E8E0] rounded-lg p-4">
        <h3 className="text-sm font-semibold mb-3">Recent Sales</h3>
        {data.recent_transactions.length === 0 ? (
          <p className="text-xs text-[#526056]">No recent transactions.</p>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-sm text-left">
              <thead className="text-xs text-[#526056] border-b border-[#E2E8E0]">
                <tr>
                  <th className="py-2">Date</th>
                  <th className="py-2">Payment</th>
                  <th className="py-2 text-right">Amount</th>
                </tr>
              </thead>
              <tbody>
                {data.recent_transactions.map((tx) => (
                  <tr key={tx.id} className="border-b border-[#E2E8E0] last:border-0">
                    <td className="py-2 text-xs">{new Date(tx.created_at).toLocaleString()}</td>
                    <td className="py-2 text-xs uppercase">{tx.payment_method}</td>
                    <td className="py-2 text-xs font-medium text-right">₹{Number(tx.total_amount).toFixed(2)}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>
    </div>
  );
}
