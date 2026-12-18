import React, { useEffect, useState } from 'react';
import { Check, Send, X } from 'lucide-react';
import { apiFetch } from '../lib/api';

interface Conversation {
  id: string;
  title: string;
  language: string;
}

interface Message {
  id: string;
  role: 'user' | 'assistant';
  content: string;
}

interface PendingAction {
  id: string;
  tool_name: string;
  arguments: Record<string, any>;
  status: string;
}

export default function AssistantPage() {
  const [conversations, setConversations] = useState<Conversation[]>([]);
  const [activeConvId, setActiveConvId] = useState<string | null>(null);
  const [messages, setMessages] = useState<Message[]>([]);
  const [pendingAction, setPendingAction] = useState<PendingAction | null>(null);
  const [input, setInput] = useState('');
  const [sending, setSending] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const loadConversations = async () => {
    try {
      const list = await apiFetch<Conversation[]>('/api/chat/conversations');
      setConversations(list);
    } catch (e: any) {
      setError(e.message);
    }
  };

  useEffect(() => {
    loadConversations();
  }, []);

  const selectConversation = async (id: string) => {
    setActiveConvId(id);
    setPendingAction(null);
    try {
      const msgs = await apiFetch<Message[]>(`/api/chat/conversations/${id}/messages`);
      setMessages(msgs);
    } catch (e: any) {
      setError(e.message);
    }
  };

  const handleSend = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!input.trim() || sending) return;
    const text = input.trim();
    setInput('');
    setSending(true);
    setError(null);
    setMessages((prev) => [...prev, { id: `tmp-${Date.now()}`, role: 'user', content: text }]);

    try {
      const res = await apiFetch<{
        message: string;
        conversation_id: string;
        pending_confirmation: PendingAction | null;
      }>('/api/chat', {
        method: 'POST',
        body: JSON.stringify({ message: text, conversation_id: activeConvId }),
      });
      if (!activeConvId) {
        setActiveConvId(res.conversation_id);
        loadConversations();
      }
      setMessages((prev) => [...prev, { id: `ai-${Date.now()}`, role: 'assistant', content: res.message }]);
      setPendingAction(res.pending_confirmation);
    } catch (err: any) {
      setError(err.message);
    } finally {
      setSending(false);
    }
  };

  const handleActionDecision = async (actionId: string, decision: 'confirm' | 'reject') => {
    try {
      const res = await apiFetch(`/api/chat/actions/${actionId}/${decision}`, { method: 'POST' });
      setPendingAction(null);
      setMessages((prev) => [
        ...prev,
        {
          id: `act-${Date.now()}`,
          role: 'assistant',
          content: decision === 'confirm' ? `Action confirmed & executed: ${JSON.stringify(res.result)}` : 'Action rejected.',
        },
      ]);
    } catch (err: any) {
      setError(err.message);
    }
  };

  return (
    <div className="grid grid-cols-1 lg:grid-cols-4 gap-4 h-[calc(100vh-8rem)]">
      <div className="bg-white border border-[#E2E8E0] rounded-lg p-3 overflow-y-auto">
        <div className="flex items-center justify-between mb-3">
          <h3 className="text-sm font-semibold">Conversations</h3>
          <button
            onClick={() => { setActiveConvId(null); setMessages([]); setPendingAction(null); }}
            className="text-xs text-[#14532D] font-medium hover:underline"
          >
            + New
          </button>
        </div>
        {conversations.length === 0 ? (
          <p className="text-xs text-[#526056]">No conversations yet.</p>
        ) : (
          <ul className="space-y-1">
            {conversations.map((c) => (
              <li key={c.id}>
                <button
                  onClick={() => selectConversation(c.id)}
                  className={`w-full text-left text-xs px-2.5 py-2 rounded truncate ${
                    activeConvId === c.id ? 'bg-[#14532D] text-white' : 'hover:bg-[#F8F9F5]'
                  }`}
                >
                  {c.title}
                </button>
              </li>
            ))}
          </ul>
        )}
      </div>

      <div className="lg:col-span-3 bg-white border border-[#E2E8E0] rounded-lg flex flex-col overflow-hidden">
        <div className="px-4 py-3 border-b border-[#E2E8E0] flex items-center justify-between">
          <div>
            <h2 className="text-sm font-bold">AI Business Assistant</h2>
            <p className="text-xs text-[#526056]">Ask in English, Tamil (தமிழ்), or Tanglish</p>
          </div>
        </div>

        <div className="flex-1 p-4 overflow-y-auto space-y-3">
          {messages.length === 0 && (
            <div className="text-xs text-[#526056] space-y-1">
              <p className="font-medium text-[#18221B]">Try asking:</p>
              <p>• "How much Toor Dal is available?"</p>
              <p>• "துவரம் பருப்பு எவ்வளவு இருக்கு?"</p>
              <p>• "Toor dal stock evlo iruku?"</p>
            </div>
          )}

          {messages.map((m) => (
            <div key={m.id} className={`flex ${m.role === 'user' ? 'justify-end' : 'justify-start'}`}>
              <div
                className={`max-w-[80%] rounded-lg px-3.5 py-2 text-sm whitespace-pre-wrap ${
                  m.role === 'user' ? 'bg-[#14532D] text-white' : 'bg-[#F8F9F5] border border-[#E2E8E0] text-[#18221B]'
                }`}
              >
                {m.content}
              </div>
            </div>
          ))}

          {pendingAction && (
            <div className="border border-amber-300 bg-amber-50 rounded-lg p-3 text-xs space-y-2">
              <div className="font-semibold text-[#18221B]">
                Confirmation Required: <code>{pendingAction.tool_name}</code>
              </div>
              <div className="flex gap-2">
                <button
                  onClick={() => handleActionDecision(pendingAction.id, 'confirm')}
                  className="inline-flex items-center gap-1 bg-[#14532D] text-white px-3 py-1.5 rounded text-xs font-medium"
                >
                  <Check className="w-3.5 h-3.5" /> Confirm
                </button>
                <button
                  onClick={() => handleActionDecision(pendingAction.id, 'reject')}
                  className="inline-flex items-center gap-1 bg-white border border-[#E2E8E0] px-3 py-1.5 rounded text-xs font-medium"
                >
                  <X className="w-3.5 h-3.5" /> Reject
                </button>
              </div>
            </div>
          )}

          {error && <p className="text-xs text-red-600">{error}</p>}
        </div>

        <form onSubmit={handleSend} className="p-3 border-t border-[#E2E8E0] flex gap-2">
          <input
            type="text"
            value={input}
            onChange={(e) => setInput(e.target.value)}
            placeholder="Ask about stock, sales, profit, or restocking..."
            className="flex-1 border border-[#E2E8E0] rounded-md px-3 py-2 text-sm focus:outline-none focus:border-[#14532D]"
          />
          <button
            type="submit"
            disabled={sending}
            className="bg-[#14532D] text-white px-4 py-2 rounded-md text-sm font-medium inline-flex items-center gap-1.5 disabled:opacity-50"
          >
            <Send className="w-4 h-4" />
            {sending ? '...' : 'Send'}
          </button>
        </form>
      </div>
    </div>
  );
}
