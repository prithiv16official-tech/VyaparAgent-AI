import React, { useEffect, useState } from 'react';
import { Minus, Plus, Search } from 'lucide-react';
import { apiFetch } from '../lib/api';

interface Product {
  id: string;
  name: string;
  unit: string;
  purchase_price: number;
  selling_price: number;
  quantity: number;
  min_stock_threshold: number;
}

export default function InventoryPage() {
  const [products, setProducts] = useState<Product[]>([]);
  const [search, setSearch] = useState('');
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const [name, setName] = useState('');
  const [purchasePrice, setPurchasePrice] = useState('');
  const [sellingPrice, setSellingPrice] = useState('');
  const [initialQty, setInitialQty] = useState('');
  const [unit, setUnit] = useState('kg');

  const loadProducts = async (q = search) => {
    setLoading(true);
    try {
      const qs = q ? `?search=${encodeURIComponent(q)}` : '';
      const data = await apiFetch<Product[]>(`/api/products${qs}`);
      setProducts(data);
    } catch (e: any) {
      setError(e.message);
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    loadProducts('');
  }, []);

  const handleAddProduct = async (e: React.FormEvent) => {
    e.preventDefault();
    setError(null);
    try {
      await apiFetch('/api/products', {
        method: 'POST',
        body: JSON.stringify({
          name,
          unit,
          purchase_price: Number(purchasePrice),
          selling_price: Number(sellingPrice),
          initial_quantity: Number(initialQty || 0),
        }),
      });
      setName('');
      setPurchasePrice('');
      setSellingPrice('');
      setInitialQty('');
      loadProducts();
    } catch (e: any) {
      setError(e.message);
    }
  };

  const handleAdjust = async (productId: string, delta: number) => {
    setError(null);
    try {
      await apiFetch('/api/products/adjust-stock', {
        method: 'POST',
        body: JSON.stringify({
          product_id: productId,
          quantity_delta: delta,
          change_type: 'adjustment',
          notes: 'Manual adjustment from Inventory page',
        }),
      });
      loadProducts();
    } catch (e: any) {
      setError(e.message);
    }
  };

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <h2 className="text-xl font-bold">Inventory</h2>
        <div className="flex items-center gap-2">
          <div className="relative">
            <Search className="w-4 h-4 absolute left-2.5 top-2.5 text-[#526056]" />
            <input
              type="text"
              value={search}
              onChange={(e) => { setSearch(e.target.value); loadProducts(e.target.value); }}
              placeholder="Search products..."
              className="pl-8 pr-3 py-1.5 text-sm border border-[#E2E8E0] rounded-md bg-white focus:outline-none focus:border-[#14532D]"
            />
          </div>
        </div>
      </div>

      <form onSubmit={handleAddProduct} className="bg-white border border-[#E2E8E0] rounded-lg p-4 grid grid-cols-2 md:grid-cols-6 gap-3 items-end">
        <div className="col-span-2 md:col-span-2">
          <label className="block text-xs font-medium mb-1">Product Name</label>
          <input required value={name} onChange={(e) => setName(e.target.value)} className="w-full border border-[#E2E8E0] rounded px-2.5 py-1.5 text-sm" placeholder="e.g. Sugar (1kg)" />
        </div>
        <div>
          <label className="block text-xs font-medium mb-1">Cost (₹)</label>
          <input required type="number" step="0.01" min="0" value={purchasePrice} onChange={(e) => setPurchasePrice(e.target.value)} className="w-full border border-[#E2E8E0] rounded px-2.5 py-1.5 text-sm" />
        </div>
        <div>
          <label className="block text-xs font-medium mb-1">Sell (₹)</label>
          <input required type="number" step="0.01" min="0" value={sellingPrice} onChange={(e) => setSellingPrice(e.target.value)} className="w-full border border-[#E2E8E0] rounded px-2.5 py-1.5 text-sm" />
        </div>
        <div>
          <label className="block text-xs font-medium mb-1">Init Qty ({unit})</label>
          <div className="flex gap-1">
            <input type="number" step="0.01" min="0" value={initialQty} onChange={(e) => setInitialQty(e.target.value)} className="w-full border border-[#E2E8E0] rounded px-2 py-1.5 text-sm" />
            <input value={unit} onChange={(e) => setUnit(e.target.value)} className="w-12 border border-[#E2E8E0] rounded px-1.5 py-1.5 text-xs" />
          </div>
        </div>
        <button type="submit" className="bg-[#14532D] text-white text-sm font-medium py-1.5 px-3 rounded hover:bg-[#166534]">
          Add Product
        </button>
      </form>

      {error && <p className="text-xs text-red-600">{error}</p>}

      <div className="bg-white border border-[#E2E8E0] rounded-lg overflow-x-auto">
        {loading ? (
          <p className="p-4 text-sm text-[#526056]">Loading inventory...</p>
        ) : products.length === 0 ? (
          <p className="p-4 text-sm text-[#526056]">No products found.</p>
        ) : (
          <table className="w-full text-sm text-left">
            <thead className="text-xs text-[#526056] border-b border-[#E2E8E0] bg-[#F8F9F5]">
              <tr>
                <th className="px-4 py-2.5">Product</th>
                <th className="px-4 py-2.5">Cost</th>
                <th className="px-4 py-2.5">Sell</th>
                <th className="px-4 py-2.5">Stock</th>
                <th className="px-4 py-2.5 text-right">Adjust</th>
              </tr>
            </thead>
            <tbody>
              {products.map((p) => {
                const low = Number(p.quantity) <= Number(p.min_stock_threshold);
                return (
                  <tr key={p.id} className="border-b border-[#E2E8E0] last:border-0">
                    <td className="px-4 py-2.5 font-medium">{p.name}</td>
                    <td className="px-4 py-2.5">₹{Number(p.purchase_price).toFixed(2)}</td>
                    <td className="px-4 py-2.5">₹{Number(p.selling_price).toFixed(2)}</td>
                    <td className="px-4 py-2.5">
                      <span className={`font-semibold ${low ? 'text-amber-700' : ''}`}>
                        {p.quantity} {p.unit}
                      </span>
                    </td>
                    <td className="px-4 py-2.5 text-right space-x-1">
                      <button onClick={() => handleAdjust(p.id, -1)} className="p-1 border border-[#E2E8E0] rounded hover:bg-[#F8F9F5]" title="-1">
                        <Minus className="w-3.5 h-3.5" />
                      </button>
                      <button onClick={() => handleAdjust(p.id, 1)} className="p-1 border border-[#E2E8E0] rounded hover:bg-[#F8F9F5]" title="+1">
                        <Plus className="w-3.5 h-3.5" />
                      </button>
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        )}
      </div>
    </div>
  );
}
