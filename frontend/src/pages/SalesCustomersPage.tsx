import React, { useEffect, useState } from 'react';
import { apiFetch } from '../lib/api';

interface Product {
  id: string;
  name: string;
  selling_price: number;
  quantity: number;
  unit: string;
}

interface Customer {
  id: string;
  name: string;
  phone: string | null;
  outstanding_balance: number;
}

interface Sale {
  id: string;
  total_amount: number;
  gross_profit: number;
  payment_method: string;
  created_at: string;
}

export default function SalesCustomersPage() {
  const [products, setProducts] = useState<Product[]>([]);
  const [customers, setCustomers] = useState<Customer[]>([]);
  const [sales, setSales] = useState<Sale[]>([]);
  const [error, setError] = useState<string | null>(null);

  const [selectedProd, setSelectedProd] = useState('');
  const [saleQty, setSaleQty] = useState('1');
  const [paymentMethod, setPaymentMethod] = useState<'cash' | 'upi' | 'credit'>('cash');
  const [saleCustomer, setSaleCustomer] = useState('');

  const [custName, setCustName] = useState('');
  const [custPhone, setCustPhone] = useState('');

  const [payCustId, setPayCustId] = useState('');
  const [payAmount, setPayAmount] = useState('');

  const loadAll = async () => {
    try {
      const [p, c, s] = await Promise.all([
        apiFetch<Product[]>('/api/products'),
        apiFetch<Customer[]>('/api/customers'),
        apiFetch<Sale[]>('/api/sales?limit=15'),
      ]);
      setProducts(p);
      setCustomers(c);
      setSales(s);
      if (!selectedProd && p.length > 0) setSelectedProd(p[0].id);
      if (!payCustId && c.length > 0) setPayCustId(c[0].id);
    } catch (e: any) {
      setError(e.message);
    }
  };

  useEffect(() => {
    loadAll();
  }, []);

  const handleRecordSale = async (e: React.FormEvent) => {
    e.preventDefault();
    setError(null);
    try {
      await apiFetch('/api/sales', {
        method: 'POST',
        body: JSON.stringify({
          payment_method: paymentMethod,
          customer_id: paymentMethod === 'credit' ? saleCustomer || null : null,
          items: [{ product_id: selectedProd, quantity: Number(saleQty) }],
        }),
      });
      loadAll();
    } catch (e: any) {
      setError(e.message);
    }
  };

  const handleAddCustomer = async (e: React.FormEvent) => {
    e.preventDefault();
    setError(null);
    try {
      await apiFetch('/api/customers', {
        method: 'POST',
        body: JSON.stringify({ name: custName, phone: custPhone || null }),
      });
      setCustName('');
      setCustPhone('');
      loadAll();
    } catch (e: any) {
      setError(e.message);
    }
  };

  const handleCreditPayment = async (e: React.FormEvent) => {
    e.preventDefault();
    setError(null);
    try {
      await apiFetch('/api/customers/credit-payment', {
        method: 'POST',
        body: JSON.stringify({
          customer_id: payCustId,
          amount: Number(payAmount),
          transaction_type: 'payment_received',
          notes: 'Payment received',
        }),
      });
      setPayAmount('');
      loadAll();
    } catch (e: any) {
      setError(e.message);
    }
  };

  return (
    <div className="space-y-6">
      <h2 className="text-xl font-bold">Sales & Customers</h2>
      {error && <p className="text-xs text-red-600 bg-red-50 border border-red-200 rounded p-2">{error}</p>}

      <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
        <form onSubmit={handleRecordSale} className="bg-white border border-[#E2E8E0] rounded-lg p-4 space-y-3">
          <h3 className="text-sm font-semibold">Record Sale</h3>
          <div className="grid grid-cols-2 gap-3">
            <div>
              <label className="block text-xs font-medium mb-1">Product</label>
              <select value={selectedProd} onChange={(e) => setSelectedProd(e.target.value)} className="w-full border border-[#E2E8E0] rounded px-2.5 py-1.5 text-sm">
                {products.map((p) => (
                  <option key={p.id} value={p.id}>{p.name} (₹{p.selling_price})</option>
                ))}
              </select>
            </div>
            <div>
              <label className="block text-xs font-medium mb-1">Quantity</label>
              <input required type="number" step="0.01" min="0.01" value={saleQty} onChange={(e) => setSaleQty(e.target.value)} className="w-full border border-[#E2E8E0] rounded px-2.5 py-1.5 text-sm" />
            </div>
            <div>
              <label className="block text-xs font-medium mb-1">Payment Method</label>
              <select value={paymentMethod} onChange={(e) => setPaymentMethod(e.target.value as any)} className="w-full border border-[#E2E8E0] rounded px-2.5 py-1.5 text-sm">
                <option value="cash">Cash</option>
                <option value="upi">UPI</option>
                <option value="credit">Credit</option>
              </select>
            </div>
            {paymentMethod === 'credit' && (
              <div>
                <label className="block text-xs font-medium mb-1">Customer</label>
                <select required value={saleCustomer} onChange={(e) => setSaleCustomer(e.target.value)} className="w-full border border-[#E2E8E0] rounded px-2.5 py-1.5 text-sm">
                  <option value="">Select customer...</option>
                  {customers.map((c) => (
                    <option key={c.id} value={c.id}>{c.name}</option>
                  ))}
                </select>
              </div>
            )}
          </div>
          <button type="submit" className="bg-[#14532D] text-white text-sm font-medium px-4 py-2 rounded hover:bg-[#166534]">
            Record Sale
          </button>
        </form>

        <div className="bg-white border border-[#E2E8E0] rounded-lg p-4 space-y-4">
          <form onSubmit={handleAddCustomer} className="space-y-2">
            <h3 className="text-sm font-semibold">Add Customer</h3>
            <div className="flex gap-2">
              <input required value={custName} onChange={(e) => setCustName(e.target.value)} placeholder="Customer name" className="flex-1 border border-[#E2E8E0] rounded px-2.5 py-1.5 text-sm" />
              <input value={custPhone} onChange={(e) => setCustPhone(e.target.value)} placeholder="Phone" className="w-32 border border-[#E2E8E0] rounded px-2.5 py-1.5 text-sm" />
              <button type="submit" className="bg-[#14532D] text-white text-xs font-medium px-3 py-1.5 rounded">Add</button>
            </div>
          </form>

          <form onSubmit={handleCreditPayment} className="space-y-2 pt-3 border-t border-[#E2E8E0]">
            <h3 className="text-sm font-semibold">Record Credit Payment</h3>
            <div className="flex gap-2">
              <select value={payCustId} onChange={(e) => setPayCustId(e.target.value)} className="flex-1 border border-[#E2E8E0] rounded px-2.5 py-1.5 text-sm">
                {customers.map((c) => (
                  <option key={c.id} value={c.id}>{c.name} (Due: ₹{Number(c.outstanding_balance).toFixed(2)})</option>
                ))}
              </select>
              <input required type="number" step="0.01" min="0.01" value={payAmount} onChange={(e) => setPayAmount(e.target.value)} placeholder="₹ Amount" className="w-28 border border-[#E2E8E0] rounded px-2.5 py-1.5 text-sm" />
              <button type="submit" className="bg-[#F59E0B] text-[#18221B] text-xs font-semibold px-3 py-1.5 rounded">Receive</button>
            </div>
          </form>
        </div>
      </div>

      <div className="bg-white border border-[#E2E8E0] rounded-lg p-4">
        <h3 className="text-sm font-semibold mb-2">Recent Sales</h3>
        {sales.length === 0 ? (
          <p className="text-xs text-[#526056]">No sales recorded yet.</p>
        ) : (
          <table className="w-full text-xs text-left">
            <thead className="text-[#526056] border-b border-[#E2E8E0]">
              <tr>
                <th className="py-2">Date</th>
                <th className="py-2">Method</th>
                <th className="py-2 text-right">Total</th>
                <th className="py-2 text-right">Profit</th>
              </tr>
            </thead>
            <tbody>
              {sales.map((s) => (
                <tr key={s.id} className="border-b border-[#E2E8E0] last:border-0">
                  <td className="py-2">{new Date(s.created_at).toLocaleString()}</td>
                  <td className="py-2 uppercase">{s.payment_method}</td>
                  <td className="py-2 text-right font-medium">₹{Number(s.total_amount).toFixed(2)}</td>
                  <td className="py-2 text-right text-[#14532D]">₹{Number(s.gross_profit).toFixed(2)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </div>
    </div>
  );
}
