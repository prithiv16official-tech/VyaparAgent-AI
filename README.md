# VyaparAgent AI

**Your Shop. Your Language. Your AI Business Partner.**

A multilingual AI business management platform for Indian small businesses (Kirana stores, grocery shops, bakeries, stationery shops, and small retailers), built for **Rack It Up 2026**.

## Tech Stack
- **Frontend:** React + Vite + TypeScript + Tailwind CSS + Recharts
- **Backend:** Python FastAPI + Pydantic + SlowAPI
- **Database & Auth:** Supabase PostgreSQL (Row Level Security + Atomic RPCs)
- **Primary AI:** Adaption AI (`qwen3.5-397b`, `adaption 0.21.0`)

## Local Development

### 1. Database Setup (Supabase SQL Editor)
1. Run `database/schema.sql`.
2. Create a user in **Supabase Authentication → Users** and copy their UUID.
3. Set `v_owner_id` in `database/seed.sql` and run it for demo data.
4. *(Optional)* Run `database/tests.sql` to verify RLS and atomic RPCs.

### 2. Backend (FastAPI)
```powershell
cd backend
pip install -r requirements.txt
uvicorn app.main:app --reload --port 8000
```
- Swagger UI: `http://localhost:8000/docs`
- Health Check: `http://localhost:8000/health`

### 3. Frontend (React + Vite)
```powershell
cd frontend
npm install
npm run dev
```
- Production build: `npm run build`

## Deployment

- **Backend (Render):**
  - Root directory: `backend`
  - Build command: `pip install -r requirements.txt`
  - Start command: `uvicorn app.main:app --host 0.0.0.0 --port $PORT`
  - Environment variables: `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`, `ADAPTION_API_KEY`, `ADAPTION_MODEL`, `CORS_ORIGINS`
- **Frontend (Vercel):**
  - Root directory: `frontend`
  - Build command: `npm run build`
  - Output directory: `dist`
  - Environment variables: `VITE_API_BASE_URL`, `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY`
